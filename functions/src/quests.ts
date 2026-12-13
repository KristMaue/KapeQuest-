import { onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { db, REGION, storage, TIMEZONE } from "./admin";
import { addXp, cafes, enforceAppCheck, fail, quests, requireUser, str, users, type XpResult } from "./common";
import { readPosition, verifyPosition } from "./checkin";
import { notifyUser, pushToUsers } from "./notify";
import { XP } from "./shared/levels";
import { checkTimeRule, comboComplete, isExpired, sanitizeTimeRule } from "./shared/questRules";
import { dayKey, weekId } from "./shared/time";

/** Photos are compressed to 500 KB in the app; allow a little metadata slack. */
export const MAX_PHOTO_BYTES = 520 * 1024;
export const DEFAULT_TIME_LIMIT_MIN = 30;

function sessionId(uid: string, cafeId: string, questId: string, week: string) {
  return `${uid}_${cafeId}_${questId}_${week}`;
}

async function loadActiveQuest(cafeId: string) {
  const cafeSnap = await cafes().doc(cafeId).get();
  if (!cafeSnap.exists || cafeSnap.get("isActive") !== true) fail("not-found", "This café isn't available right now.");
  const cafe = cafeSnap.data()!;
  const questId = cafe.activeQuestId as string | undefined;
  if (!questId) fail("failed-precondition", "This café has no quest this week yet.");
  const q = await quests().doc(questId).get();
  if (!q.exists || q.get("isActive") !== true) fail("failed-precondition", "This café's quest isn't available right now.");
  return { cafe, quest: q.data()!, questId };
}

/**
 * Starts the quest timer on the server, so the 30-minute limit can't be
 * stretched by changing the phone's clock. Requires a check-in today.
 */
export const startQuest = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireUser(req);
  const cafeId = str(req.data?.cafeId, "café");
  const now = new Date();
  const checkin = await db.collection("checkins").doc(`${uid}_${cafeId}_${dayKey(now)}`).get();
  if (!checkin.exists) fail("failed-precondition", "Check in at this café first, then start the quest.");

  const { quest, questId } = await loadActiveQuest(cafeId);
  const week = weekId(now);
  const limit = Number(quest.timeLimitMin ?? DEFAULT_TIME_LIMIT_MIN);
  const ref = db.collection("submissions").doc(sessionId(uid, cafeId, questId, week));

  const session = await db.runTransaction(async (tx) => {
    const s = await tx.get(ref);
    if (s.exists) {
      const status = s.get("status");
      if (status === "accepted") fail("already-exists", "You already completed this week's quest here. Nice work!");
      const started = (s.get("startedAt") as Timestamp).toDate();
      if (status === "started" && !isExpired(started, now, limit)) {
        return { startedAt: started, resumed: true };
      }
    }
    tx.set(ref, {
      uid, cafeId, questId, weekId: week,
      type: "quest",
      status: "started",
      startedAt: Timestamp.fromDate(now),
      submittedAt: null,
      photoId: null,
      rejectReason: null,
      attempts: FieldValue.increment(1),
    }, { merge: true });
    return { startedAt: now, resumed: false };
  });

  return {
    submissionId: ref.id,
    questId,
    title: quest.title,
    instructions: quest.instructions,
    proof: quest.proof ?? "photo",
    timeLimitMin: limit,
    startedAt: session.startedAt.getTime(),
    expiresAt: session.startedAt.getTime() + limit * 60000,
    serverNow: now.getTime(),
    resumed: session.resumed,
  };
});

/**
 * SDD submitQuest (CF). The photo was compressed and uploaded by the app to
 * quest_photos/{uid}/{photoId}.jpg; this checks time, place and rules, then
 * awards the gold stamp, XP and badge.
 */
