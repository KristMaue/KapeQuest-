import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { Timestamp } from "firebase-admin/firestore";
import { db, storage } from "../../src/admin";
import { deletePhoto, moderatePhoto, refreshCommunityCover, reportPhoto, setPhotoVisibility } from "../../src/gallery";
import { call, clearFirestore, doc, expectFail, restoreClock, seedCafe, seedUser, setNow } from "./helpers";

const CAFE = "cafe-a";
const OWNER = "flora";

const pathOf = (photoId: string, uid = OWNER) => `quest_photos/${uid}/${photoId}.jpg`;

/** A quest photo as submitQuest leaves it: the file in Storage and its photos/ doc. */
async function seedPhoto(photoId: string, opts: { uid?: string; visibility?: string; hidden?: boolean; minutesAgo?: number } = {}) {
  const uid = opts.uid ?? OWNER;
  await storage.bucket().file(pathOf(photoId, uid)).save(Buffer.alloc(1024, 1), {
    contentType: "image/jpeg",
    metadata: { metadata: { source: "in_app_camera", firebaseStorageDownloadTokens: `token-${photoId}` } },
  });
  await db.collection("photos").doc(photoId).set({
    uid, cafeId: CAFE, cafeName: "Café A", questId: "q1", ownerName: `Explorer ${uid}`,
    storagePath: pathOf(photoId, uid),
    visibility: opts.visibility ?? "public",
    hidden: opts.hidden ?? false,
    reportCount: 0,
    createdAt: Timestamp.fromMillis(Date.now() - (opts.minutesAgo ?? 0) * 60000),
  });
}

/** The token that makes a Storage download link work. */
async function downloadToken(photoId: string, uid = OWNER) {
  const [meta] = await storage.bucket().file(pathOf(photoId, uid)).getMetadata();
  return meta.metadata?.firebaseStorageDownloadTokens;
}

const fileExists = async (photoId: string, uid = OWNER) => (await storage.bucket().file(pathOf(photoId, uid)).exists())[0];
const cover = async () => (await doc(`cafes/${CAFE}`))?.communityCover;

beforeEach(async () => {
  await clearFirestore();
  await storage.bucket().deleteFiles({ prefix: "quest_photos/" });
  setNow("2026-12-16T10:00:00");
  await seedCafe(CAFE);
  await Promise.all([OWNER, "u2", "u3", "u4"].map((u) => seedUser(u)));
  await seedUser("admin1", { role: "admin" });
});
afterEach(restoreClock);

describe("photo visibility", () => {
  it("lets only the owner change it", async () => {
    await seedPhoto("p1");
    await expectFail(call(setPhotoVisibility, "u2", { photoId: "p1", visibility: "private" }), "permission-denied");
    await expectFail(call(setPhotoVisibility, OWNER, { photoId: "p1", visibility: "friends" }), "invalid-argument");
    expect(await doc("photos/p1")).toMatchObject({ visibility: "public" });
  });

  it("revokes old download links when a photo goes private", async () => {
    await seedPhoto("p1");
    const before = await downloadToken("p1");
    await call(setPhotoVisibility, OWNER, { photoId: "p1", visibility: "private" });

    expect(await doc("photos/p1")).toMatchObject({ visibility: "private" });
    expect(await downloadToken("p1")).not.toBe(before);
  });

  it("keeps the link when a photo goes public", async () => {
    await seedPhoto("p1", { visibility: "private" });
    const before = await downloadToken("p1");
    await call(setPhotoVisibility, OWNER, { photoId: "p1", visibility: "public" });
    expect(await downloadToken("p1")).toBe(before);
  });
});

