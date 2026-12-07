import { onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { db, REGION, TIMEZONE } from "./admin";
import { cafes, enforceAppCheck, fail, requireUser, users } from "./common";
import { pushToUsers } from "./notify";
import { ballotDelta, rankRows, rateLimit, validateRankings } from "./shared/scoring";
import { isVotingOpen, previousWeekId, votingClosesAt, weekId } from "./shared/time";

const boardRef = (week: string) => db.collection("leaderboard").doc(week);

/**
 * SDD castBallot (CF). Saves or replaces the user's ranked ballot for this
 * week and adjusts café totals in one transaction. Only cafés with a verified
 * check-in this week can be ranked.
 */
export const castBallot = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireUser(req);
  const rankings = req.data?.rankings;
  const invalid = validateRankings(rankings);
  if (invalid) fail("invalid-argument", invalid);
  const ranks = rankings as string[];

  const now = new Date();
  if (!isVotingOpen(now)) fail("failed-precondition", "Voting for this week has closed. A new round opens Monday.");
  const week = weekId(now);

  // Eligibility: a check-in at each café during this week.
  const visited = await db.collection("checkins").where("uid", "==", uid).where("weekId", "==", week).get();
  const visitedIds = new Set(visited.docs.map((d) => d.get("cafeId") as string));
  const notVisited = ranks.filter((id) => !visitedIds.has(id));
  if (notVisited.length) fail("permission-denied", "You can only rank cafés you checked in at this week.");

  const cafeDocs = await db.getAll(...ranks.map((id) => cafes().doc(id)));
  const cafeInfo = new Map(cafeDocs.map((d) => [d.id, {
    name: (d.get("name") as string) ?? "",
    photo: Array.isArray(d.get("photos")) && d.get("photos").length ? d.get("photos")[0] : null,
  }]));

  const ballotRef = db.collection("ballots").doc(`${week}_${uid}`);
  await db.runTransaction(async (tx) => {
    const [old, board] = await Promise.all([tx.get(ballotRef), tx.get(boardRef(week))]);
    // closeWeek marks the week closed before it reads the totals, so a ballot
    // either lands before that (and is counted) or is refused here.
    if (board.get("status") === "closed") {
      fail("failed-precondition", "Voting for this week has closed. A new round opens Monday.");
    }
    const nowMs = now.getTime();
    const times = ((old.get("editTimes") as number[] | undefined) ?? []);
    const limit = rateLimit(times, nowMs);
    if (!limit.allowed) fail("resource-exhausted", "Too many changes in the last hour. Try again later.");

    const oldRanks = old.exists ? (old.get("rankings") as string[]) : null;
    const delta = ballotDelta(oldRanks, ranks);
    const rowRefs = [...delta.keys()].map((id) => boardRef(week).collection("cafes").doc(id));
    const rows = rowRefs.length ? await tx.getAll(...rowRefs) : [];

    rows.forEach((row) => {
      const d = delta.get(row.id)!;
      const info = cafeInfo.get(row.id);
      tx.set(row.ref, {
        cafeId: row.id,
        points: FieldValue.increment(d.points),
        voterCount: FieldValue.increment(d.voters),
        ...(info ? { cafeName: info.name, cafePhoto: info.photo } : {}),
        updatedAt: FieldValue.serverTimestamp(),
      }, { merge: true });
    });
    tx.set(boardRef(week), {
      weekId: week,
      status: "open",
      closesAt: Timestamp.fromDate(votingClosesAt(now)),
      ballotCount: FieldValue.increment(old.exists ? 0 : 1),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    tx.set(ballotRef, {
      uid,
      weekId: week,
      rankings: ranks,
      editCount: FieldValue.increment(old.exists ? 1 : 0),
      editTimes: [...limit.kept, nowMs],
      createdAt: old.exists ? old.get("createdAt") : FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  return { ok: true, weekId: week, rankings: ranks };
});

/** Ranks the week and saves weeklyResults. Safe to run more than once. */
export async function closeWeek(week: string): Promise<{ winner: string | null; count: number }> {
  // Close first, then read: castBallot checks this status inside its
  // transaction, so no ballot can change the totals after they are read.
  await boardRef(week).set({ weekId: week, status: "closed", closedAt: FieldValue.serverTimestamp() }, { merge: true });
  const rowsSnap = await boardRef(week).collection("cafes").get();
  const ranked = rankRows(rowsSnap.docs.map((d) => ({
    cafeId: d.id,
    points: Number(d.get("points") ?? 0),
    voterCount: Number(d.get("voterCount") ?? 0),
    cafeName: (d.get("cafeName") as string) ?? "",
    cafePhoto: (d.get("cafePhoto") as string | null) ?? null,
  })));

  const writer = db.bulkWriter();
  ranked.forEach((r, i) => writer.update(boardRef(week).collection("cafes").doc(r.cafeId), { rank: i + 1 }));
  const top10 = ranked.slice(0, 10).map((r, i) => ({ ...r, rank: i + 1 }));
  writer.set(db.collection("weeklyResults").doc(week), {
    weekId: week,
    winnerCafeId: top10[0]?.cafeId ?? null,
    winnerName: top10[0]?.cafeName ?? null,
    winnerPhoto: top10[0]?.cafePhoto ?? null,
    winnerPoints: top10[0]?.points ?? 0,
    winnerVoters: top10[0]?.voterCount ?? 0,
    top10,
    announced: false,
    announcedAt: null,
    closedAt: FieldValue.serverTimestamp(),
  }, { merge: true });
  await writer.close();
  return { winner: top10[0]?.cafeId ?? null, count: ranked.length };
}

/** SDD closeWeeklyCycle (CF, Sunday 23:59 PHT). */
export const closeWeeklyCycle = onSchedule({ schedule: "59 23 * * 0", timeZone: TIMEZONE, region: REGION }, async () => {
  const week = weekId(new Date());
  const r = await closeWeek(week);
  logger.info(`closeWeeklyCycle ${week}: ${r.count} cafés ranked, winner ${r.winner}`);
});

/** Marks last week's result as announced; the app's banner and Hall of Fame read it. */
export async function announceWeek(week: string): Promise<FirebaseFirestore.DocumentData | null> {
  const ref = db.collection("weeklyResults").doc(week);
  const snap = await ref.get();
  if (!snap.exists) return null;
  if (snap.get("announced") === true) return snap.data()!;
  await ref.update({ announced: true, announcedAt: FieldValue.serverTimestamp() });
  return snap.data()!;
}

/** Monday 08:00 PHT: announce the Café of the Week. */
export const announceCafeOfWeek = onSchedule({ schedule: "0 8 * * 1", timeZone: TIMEZONE, region: REGION }, async () => {
  const week = previousWeekId(new Date());
  // Normally closed at Sunday 23:59; close now if that run was missed.
  const existing = await db.collection("weeklyResults").doc(week).get();
  if (!existing.exists) await closeWeek(week);
  const result = await announceWeek(week);
  if (!result?.winnerCafeId) {
    logger.info(`announce ${week}: no votes, nothing to announce`);
    return;
  }
  const audience = await users().where("fcmToken", "!=", null).get();
  await pushToUsers(audience.docs, "winner", {
    type: "cafe_of_week",
    title: `Café of the Week: ${result.winnerName}`,
    body: `${result.winnerName} won with ${result.winnerPoints} points from ${result.winnerVoters} explorers.`,
    cafeId: result.winnerCafeId,
  }, { inbox: false });
});

/** Saturday 18:00 PHT: remind users who checked in this week but haven't voted. */
export const voteReminder = onSchedule({ schedule: "0 18 * * 6", timeZone: TIMEZONE, region: REGION }, async () => {
  const week = weekId(new Date());
  const [checkins, ballots] = await Promise.all([
    db.collection("checkins").where("weekId", "==", week).select("uid").get(),
    db.collection("ballots").where("weekId", "==", week).select("uid").get(),
  ]);
  const voted = new Set(ballots.docs.map((d) => d.get("uid")));
  const uids = [...new Set(checkins.docs.map((d) => d.get("uid") as string))].filter((u) => !voted.has(u));
  if (!uids.length) return;
  const docs: FirebaseFirestore.QueryDocumentSnapshot[] = [];
  for (let i = 0; i < uids.length; i += 300) {
    const snaps = await db.getAll(...uids.slice(i, i + 300).map((u) => users().doc(u)));
    docs.push(...snaps.filter((s) => s.exists) as FirebaseFirestore.QueryDocumentSnapshot[]);
  }
  await pushToUsers(docs, "voteReminder", {
    type: "vote_reminder",
    title: "Rank your cafés before Sunday midnight",
    body: "You visited cafés this week. Cast your vote for the Café of the Week!",
    route: "/leaderboard",
  }, { inbox: true });
});
