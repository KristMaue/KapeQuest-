import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { db, storage } from "../../src/admin";
import { checkIn } from "../../src/checkin";
import { startQuest, submitQuest } from "../../src/quests";
import { XP } from "../../src/shared/levels";
import { atCafe, call, clearFirestore, doc, expectFail, restoreClock, seedCafe, seedUser, setNow } from "./helpers";

const UID = "bloom";
const CAFE = "cafe-a";

beforeEach(async () => {
  await clearFirestore();
  setNow("2026-12-16T10:00:00");
  await seedUser(UID);
  await seedCafe(CAFE);
});
afterEach(restoreClock);

describe("visit stamps (checkIn)", () => {
  it("awards a visit stamp and XP on the first check-in", async () => {
    const res = await call(checkIn, UID, { cafeId: CAFE, ...atCafe });
    expect(res).toMatchObject({ newStamp: true, stampState: "visit", xpAwarded: XP.firstCheckIn, xpTotal: XP.firstCheckIn });

    expect(await doc(`users/${UID}/stamps/${CAFE}`)).toMatchObject({ cafeId: CAFE, state: "visit", goldAt: null });
    expect(await doc(`users/${UID}`)).toMatchObject({ xp: XP.firstCheckIn, stampCount: 1 });
    expect(await doc(`checkins/${UID}_${CAFE}_2026-12-16`)).toMatchObject({ weekId: "2026-W51", firstOfDay: true });

    const inbox = await db.collection(`users/${UID}/notifications`).get();
    expect(inbox.docs.map((d) => d.get("type"))).toContain("stamp");
  });

  it("allows one check-in per café per day", async () => {
    await call(checkIn, UID, { cafeId: CAFE, ...atCafe });
    await expectFail(call(checkIn, UID, { cafeId: CAFE, ...atCafe }), "already-exists");
  });

  it("doesn't award a second stamp or more XP on a return visit", async () => {
    await call(checkIn, UID, { cafeId: CAFE, ...atCafe });
    setNow("2026-12-17T10:00:00");
    const res = await call(checkIn, UID, { cafeId: CAFE, ...atCafe });

    expect(res).toMatchObject({ newStamp: false, stampState: "visit", xpAwarded: 0 });
    expect(await doc(`users/${UID}`)).toMatchObject({ xp: XP.firstCheckIn, stampCount: 1 });
    expect((await db.collection("checkins").where("uid", "==", UID).get()).size).toBe(2);
  });

  it("refuses check-ins from too far away", async () => {
    // ~110 m north of the café, outside its 50 m radius.
    await expectFail(call(checkIn, UID, { cafeId: CAFE, ...atCafe, lat: atCafe.lat + 0.001 }), "failed-precondition");
    expect(await doc(`users/${UID}/stamps/${CAFE}`)).toBeUndefined();
  });

  it("refuses fake locations and weak GPS", async () => {
    await expectFail(call(checkIn, UID, { cafeId: CAFE, ...atCafe, isMocked: true }), "permission-denied");
    await expectFail(call(checkIn, UID, { cafeId: CAFE, ...atCafe, accuracy: 150 }), "failed-precondition");
    expect(await doc(`users/${UID}/stamps/${CAFE}`)).toBeUndefined();
  });

  it("refuses inactive cafés and unverified accounts", async () => {
    await seedCafe("closed", { isActive: false });
    await expectFail(call(checkIn, UID, { cafeId: "closed", ...atCafe }), "not-found");
    await expectFail(call(checkIn, UID, { cafeId: CAFE, ...atCafe }, { verified: false }), "permission-denied");
  });
});

describe("gold stamps (submitQuest)", () => {
  const QUEST = "quest-a";

  beforeEach(async () => {
    await db.collection("quests").doc(QUEST).set({
      title: "Photograph your cup.", instructions: "Take a photo of your drink.", type: "single",
      isActive: true, proof: "photo", timeLimitMin: 30, xpReward: 50,
    });
    await db.collection("cafes").doc(CAFE).update({ activeQuestId: QUEST });
  });

  /** Uploads a small JPEG the way the app's camera screen does. */
  async function uploadPhoto(photoId: string, source = "in_app_camera") {
    await storage.bucket().file(`quest_photos/${UID}/${photoId}.jpg`).save(Buffer.alloc(2048, 1), {
      contentType: "image/jpeg",
      metadata: { metadata: { source } },
    });
  }

  it("upgrades the visit stamp to gold and awards the quest XP", async () => {
    await call(checkIn, UID, { cafeId: CAFE, ...atCafe });
    const session = await call(startQuest, UID, { cafeId: CAFE });
    await uploadPhoto("photo1");
    const res = await call(submitQuest, UID, { submissionId: session.submissionId, photoId: "photo1", ...atCafe });

    expect(res).toMatchObject({ stampState: "gold", returnVisit: false, xpAwarded: 50, xpTotal: XP.firstCheckIn + 50 });
    expect(await doc(`users/${UID}/stamps/${CAFE}`)).toMatchObject({ state: "gold" });
    expect(await doc(`users/${UID}`)).toMatchObject({ stampCount: 1, goldStampCount: 1 });
    expect(await doc(`submissions/${session.submissionId}`)).toMatchObject({ status: "accepted", photoId: "photo1" });
  });

  it("refuses a quest without a check-in today", async () => {
    await expectFail(call(startQuest, UID, { cafeId: CAFE }), "failed-precondition");
  });

  it("refuses a photo that wasn't taken with the in-app camera", async () => {
    await call(checkIn, UID, { cafeId: CAFE, ...atCafe });
    const session = await call(startQuest, UID, { cafeId: CAFE });
    await uploadPhoto("photo2", "gallery");
    await expectFail(call(submitQuest, UID, { submissionId: session.submissionId, photoId: "photo2", ...atCafe }), "failed-precondition");
    expect(await doc(`users/${UID}/stamps/${CAFE}`)).toMatchObject({ state: "visit" });
  });

  it("refuses a submission after the time limit", async () => {
    await call(checkIn, UID, { cafeId: CAFE, ...atCafe });
    const session = await call(startQuest, UID, { cafeId: CAFE });
    await uploadPhoto("photo3");
    setNow("2026-12-16T10:31:00");
    await expectFail(call(submitQuest, UID, { submissionId: session.submissionId, photoId: "photo3", ...atCafe }), "failed-precondition");
    expect(await doc(`submissions/${session.submissionId}`)).toMatchObject({ status: "rejected" });
    expect(await doc(`users/${UID}/stamps/${CAFE}`)).toMatchObject({ state: "visit" });
  });
});
