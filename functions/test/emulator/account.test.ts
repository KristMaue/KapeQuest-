import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { auth, db, storage } from "../../src/admin";
import { deleteAccount, ensureProfile, setAdmin } from "../../src/account";
import { call, clearAuth, clearFirestore, doc, expectFail, restoreClock, setNow } from "./helpers";

const WEEK = "2026-W51";

async function makeAccount(uid: string, email = `${uid}@example.test`) {
  await auth.createUser({ uid, email, password: "test-password", displayName: `Auth ${uid}` });
}

const count = async (col: string, field: string, value: string) =>
  (await db.collection(col).where(field, "==", value).get()).size;
const exists = async (path: string) => (await storage.bucket().file(path).exists())[0];

beforeEach(async () => {
  await Promise.all([clearFirestore(), clearAuth(), storage.bucket().deleteFiles()]);
  setNow("2026-12-16T10:00:00");
});
afterEach(restoreClock);

describe("ensureProfile", () => {
  it("creates a profile with the name typed at sign-up", async () => {
    await makeAccount("musa");
    await call(ensureProfile, "musa", { displayName: "  Musa  " }, { verified: false });
    expect(await doc("users/musa")).toMatchObject({
      displayName: "Musa", email: "musa@example.test", role: "explorer", xp: 0, level: 1,
      defaultPhotoPublic: false, stampCount: 0,
    });
  });

  it("never resets an existing profile's XP or role", async () => {
    await makeAccount("musa");
    await db.doc("users/musa").set({ displayName: "Musa", xp: 340, level: 3, role: "admin" });
    await call(ensureProfile, "musa", {}, { verified: false });
    expect(await doc("users/musa")).toMatchObject({ displayName: "Musa", xp: 340, level: 3, role: "admin" });
  });
});

