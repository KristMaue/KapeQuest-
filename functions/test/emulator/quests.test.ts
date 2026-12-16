import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { Timestamp } from "firebase-admin/firestore";
import { db, storage } from "../../src/admin";
import { adminRunJob } from "../../src/adminTools";
import { rotateAllQuests, startQuest, submitQuest } from "../../src/quests";
import { XP } from "../../src/shared/levels";
import { dayKey, weekId } from "../../src/shared/time";
import { atCafe, call, clearFirestore, doc, expectFail, restoreClock, seedCafe, seedUser, setNow } from "./helpers";

const UID = "bloom";
const pht = (iso: string) => new Date(`${iso}+08:00`);

async function seedQuest(id: string, extra: Record<string, unknown> = {}) {
  await db.collection("quests").doc(id).set({
    title: `Quest ${id}.`, instructions: "Take a photo.", type: "single", isActive: true,
    proof: "photo", timeLimitMin: 30, xpReward: 50, ...extra,
  });
}

/** A check-in as checkIn() saves it, at a chosen PHT time. */
async function checkinAt(cafeId: string, iso: string, opts: { uid?: string; firstOfDay?: boolean } = {}) {
  const uid = opts.uid ?? UID;
  const at = pht(iso);
  await db.collection("checkins").doc(`${uid}_${cafeId}_${dayKey(at)}`).set({
    uid, cafeId, dayKey: dayKey(at), weekId: weekId(at), firstOfDay: opts.firstOfDay ?? true,
    createdAt: Timestamp.fromDate(at),
  });
}

let photoSeq = 0;

/** Uploads a photo from the in-app camera, as the quest screen does. */
async function upload(opts: { bytes?: number; source?: string } = {}) {
  const photoId = `photo${++photoSeq}`;
  await storage.bucket().file(`quest_photos/${UID}/${photoId}.jpg`).save(Buffer.alloc(opts.bytes ?? 2048, 1), {
    contentType: "image/jpeg",
    metadata: { metadata: { source: opts.source ?? "in_app_camera" } },
  });
  return photoId;
}

function submit(submissionId: string, photoId: string, extra: Record<string, unknown> = {}) {
  return call(submitQuest, UID, { submissionId, photoId, ...atCafe, ...extra });
}

/** Starts the café's quest and submits a fresh photo. */
async function complete(cafeId: string, extra: Record<string, unknown> = {}) {
  const session = await call(startQuest, UID, { cafeId });
  return submit(session.submissionId, await upload(), extra);
}

beforeEach(async () => {
  await clearFirestore();
  await storage.bucket().deleteFiles({ prefix: "quest_photos/" });
  setNow("2026-12-16T10:00:00");
  await seedUser(UID);
  await seedQuest("q1", { badgeId: "first-sip" });
  await seedQuest("q2", { xpReward: 40 });
  await db.doc("badges/first-sip").set({ name: "First Sip", rarity: "common" });
  await seedCafe("cafe-a", { activeQuestId: "q1" });
  await seedCafe("cafe-b", { activeQuestId: "q2" });
});
afterEach(restoreClock);

describe("startQuest", () => {
  beforeEach(() => checkinAt("cafe-a", "2026-12-16T09:55:00"));

  it("starts a timed session on the server", async () => {
    const s = await call(startQuest, UID, { cafeId: "cafe-a" });
    expect(s).toMatchObject({ questId: "q1", timeLimitMin: 30, resumed: false, startedAt: pht("2026-12-16T10:00:00").getTime() });
    expect(s.expiresAt - s.startedAt).toBe(30 * 60000);
    expect(await doc(`submissions/${s.submissionId}`)).toMatchObject({ status: "started", attempts: 1, weekId: "2026-W51" });
  });

  it("resumes an unexpired session and restarts an expired one", async () => {
    const first = await call(startQuest, UID, { cafeId: "cafe-a" });
    setNow("2026-12-16T10:20:00");
    expect(await call(startQuest, UID, { cafeId: "cafe-a" })).toMatchObject({ resumed: true, startedAt: first.startedAt });

    setNow("2026-12-16T10:31:00");
    const again = await call(startQuest, UID, { cafeId: "cafe-a" });
    expect(again).toMatchObject({ resumed: false, startedAt: pht("2026-12-16T10:31:00").getTime() });
    expect(await doc(`submissions/${again.submissionId}`)).toMatchObject({ attempts: 2 });
  });

  it("refuses a café with no quest, or an inactive one", async () => {
    await seedCafe("no-quest");
    await checkinAt("no-quest", "2026-12-16T09:55:00");
    await expectFail(call(startQuest, UID, { cafeId: "no-quest" }), "failed-precondition");

    await db.doc("quests/q1").update({ isActive: false });
    await expectFail(call(startQuest, UID, { cafeId: "cafe-a" }), "failed-precondition");
  });

  it("refuses a quest already completed this week", async () => {
    await complete("cafe-a");
    await expectFail(call(startQuest, UID, { cafeId: "cafe-a" }), "already-exists");
  });
});

