import { onCall } from "firebase-functions/v2/https";
import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { db, REGION } from "./admin";
import { addXp, cafes, enforceAppCheck, fail, num, quests, requireUser, str, users, type XpResult } from "./common";
import { notifyUser } from "./notify";
import { distanceMeters, isValidCoordinate } from "./shared/geo";
import { XP } from "./shared/levels";
import { dayKey, weekId } from "./shared/time";

/** Worse than this, a GPS fix can't prove the user is inside a 50 m radius. */
export const MAX_ACCURACY_M = 100;

export interface PositionInput {
  lat: number;
  lng: number;
  accuracy: number;
  isMocked: boolean;
}

export function readPosition(data: Record<string, unknown>): PositionInput {
  const lat = num(data.lat, "latitude");
  const lng = num(data.lng, "longitude");
  if (!isValidCoordinate(lat, lng)) fail("invalid-argument", "Your location looks invalid. Try again.");
  return {
    lat,
    lng,
    accuracy: typeof data.accuracy === "number" ? data.accuracy : 0,
    isMocked: data.isMocked === true,
  };
}

/** Shared by check-in and quest submission. Returns the distance in metres. */
export function verifyPosition(pos: PositionInput, cafe: FirebaseFirestore.DocumentData, leftMessage: string): number {
  if (pos.isMocked) {
    fail("permission-denied", "Fake location detected. Turn off any mock-location app and try again.");
  }
  if (pos.accuracy > MAX_ACCURACY_M) {
    fail("failed-precondition", "Your GPS signal is too weak right now. Step near a window or outside and try again.");
  }
  const geo = cafe.geo as FirebaseFirestore.GeoPoint | undefined;
  if (!geo) fail("failed-precondition", "This café has no location yet. Please try another café.");
  const radius = Math.min(100, Math.max(50, Number(cafe.checkInRadiusM ?? 50)));
  const d = distanceMeters(pos.lat, pos.lng, geo.latitude, geo.longitude);
  if (d > radius) {
    fail("failed-precondition", `${leftMessage} You're about ${Math.round(d)} m away; you need to be within ${radius} m.`);
  }
  return d;
}

/** SDD checkIn (CF). Verifies GPS on the server and awards the first visit stamp. */
export const checkIn = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const caller = requireUser(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const cafeId = str(data.cafeId, "café");
  const pos = readPosition(data);

  const cafeSnap = await cafes().doc(cafeId).get();
  if (!cafeSnap.exists || cafeSnap.get("isActive") !== true) fail("not-found", "This café isn't available right now.");
  const cafe = cafeSnap.data()!;
  verifyPosition(pos, cafe, "Move closer to the café to check in.");

  const now = new Date();
  const today = dayKey(now);
  const week = weekId(now);
  const uid = caller.uid;
  const checkinRef = db.collection("checkins").doc(`${uid}_${cafeId}_${today}`);
  const stampRef = users().doc(uid).collection("stamps").doc(cafeId);
  const userRef = users().doc(uid);

  const result = await db.runTransaction(async (tx) => {
    const [existing, stamp, user, firstToday] = await Promise.all([
      tx.get(checkinRef),
      tx.get(stampRef),
      tx.get(userRef),
      tx.get(db.collection("checkins").where("cafeId", "==", cafeId).where("dayKey", "==", today).limit(1)),
    ]);
    if (existing.exists) fail("already-exists", "You already checked in here today. Come back tomorrow!");

    tx.create(checkinRef, {
      uid,
      cafeId,
      cafeName: cafe.name ?? "",
      weekId: week,
      dayKey: today,
      lat: pos.lat,
      lng: pos.lng,
      firstOfDay: firstToday.empty,
      createdAt: FieldValue.serverTimestamp(),
    });

    let xp: XpResult | null = null;
    let newStamp = false;
    if (!stamp.exists) {
      newStamp = true;
      tx.create(stampRef, {
        cafeId,
        cafeName: cafe.name ?? "",
        cafePhoto: Array.isArray(cafe.photos) && cafe.photos.length ? cafe.photos[0] : null,
        state: "visit",
        firstVisitAt: FieldValue.serverTimestamp(),
        goldAt: null,
      });
      xp = addXp(tx, userRef, user.data(), XP.firstCheckIn, { stampCount: FieldValue.increment(1) });
    }
    return { newStamp, xp, stampState: stamp.exists ? (stamp.get("state") as string) : "visit" };
  });

  let activeQuest = null;
  if (typeof cafe.activeQuestId === "string" && cafe.activeQuestId) {
    const q = await quests().doc(cafe.activeQuestId).get();
    if (q.exists && q.get("isActive") === true) activeQuest = { id: q.id, title: q.get("title") };
  }

  if (result.newStamp) {
    await notifyUser(uid, "rewards", {
      type: "stamp",
      title: "Visit stamp collected",
      body: `${cafe.name} is now in your passport. +${XP.firstCheckIn} XP`,
      cafeId,
    });
  }
  if (result.xp && result.xp.levelAfter > result.xp.levelBefore) {
    await notifyUser(uid, "rewards", {
      type: "level",
      title: `Level up! You're now a ${result.xp.levelTitle}`,
      body: `You reached level ${result.xp.levelAfter}. Keep exploring Cebu's cafés.`,
      route: "/passport",
    });
  }

  return {
    checkinId: checkinRef.id,
    newStamp: result.newStamp,
    stampState: result.stampState,
    xpAwarded: result.xp ? XP.firstCheckIn : 0,
    xpTotal: result.xp?.xpAfter ?? null,
    levelUp: result.xp != null && result.xp.levelAfter > result.xp.levelBefore,
    level: result.xp?.levelAfter ?? null,
    levelTitle: result.xp?.levelTitle ?? null,
    activeQuest,
    checkedInAt: Timestamp.now().toMillis(),
  };
});