describe("deleteAccount", () => {
  const ME = "tecna";
  const OTHER = "aisha";

  /** Everything a user leaves behind, for ME and for another user who must be untouched. */
  async function seedEverything(uid: string) {
    await makeAccount(uid);
    const user = db.doc(`users/${uid}`);
    await user.set({ displayName: uid, xp: 120 });
    await Promise.all([
      user.collection("stamps").doc("cafe-a").set({ state: "gold" }),
      user.collection("badges").doc("b1").set({ name: "First sip" }),
      user.collection("favorites").doc("cafe-a").set({ cafeId: "cafe-a" }),
      user.collection("notifications").doc().set({ type: "stamp" }),
      db.doc(`photos/${uid}-p1`).set({ uid, cafeId: "cafe-a", storagePath: `quest_photos/${uid}/${uid}-p1.jpg` }),
      db.doc(`submissions/${uid}_cafe-a_q1_${WEEK}`).set({ uid, status: "accepted" }),
      db.doc(`checkins/${uid}_cafe-a_2026-12-16`).set({ uid, cafeId: "cafe-a", weekId: WEEK }),
      db.doc(`reviews/cafe-a_${uid}`).set({ uid, cafeId: "cafe-a", rating: 4, hidden: false }),
      db.doc(`ballots/${WEEK}_${uid}`).set({ uid, weekId: WEEK, rankings: ["cafe-a", "cafe-b"] }),
      storage.bucket().file(`quest_photos/${uid}/${uid}-p1.jpg`).save(Buffer.alloc(512, 1)),
      storage.bucket().file(`avatars/${uid}/avatar.jpg`).save(Buffer.alloc(512, 1)),
    ]);
  }

  beforeEach(async () => {
    await seedEverything(ME);
    await seedEverything(OTHER);
    // Reports in both directions between the two users.
    await db.doc(`reports/${OTHER}-p1_${ME}`).set({ photoId: `${OTHER}-p1`, reporterUid: ME, photoOwnerUid: OTHER });
    await db.doc(`reports/review_cafe-a_${ME}_${OTHER}`).set({ reviewId: `cafe-a_${ME}`, reporterUid: OTHER, reviewOwnerUid: ME });
    await db.doc(`leaderboard/${WEEK}/cafes/cafe-a`).set({ points: 10, voterCount: 2 });
  });

  it("removes the user's profile, content, files and Auth account", async () => {
    await expect(call(deleteAccount, ME, {})).resolves.toEqual({ ok: true });

    expect(await doc(`users/${ME}`)).toBeUndefined();
    for (const sub of ["stamps", "badges", "favorites", "notifications"]) {
      expect((await db.collection(`users/${ME}/${sub}`).get()).size, sub).toBe(0);
    }
    for (const col of ["photos", "submissions", "checkins", "reviews"]) {
      expect(await count(col, "uid", ME), col).toBe(0);
    }
    expect(await count("reports", "reporterUid", ME)).toBe(0);
    expect(await count("reports", "reviewOwnerUid", ME)).toBe(0);
    expect(await exists(`quest_photos/${ME}/${ME}-p1.jpg`)).toBe(false);
    expect(await exists(`avatars/${ME}/avatar.jpg`)).toBe(false);
    await expect(auth.getUser(ME)).rejects.toMatchObject({ code: "auth/user-not-found" });
  });

  it("keeps the user's votes in the weekly totals without their id", async () => {
    await call(deleteAccount, ME, {});

    expect(await doc(`ballots/${WEEK}_${ME}`)).toBeUndefined();
    const anon = await db.collection("ballots").where("anonymized", "==", true).get();
    expect(anon.docs.map((d) => d.data())).toEqual([expect.objectContaining({ uid: null, weekId: WEEK, rankings: ["cafe-a", "cafe-b"] })]);
    expect(anon.docs[0].id).not.toContain(ME);
    expect(await doc(`leaderboard/${WEEK}/cafes/cafe-a`)).toMatchObject({ points: 10, voterCount: 2 });
  });

  it("leaves other users' data alone", async () => {
    await call(deleteAccount, ME, {});

    expect(await doc(`users/${OTHER}`)).toMatchObject({ xp: 120 });
    expect((await db.collection(`users/${OTHER}/stamps`).get()).size).toBe(1);
    for (const col of ["photos", "submissions", "checkins", "reviews", "ballots"]) {
      expect(await count(col, "uid", OTHER), col).toBe(1);
    }
    expect(await exists(`quest_photos/${OTHER}/${OTHER}-p1.jpg`)).toBe(true);
    expect(await exists(`avatars/${OTHER}/avatar.jpg`)).toBe(true);
    expect((await auth.getUser(OTHER)).uid).toBe(OTHER);
  });

  it("asks for a fresh sign-in and deletes nothing otherwise", async () => {
    const tenMinutesAgo = Math.floor(Date.now() / 1000) - 600;
    await expectFail(call(deleteAccount, ME, {}, { authTime: tenMinutesAgo }), "failed-precondition");

    expect(await doc(`users/${ME}`)).toMatchObject({ xp: 120 });
    expect(await count("photos", "uid", ME)).toBe(1);
    expect(await exists(`quest_photos/${ME}/${ME}-p1.jpg`)).toBe(true);
    expect((await auth.getUser(ME)).uid).toBe(ME);
  });
});

describe("setAdmin", () => {
  beforeEach(async () => {
    await makeAccount("stella");
    await db.doc("users/stella").set({ displayName: "Stella", role: "explorer" });
  });

  it("is for admins only", async () => {
    await expectFail(call(setAdmin, "stella", { email: "stella@example.test" }), "permission-denied");
    expect((await auth.getUser("stella")).customClaims?.admin).toBeUndefined();
  });

  it("grants and removes the admin role", async () => {
    await call(setAdmin, "boss", { email: "stella@example.test" }, { admin: true });
    expect((await auth.getUser("stella")).customClaims).toMatchObject({ admin: true });
    expect(await doc("users/stella")).toMatchObject({ role: "admin" });

    await call(setAdmin, "boss", { email: "stella@example.test", admin: false }, { admin: true });
    expect((await auth.getUser("stella")).customClaims).toMatchObject({ admin: false });
    expect(await doc("users/stella")).toMatchObject({ role: "explorer" });
  });

  it("reports an unknown email", async () => {
    await expectFail(call(setAdmin, "boss", { email: "nobody@example.test" }, { admin: true }), "not-found");
  });
});