describe("submitQuest checks", () => {
  let session: { submissionId: string };

  beforeEach(async () => {
    await checkinAt("cafe-a", "2026-12-16T09:55:00");
    session = await call(startQuest, UID, { cafeId: "cafe-a" });
  });

  it("refuses a submission from away from the café and deletes the photo", async () => {
    const photoId = await upload();
    await expectFail(submit(session.submissionId, photoId, { lat: atCafe.lat + 0.002 }), "failed-precondition");
    expect(await doc(`submissions/${session.submissionId}`)).toMatchObject({ status: "started" });
    expect((await storage.bucket().file(`quest_photos/${UID}/${photoId}.jpg`).exists())[0]).toBe(false);
  });

  it("refuses a missing, oversized or non-camera photo", async () => {
    await expectFail(submit(session.submissionId, "never-uploaded"), "failed-precondition");
    await expectFail(submit(session.submissionId, await upload({ bytes: 600 * 1024 })), "failed-precondition");
    await expectFail(submit(session.submissionId, await upload({ source: "gallery" })), "failed-precondition");
    expect(await doc(`users/${UID}/stamps/cafe-a`)).toBeUndefined();
  });

  it("refuses someone else's session, and a second submission", async () => {
    await expectFail(call(submitQuest, "intruder", { submissionId: session.submissionId, photoId: await upload(), ...atCafe }), "not-found");
    await submit(session.submissionId, await upload());
    await expectFail(submit(session.submissionId, await upload()), "already-exists");
  });

  it("asks for a note on note quests", async () => {
    await db.doc("quests/q1").update({ proof: "photo_note" });
    await expectFail(submit(session.submissionId, await upload(), { note: "ok" }), "failed-precondition");
    await submit(session.submissionId, await upload(), { note: "  Smooth and nutty  " });
    const sub = await doc(`submissions/${session.submissionId}`);
    expect(sub).toMatchObject({ status: "accepted", note: "Smooth and nutty" });
    expect(await doc(`photos/${sub!.photoId}`)).toMatchObject({ note: "Smooth and nutty", visibility: "private" });
  });
});

describe("rewards", () => {
  it("awards a gold stamp, the quest XP and its badge once", async () => {
    await checkinAt("cafe-a", "2026-12-16T09:55:00");
    const res = await complete("cafe-a");
    expect(res).toMatchObject({ stampState: "gold", returnVisit: false, xpAwarded: 50, badges: [{ id: "first-sip", name: "First Sip" }] });
    expect(await doc(`users/${UID}/badges/first-sip`)).toMatchObject({ questId: "q1", rarity: "common" });
    expect(await doc(`users/${UID}`)).toMatchObject({ xp: 50, goldStampCount: 1, badgeCount: 1 });

    // Next week, same café and quest: a return visit, with no second stamp or badge.
    setNow("2026-12-23T10:00:00");
    await checkinAt("cafe-a", "2026-12-23T09:55:00");
    const again = await complete("cafe-a");
    expect(again).toMatchObject({ returnVisit: true, xpAwarded: XP.returnVisitQuest, badges: [] });
    expect(await doc(`users/${UID}`)).toMatchObject({ xp: 50 + XP.returnVisitQuest, goldStampCount: 1, badgeCount: 1 });
  });

  it("completes a combo when every part is done in the same week", async () => {
    await db.doc("quests/combo1").set({ title: "Café hop", type: "combo", isActive: true, parts: ["q1", "q2"], xpReward: 100, badgeId: "hopper" });
    await db.doc("badges/hopper").set({ name: "Café Hopper", rarity: "rare" });

    await checkinAt("cafe-a", "2026-12-16T09:55:00");
    expect(await complete("cafe-a")).toMatchObject({ combos: [] });

    await checkinAt("cafe-b", "2026-12-16T09:58:00");
    const res = await complete("cafe-b");
    expect(res).toMatchObject({ xpAwarded: 40 + 100, combos: [{ id: "combo1", title: "Café hop" }] });
    expect(res.badges.map((b: { id: string }) => b.id)).toEqual(["hopper"]);
    expect(await doc(`submissions/${UID}_combo1_2026-W51`)).toMatchObject({ type: "combo", status: "accepted" });
    expect(await doc(`users/${UID}`)).toMatchObject({ xp: 50 + 40 + 100, goldStampCount: 2, badgeCount: 2 });
  });

  it("doesn't complete a combo with parts from different weeks", async () => {
    await db.doc("quests/combo1").set({ title: "Café hop", type: "combo", isActive: true, parts: ["q1", "q2"], xpReward: 100 });
    await checkinAt("cafe-a", "2026-12-16T09:55:00");
    await complete("cafe-a");

    setNow("2026-12-23T10:00:00");
    await checkinAt("cafe-b", "2026-12-23T09:58:00");
    expect(await complete("cafe-b")).toMatchObject({ xpAwarded: 40, combos: [] });
  });
});