export const submitQuest = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireUser(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const submissionId = str(data.submissionId, "quest session");
  const photoId = str(data.photoId, "photo", 80);
  if (!/^[A-Za-z0-9_-]+$/.test(photoId)) fail("invalid-argument", "Invalid photo id.");
  const pos = readPosition(data);
  const storagePath = `quest_photos/${uid}/${photoId}.jpg`;
  const file = storage.bucket().file(storagePath);
  const now = new Date();

  const subRef = db.collection("submissions").doc(submissionId);
  const sub = await subRef.get();
  if (!sub.exists || sub.get("uid") !== uid) fail("not-found", "Quest session not found. Start the quest again.");
  if (sub.get("status") === "accepted") fail("already-exists", "This quest is already complete.");
  if (sub.get("status") !== "started") fail("failed-precondition", "This quest session has ended. Start the quest again.");

  const cafeId = sub.get("cafeId") as string;
  const questId = sub.get("questId") as string;
  const [cafeSnap, questSnap] = await Promise.all([cafes().doc(cafeId).get(), quests().doc(questId).get()]);
  if (!cafeSnap.exists || !questSnap.exists) fail("not-found", "This café or quest is no longer available.");
  const cafe = cafeSnap.data()!;
  const quest = questSnap.data()!;

  /** Records the reason, removes the uploaded photo, and stops. */
  const reject = async (reason: string, terminal: boolean): Promise<never> => {
    await subRef.update({
      rejectReason: reason,
      ...(terminal ? { status: "rejected", submittedAt: FieldValue.serverTimestamp() } : {}),
    });
    await file.delete({ ignoreNotFound: true });
    fail("failed-precondition", reason);
  };

  // 1. Time limit, measured with server timestamps only.
  const startedAt = (sub.get("startedAt") as Timestamp).toDate();
  const limit = Number(quest.timeLimitMin ?? DEFAULT_TIME_LIMIT_MIN);
  if (isExpired(startedAt, now, limit)) await reject(`Time is up. The ${limit}-minute window has closed; start the quest again.`, true);

  // 2. Still at the café.
  try {
    verifyPosition(pos, cafe, "You left the café.");
  } catch (e) {
    await reject((e as Error).message, false);
  }

  // 3. Checked in today.
  const today = dayKey(now);
  const checkin = await db.collection("checkins").doc(`${uid}_${cafeId}_${today}`).get();
  if (!checkin.exists) await reject("Check in at this café today before submitting.", false);

  // 4. Photo exists, came from this user, and is small enough.
  const [exists] = await file.exists();
  if (!exists) fail("failed-precondition", "Your photo didn't finish uploading. Try submitting again.");
  const [meta] = await file.getMetadata();
  if (Number(meta.size) > MAX_PHOTO_BYTES || !String(meta.contentType).startsWith("image/jpeg")) {
    await reject("The photo is too large or not a JPEG. Retake it and try again.", false);
  }
  if (meta.metadata?.source !== "in_app_camera") {
    await reject("Quest photos must be taken with the in-app camera.", false);
  }

  // 5. Optional note (e.g. one-line review).
  let note: string | null = null;
  if (quest.proof === "photo_note") {
    note = typeof data.note === "string" ? data.note.trim() : "";
    if (note.length < 3 || note.length > 140) await reject("Add a short note (3 to 140 characters) for this quest.", false);
  }

  // 6. Time / visit rule.
  const rule = sanitizeTimeRule(quest.timeRule);
  if (rule) {
    const checkInAt = (checkin.get("createdAt") as Timestamp).toDate();
    const todays = await db.collection("checkins").where("uid", "==", uid).where("dayKey", "==", today).get();
    const earlier = await db.collection("checkins").where("uid", "==", uid).where("cafeId", "==", cafeId)
      .orderBy("createdAt", "desc").limit(10).get();
    const previous = earlier.docs.find((d) => d.get("dayKey") !== today);
    const prevDays = previous
      ? Math.floor((checkInAt.getTime() - (previous.get("createdAt") as Timestamp).toMillis()) / 86400000)
      : null;
    const reason = checkTimeRule(rule, {
      now,
      checkInAt,
      cafesToday: new Set(todays.docs.map((d) => d.get("cafeId"))).size,
      previousVisitWithinDays: prevDays,
      wasFirstCheckInToday: checkin.get("firstOfDay") === true,
    });
    if (reason) await reject(reason, false);
  }

  // Combos that include this quest; checked inside the transaction.
  const week = weekId(now);
  const combos = (await quests().where("type", "==", "combo").where("isActive", "==", true).get()).docs
    .filter((c) => Array.isArray(c.get("parts")) && (c.get("parts") as string[]).includes(questId));

  const userRef = users().doc(uid);
  const stampRef = userRef.collection("stamps").doc(cafeId);
  const photoRef = db.collection("photos").doc(photoId);

  const outcome = await db.runTransaction(async (tx) => {
    const badgeIds = [quest.badgeId, ...combos.map((c) => c.get("badgeId"))].filter((b): b is string => typeof b === "string" && !!b);
    const comboRefs = combos.map((c) => db.collection("submissions").doc(`${uid}_${c.id}_${week}`));
    const [user, stamp, freshSub, accepted, ...rest] = await Promise.all([
      tx.get(userRef),
      tx.get(stampRef),
      tx.get(subRef),
      tx.get(db.collection("submissions").where("uid", "==", uid).where("weekId", "==", week).where("status", "==", "accepted")),
      ...badgeIds.map((b) => tx.get(userRef.collection("badges").doc(b))),
      ...badgeIds.map((b) => tx.get(db.collection("badges").doc(b))),
      ...comboRefs.map((r) => tx.get(r)),
    ]);
    if (freshSub.get("status") !== "started") fail("already-exists", "This quest was already submitted.");
    const userBadges = rest.slice(0, badgeIds.length);
    const badgeDefs = rest.slice(badgeIds.length, badgeIds.length * 2);
    const comboDone = rest.slice(badgeIds.length * 2);

    const visibility = user.get("defaultPhotoPublic") === true ? "public" : "private";
    tx.create(photoRef, {
      uid, cafeId, questId,
      cafeName: cafe.name ?? "",
      questTitle: quest.title ?? "",
      ownerName: user.get("displayName") ?? "Explorer",
      storagePath,
      visibility,
      reportCount: 0,
      hidden: false,
      note,
      createdAt: FieldValue.serverTimestamp(),
    });
    tx.update(subRef, { status: "accepted", photoId, note, submittedAt: FieldValue.serverTimestamp(), rejectReason: null });

    let xp = 0;
    const extra: Record<string, unknown> = {};
    let returnVisit = false;
    if (!stamp.exists || stamp.get("state") !== "gold") {
      xp += Number(quest.xpReward ?? XP.questCompleted);
      const stampData = {
        cafeId, cafeName: cafe.name ?? "", state: "gold", goldAt: FieldValue.serverTimestamp(),
        cafePhoto: Array.isArray(cafe.photos) && cafe.photos.length ? cafe.photos[0] : null,
      };
      if (stamp.exists) tx.update(stampRef, stampData);
      else tx.create(stampRef, { ...stampData, firstVisitAt: FieldValue.serverTimestamp() });
      extra.goldStampCount = FieldValue.increment(1);
    } else {
      xp += XP.returnVisitQuest;
      returnVisit = true;
    }

    const earned: { id: string; name: string }[] = [];
    let newBadges = 0;
    const grant = (badgeId: string | undefined, sourceQuestId: string) => {
      if (!badgeId) return;
      const i = badgeIds.indexOf(badgeId);
      if (i < 0 || userBadges[i].exists || earned.some((e) => e.id === badgeId)) return;
      const def = badgeDefs[i];
      tx.create(userRef.collection("badges").doc(badgeId), {
        badgeId,
        questId: sourceQuestId,
        name: def.get("name") ?? badgeId,
        rarity: def.get("rarity") ?? "common",
        earnedAt: FieldValue.serverTimestamp(),
      });
      earned.push({ id: badgeId, name: def.get("name") ?? badgeId });
      newBadges++;
    };
    grant(quest.badgeId, questId);

    const acceptedIds = new Set<string>(accepted.docs.map((d) => d.get("questId") as string));
    acceptedIds.add(questId);
    const completedCombos: { id: string; title: string }[] = [];
    combos.forEach((c, i) => {
      if (comboDone[i].exists) return;
      if (!comboComplete(c.get("parts") as string[], acceptedIds)) return;
      tx.create(comboRefs[i], {
        uid, questId: c.id, weekId: week, type: "combo", status: "accepted", submittedAt: FieldValue.serverTimestamp(),
      });
      xp += Number(c.get("xpReward") ?? XP.comboQuest);
      grant(c.get("badgeId"), c.id);
      completedCombos.push({ id: c.id, title: c.get("title") ?? "Combo quest" });
    });
    if (newBadges) extra.badgeCount = FieldValue.increment(newBadges);

    const xpResult: XpResult = addXp(tx, userRef, user.data(), xp, extra);
    return { xp, xpResult, earned, completedCombos, visibility, returnVisit };
  });

  // Notifications after the rewards are safely stored.
  await notifyUser(uid, "rewards", {
    type: "quest",
    title: outcome.returnVisit ? "Return-visit quest complete" : "Gold stamp earned!",
    // Quest titles are sentences ("Photograph your cup's reflection."): drop the end mark so " at <café>" reads naturally.
    body: `${String(quest.title ?? "Quest").replace(/[.!?]+\s*$/, "")} at ${cafe.name}. +${outcome.xp} XP`,
    cafeId,
  });
  for (const b of outcome.earned) {
    await notifyUser(uid, "rewards", { type: "badge", title: "New badge added to your Stash!", body: b.name, route: "/passport" });
  }
  if (outcome.xpResult.levelAfter > outcome.xpResult.levelBefore) {
    await notifyUser(uid, "rewards", {
      type: "level",
      title: `Level up! You're now a ${outcome.xpResult.levelTitle}`,
      body: `You reached level ${outcome.xpResult.levelAfter}.`,
      route: "/passport",
    });
  }

  return {
    photoId,
    visibility: outcome.visibility,
    stampState: "gold",
    returnVisit: outcome.returnVisit,
    xpAwarded: outcome.xp,
    xpTotal: outcome.xpResult.xpAfter,
    levelUp: outcome.xpResult.levelAfter > outcome.xpResult.levelBefore,
    level: outcome.xpResult.levelAfter,
    levelTitle: outcome.xpResult.levelTitle,
    badges: outcome.earned,
    combos: outcome.completedCombos,
  };
});

