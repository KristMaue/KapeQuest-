import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";
import { defineBoolean } from "firebase-functions/params";
import { FieldValue, type Transaction, type DocumentReference } from "firebase-admin/firestore";
import { db } from "./admin";
import { levelFor } from "./shared/levels";

/**
 * Set ENFORCE_APP_CHECK=true in functions/.env.<project> once App Check is
 * registered for the Android and iOS apps (docs/SETUP.md). It stays off for
 * the emulator, where there is no attestation provider.
 */
export const enforceAppCheck = defineBoolean("ENFORCE_APP_CHECK", { default: false });

export function fail(code: ConstructorParameters<typeof HttpsError>[0], message: string): never {
  throw new HttpsError(code, message);
}

export interface Caller {
  uid: string;
  admin: boolean;
  emailVerified: boolean;
  authTime: number; // seconds since epoch
}

/** Signed in, and email verified unless the account came from Google or Apple. */
export function requireUser(req: CallableRequest, opts: { verified?: boolean } = {}): Caller {
  const auth = req.auth;
  if (!auth) fail("unauthenticated", "Sign in to continue.");
  const t = auth.token;
  const provider = t.firebase?.sign_in_provider;
  const emailVerified = t.email_verified === true || provider === "google.com" || provider === "apple.com";
  if (opts.verified !== false && !emailVerified) {
    fail("permission-denied", "Verify your email address first. Check your inbox for the link.");
  }
  return { uid: auth.uid, admin: t.admin === true, emailVerified, authTime: Number(t.auth_time ?? 0) };
}

export function requireAdmin(req: CallableRequest): Caller {
  const c = requireUser(req, { verified: false });
  if (!c.admin) fail("permission-denied", "Admins only.");
  return c;
}

export function str(v: unknown, field: string, max = 200): string {
  if (typeof v !== "string" || v.trim().length === 0 || v.length > max) {
    fail("invalid-argument", `Missing or invalid ${field}.`);
  }
  return v.trim();
}

export function num(v: unknown, field: string): number {
  if (typeof v !== "number" || !Number.isFinite(v)) fail("invalid-argument", `Missing or invalid ${field}.`);
  return v;
}

export interface XpResult {
  xpBefore: number;
  xpAfter: number;
  levelBefore: number;
  levelAfter: number;
  levelTitle: string;
}

/**
 * Adds XP inside a transaction. [userData] must have been read in the same
 * transaction (Firestore requires all reads before writes).
 */
export function addXp(
  tx: Transaction,
  userRef: DocumentReference,
  userData: FirebaseFirestore.DocumentData | undefined,
  amount: number,
  extra: Record<string, unknown> = {},
): XpResult {
  const before = Number(userData?.xp ?? 0);
  const after = before + amount;
  const lb = levelFor(before);
  const la = levelFor(after);
  tx.set(userRef, { xp: after, level: la.level, updatedAt: FieldValue.serverTimestamp(), ...extra }, { merge: true });
  return { xpBefore: before, xpAfter: after, levelBefore: lb.level, levelAfter: la.level, levelTitle: la.title };
}

export const users = () => db.collection("users");
export const cafes = () => db.collection("cafes");
export const quests = () => db.collection("quests");
export const badges = () => db.collection("badges");