describe("time and visit rules", () => {
  const rule = (timeRule: Record<string, unknown>) => db.doc("quests/q1").update({ timeRule });

  it("uses the time of today's check-in", async () => {
    await rule({ beforeHour: 9 });
    await checkinAt("cafe-a", "2026-12-16T09:30:00");
    await expectFail(complete("cafe-a"), "failed-precondition");

    setNow("2026-12-17T08:45:00");
    await checkinAt("cafe-a", "2026-12-17T08:30:00");
    expect(await complete("cafe-a")).toMatchObject({ stampState: "gold" });
  });

  it("counts the minutes since check-in", async () => {
    await rule({ minStayMinutes: 20 });
    await checkinAt("cafe-a", "2026-12-16T09:55:00");
    const session = await call(startQuest, UID, { cafeId: "cafe-a" });
    await expect(submit(session.submissionId, await upload())).rejects.toThrow(/15 more minutes/);

    setNow("2026-12-16T10:16:00");
    expect(await submit(session.submissionId, await upload())).toMatchObject({ stampState: "gold" });
  });

  it("counts different cafés visited today", async () => {
    await rule({ minCafesToday: 2 });
    await checkinAt("cafe-a", "2026-12-16T09:55:00");
    await expectFail(complete("cafe-a"), "failed-precondition");
    await checkinAt("cafe-b", "2026-12-16T09:57:00");
    expect(await complete("cafe-a")).toMatchObject({ stampState: "gold" });
  });

  it("finds an earlier visit for return-visit quests", async () => {
    await rule({ returnWithinDays: 7 });
    await checkinAt("cafe-a", "2026-12-16T09:55:00");
    await expectFail(complete("cafe-a"), "failed-precondition");

    await checkinAt("cafe-a", "2026-12-12T15:00:00");
    expect(await complete("cafe-a")).toMatchObject({ stampState: "gold" });
  });

  it("checks whether the user was first to check in today", async () => {
    await rule({ firstCheckInToday: true });
    await checkinAt("cafe-a", "2026-12-16T09:55:00", { firstOfDay: false });
    await expectFail(complete("cafe-a"), "failed-precondition");
  });
});

describe("weekly quest rotation", () => {
  beforeEach(async () => {
    await seedQuest("q3");
    await seedQuest("retired", { isActive: false });
    await db.doc("quests/combo1").set({ title: "Combo", type: "combo", isActive: true, parts: ["q1", "q2"] });
  });

  it("gives every active café a quest from the active single-quest pool", async () => {
    await seedCafe("closed", { isActive: false, activeQuestId: "q1" });
    expect(await rotateAllQuests(pht("2026-12-21T00:00:00"))).toBe(2);

    for (const id of ["cafe-a", "cafe-b"]) {
      const cafe = await doc(`cafes/${id}`);
      expect(["q1", "q2", "q3"]).toContain(cafe!.activeQuestId);
      expect(cafe).toMatchObject({ activeQuestWeek: "2026-W52", questHistory: [cafe!.activeQuestId] });
    }
    expect(await doc("cafes/closed")).toMatchObject({ activeQuestId: "q1" });
  });

  it("avoids quests used at the café in the last 8 weeks", async () => {
    await db.doc("cafes/cafe-a").update({ questHistory: ["q1", "q2"] });
    for (let i = 0; i < 5; i++) {
      await db.doc("cafes/cafe-a").update({ questHistory: ["q1", "q2"] });
      await rotateAllQuests();
      expect((await doc("cafes/cafe-a"))!.activeQuestId).toBe("q3");
    }
  });

  it("reuses the pool when every quest was used, keeping 8 weeks of history", async () => {
    const history = ["q1", "q2", "q3", "q1", "q2", "q3", "q1", "q2"];
    await db.doc("cafes/cafe-a").update({ questHistory: history });
    await rotateAllQuests();
    const cafe = await doc("cafes/cafe-a");
    expect(["q1", "q2", "q3"]).toContain(cafe!.activeQuestId);
    expect(cafe!.questHistory).toEqual([...history.slice(1), cafe!.activeQuestId]);
  });

  it("changes nothing when there are no active quests", async () => {
    await Promise.all(["q1", "q2", "q3"].map((q) => db.doc(`quests/${q}`).update({ isActive: false })));
    expect(await rotateAllQuests()).toBe(0);
    expect(await doc("cafes/cafe-a")).toMatchObject({ activeQuestId: "q1" });
  });

  it("can be run by an admin from the app", async () => {
    await expectFail(call(adminRunJob, UID, { job: "rotateQuests" }), "permission-denied");
    await expect(call(adminRunJob, "admin1", { job: "rotateQuests" }, { admin: true }))
      .resolves.toEqual({ message: "Assigned quests to 2 cafés." });
    await expectFail(call(adminRunJob, "admin1", { job: "nope" }, { admin: true }), "invalid-argument");
  });
});