/** Picks a quest for each café, avoiding ones used there in the last 8 weeks. */
export async function rotateAllQuests(now = new Date()): Promise<number> {
  const pool = (await quests().where("isActive", "==", true).where("type", "==", "single").get()).docs.map((d) => d.id);
  if (pool.length === 0) {
    logger.warn("rotateQuests: no active quests in the pool");
    return 0;
  }
  const week = weekId(now);
  const active = await cafes().where("isActive", "==", true).get();
  const writer = db.bulkWriter();
  for (const c of active.docs) {
    const history = (c.get("questHistory") as string[] | undefined) ?? [];
    const fresh = pool.filter((q) => !history.includes(q));
    const choices = fresh.length ? fresh : pool;
    const pick = choices[Math.floor(Math.random() * choices.length)];
    writer.update(c.ref, { activeQuestId: pick, activeQuestWeek: week, questHistory: [...history, pick].slice(-8) });
  }
  await writer.close();
  return active.size;
}

/** SDD rotateQuests (CF, Monday 00:00 PHT) plus the "new quests" notification. */
export const rotateQuests = onSchedule({ schedule: "0 0 * * 1", timeZone: TIMEZONE, region: REGION }, async () => {
  const n = await rotateAllQuests();
  logger.info(`rotateQuests: ${n} cafés updated`);
  if (n === 0) return;
  const audience = await users().where("fcmToken", "!=", null).get();
  await pushToUsers(audience.docs, "newQuests", {
    type: "new_quests",
    title: "New café quests are live",
    body: "A fresh week of quests just dropped. Check in and go for gold!",
    route: "/explore",
  });
});