describe("community cover", () => {
  it("uses the newest public, visible photo", async () => {
    await seedPhoto("old", { minutesAgo: 30 });
    await seedPhoto("newer", { minutesAgo: 20 });
    await seedPhoto("private", { visibility: "private", minutesAgo: 10 });
    await seedPhoto("hidden", { hidden: true, minutesAgo: 5 });
    await refreshCommunityCover(CAFE);
    expect(await cover()).toEqual({ photoId: "newer", storagePath: pathOf("newer"), ownerName: `Explorer ${OWNER}` });
  });

  it("falls back to the next photo, then to none", async () => {
    await seedPhoto("old", { minutesAgo: 30 });
    await seedPhoto("newer", { minutesAgo: 20 });
    await refreshCommunityCover(CAFE);

    await call(setPhotoVisibility, OWNER, { photoId: "newer", visibility: "private" });
    await refreshCommunityCover(CAFE);
    expect(await cover()).toMatchObject({ photoId: "old" });

    await call(deletePhoto, OWNER, { photoId: "old" });
    await refreshCommunityCover(CAFE);
    expect(await cover()).toBeNull();
  });
});

describe("deletePhoto", () => {
  it("removes the file, the photo and its reports", async () => {
    await seedPhoto("p1");
    await call(reportPhoto, "u2", { photoId: "p1", reason: "blurry" });
    await call(deletePhoto, OWNER, { photoId: "p1" });

    expect(await doc("photos/p1")).toBeUndefined();
    expect(await fileExists("p1")).toBe(false);
    expect((await db.collection("reports").where("photoId", "==", "p1").get()).size).toBe(0);
  });

  it("is refused for other users but allowed for admins", async () => {
    await seedPhoto("p1");
    await expectFail(call(deletePhoto, "u2", { photoId: "p1" }), "permission-denied");
    expect(await fileExists("p1")).toBe(true);

    await call(deletePhoto, "admin1", { photoId: "p1" }, { admin: true });
    expect(await doc("photos/p1")).toBeUndefined();
  });

  it("succeeds quietly when the photo is already gone", async () => {
    await expect(call(deletePhoto, OWNER, { photoId: "missing" })).resolves.toEqual({ ok: true });
  });
});

describe("reporting and moderation", () => {
  it("hides a photo after three reports, revokes its link and alerts admins", async () => {
    await seedPhoto("p1");
    const before = await downloadToken("p1");
    await call(reportPhoto, "u2", { photoId: "p1", reason: "spam" });
    await call(reportPhoto, "u3", { photoId: "p1", reason: "spam" });
    expect(await doc("photos/p1")).toMatchObject({ reportCount: 2, hidden: false, needsReview: true });
    expect(await downloadToken("p1")).toBe(before);

    await call(reportPhoto, "u4", { photoId: "p1", reason: "spam" });
    expect(await doc("photos/p1")).toMatchObject({ reportCount: 3, hidden: true, hiddenReason: "auto" });
    expect(await downloadToken("p1")).not.toBe(before);

    const inbox = await db.collection("users/admin1/notifications").get();
    expect(inbox.docs.map((d) => d.get("type"))).toContain("moderation");
  });

  it("refuses self-reports and duplicate reports", async () => {
    await seedPhoto("p1");
    await expectFail(call(reportPhoto, OWNER, { photoId: "p1", reason: "spam" }), "failed-precondition");
    await call(reportPhoto, "u2", { photoId: "p1", reason: "spam" });
    await expectFail(call(reportPhoto, "u2", { photoId: "p1", reason: "spam" }), "already-exists");
    await expectFail(call(reportPhoto, "u2", { photoId: "gone", reason: "spam" }), "not-found");
    expect(await doc("photos/p1")).toMatchObject({ reportCount: 1 });
  });

  it("lets only admins hide and restore photos", async () => {
    await seedPhoto("p1");
    const before = await downloadToken("p1");
    await expectFail(call(moderatePhoto, "u2", { photoId: "p1", action: "hide" }), "permission-denied");
    await expectFail(call(moderatePhoto, "admin1", { photoId: "p1", action: "delete" }, { admin: true }), "invalid-argument");

    await call(moderatePhoto, "admin1", { photoId: "p1", action: "hide" }, { admin: true });
    expect(await doc("photos/p1")).toMatchObject({ hidden: true, hiddenReason: "admin", needsReview: false });
    expect(await downloadToken("p1")).not.toBe(before);

    await call(moderatePhoto, "admin1", { photoId: "p1", action: "restore" }, { admin: true });
    expect(await doc("photos/p1")).toMatchObject({ hidden: false, hiddenReason: null });
    expect((await db.collection("moderationLog").where("photoId", "==", "p1").get()).size).toBe(2);
  });
});
