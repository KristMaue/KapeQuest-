import * as functionsV1 from "firebase-functions/v1";
import { onCall } from "firebase-functions/v2/https";
import { FieldValue } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { randomUUID } from "node:crypto";
import { auth, db, REGION, storage } from "./admin";
import { enforceAppCheck, fail, requireAdmin, requireUser, users } from "./common";

export const DEFAULT_NOTIF_PREFS = { newQuests: true, winner: true, voteReminder: true, rewards: true, account: true };

/** Creates users/{uid} the first time; never overwrites XP, level or role. */
async function createProfileIfMissing(uid: string, seed: { displayName?: string | null; email?: string | null; photoURL?: string | null }) {
  const ref = users().doc(uid);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) return;
    const fallback = seed.email ? seed.email.split("@")[0] : "Explorer";
    const name = (seed.displayName ?? "").trim() || fallback;
    tx.create(ref, {
      displayName: name.slice(0, 30),
      email: seed.email ?? null,
      avatarUrl: seed.photoURL ?? null,
      role: "explorer",
      xp: 0,
      level: 1,
      defaultPhotoPublic: false,
      notifPrefs: DEFAULT_NOTIF_PREFS,
      stampCount: 0,
      goldStampCount: 0,
      badgeCount: 0,
      createdAt: FieldValue.serverTimestamp(),
    });
  });
}

/** SDD onUserCreate: every new Auth account gets a profile document. */
export const onUserCreate = functionsV1.region(REGION).auth.user().onCreate(async (user) => {
  await createProfileIfMissing(user.uid, user);
});

/**
 * Called by the app right after sign-up or sign-in. Covers the moment before
 * onUserCreate has run, and carries the name typed on the sign-up form.
 */
export const ensureProfile = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const c = requireUser(req, { verified: false });
  const record = await auth.getUser(c.uid);
  const typed = typeof req.data?.displayName === "string" ? req.data.displayName.trim().slice(0, 30) : null;
  await createProfileIfMissing(c.uid, { ...record, displayName: typed || record.displayName });
  // If onUserCreate won the race before the sign-up name was set, apply it.
  // (Users may rename themselves anyway, so this grants nothing new.)
  if (typed && typed.length >= 2) await users().doc(c.uid).update({ displayName: typed });
  return { ok: true };
});

/**
 * SDD deleteAccount (Data Privacy Act 2012). Removes the profile, its
 * subcollections, photos and files, check-ins, submissions and reports, then
 * the Auth account. Ballots are kept in weekly totals without the user id.
 */
export const deleteAccount = onCall({ region: REGION, enforceAppCheck, timeoutSeconds: 300 }, async (req) => {
  const c = requireUser(req, { verified: false });
  const fiveMinutes = 5 * 60;
  if (Date.now() / 1000 - c.authTime > fiveMinutes) {
    fail("failed-precondition", "For your security, sign in again and then delete your account.");
  }
  const uid = c.uid;

  // Storage: quest photos and avatar.
  const bucket = storage.bucket();
  await Promise.all([
    bucket.deleteFiles({ prefix: `quest_photos/${uid}/` }),
    bucket.deleteFiles({ prefix: `avatars/${uid}/` }),
  ]);

  // Top-level documents owned by the user.
  const writer = db.bulkWriter();
  // Deleting reviews also updates each café's rating (onReviewWrite).
  for (const [col, field] of [
    ["photos", "uid"], ["submissions", "uid"], ["checkins", "uid"], ["reviews", "uid"], ["reports", "reporterUid"],
  ] as const) {
    const snap = await db.collection(col).where(field, "==", uid).get();
    snap.docs.forEach((d) => writer.delete(d.ref));
  }
  // Reports filed against this user's photos and reviews are moot once those are gone.
  for (const field of ["photoOwnerUid", "reviewOwnerUid"]) {
    const ownReports = await db.collection("reports").where(field, "==", uid).get();
    ownReports.docs.forEach((d) => writer.delete(d.ref));
  }

  // Ballots: re-key without the uid so weekly totals stay intact.
  const ballots = await db.collection("ballots").where("uid", "==", uid).get();
  for (const b of ballots.docs) {
    const data = b.data();
    writer.create(db.collection("ballots").doc(`${data.weekId}_anon_${randomUUID()}`), {
      weekId: data.weekId,
      rankings: data.rankings ?? [],
      uid: null,
      anonymized: true,
      updatedAt: data.updatedAt ?? FieldValue.serverTimestamp(),
    });
    writer.delete(b.ref);
  }
  await writer.close();

  // users/{uid} and all of its subcollections (stamps, badges, favorites, notifications).
  await db.recursiveDelete(users().doc(uid));
  await auth.deleteUser(uid);
  logger.info(`account deleted: ${uid}`);
  return { ok: true };
});

/** Grants or removes the admin custom claim. Only existing admins may call it. */
export const setAdmin = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  requireAdmin(req);
  const email = typeof req.data?.email === "string" ? req.data.email.trim() : "";
  const makeAdmin = req.data?.admin !== false;
  if (!email) fail("invalid-argument", "Enter the user's email address.");
  let user;
  try {
    user = await auth.getUserByEmail(email);
  } catch {
    fail("not-found", "No account uses that email.");
  }
  await auth.setCustomUserClaims(user.uid, { ...(user.customClaims ?? {}), admin: makeAdmin });
  await users().doc(user.uid).set({ role: makeAdmin ? "admin" : "explorer" }, { merge: true });
  return { ok: true, uid: user.uid };
});
