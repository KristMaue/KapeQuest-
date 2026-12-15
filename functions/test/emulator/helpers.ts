import { expect, vi } from "vitest";
import { GeoPoint } from "firebase-admin/firestore";
import type { CallableRequest } from "firebase-functions/v2/https";
import { db } from "../../src/admin";

export const PROJECT = process.env.GCLOUD_PROJECT!;
if (PROJECT !== "demo-kapequest-test") throw new Error("Run these with `npm run test:emulator`.");

/** Deletes every Auth account in the test project. */
export async function clearAuth() {
  const host = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  const res = await fetch(`http://${host}/emulator/v1/projects/${PROJECT}/accounts`, { method: "DELETE" });
  if (!res.ok) throw new Error(`Couldn't clear the Auth emulator (${res.status}). Is it running?`);
}

/** Wipes the test project only; the kapequest data in the emulator is untouched. */
export async function clearFirestore() {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  const res = await fetch(`http://${host}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, { method: "DELETE" });
  if (!res.ok) throw new Error(`Couldn't clear the Firestore emulator (${res.status}). Is it running?`);
}

/** Pins the clock (Date only; real timers keep running for the SDK). PHT wall time. */
export function setNow(iso: string) {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date(`${iso}+08:00`));
}

export function restoreClock() {
  vi.useRealTimers();
}

interface Caller {
  admin?: boolean;
  verified?: boolean;
  /** When the user last signed in, in seconds; defaults to now. */
  authTime?: number;
}

/** Runs a callable function as a signed-in user, the way the app would. */
export function call<T>(
  fn: { run(req: CallableRequest<unknown>): T },
  uid: string,
  data: Record<string, unknown>,
  caller: Caller = {},
): T {
  return fn.run({
    data,
    auth: {
      uid,
      token: {
        email_verified: caller.verified ?? true,
        admin: caller.admin ?? false,
        firebase: { sign_in_provider: "password" },
        auth_time: caller.authTime ?? Math.floor(Date.now() / 1000),
      },
      rawToken: "",
    },
    rawRequest: {} as CallableRequest["rawRequest"],
    acceptsStreaming: false,
  } as unknown as CallableRequest<unknown>);
}

/** Expects an HttpsError with this code. */
export async function expectFail(p: Promise<unknown>, code: string) {
  await expect(p).rejects.toMatchObject({ code });
}

/** CIT-U, Cebu City. */
export const CAFE_POS = { lat: 10.2957, lng: 123.8812 };

/** A phone standing at the café with a good GPS fix. */
export const atCafe = { ...CAFE_POS, accuracy: 10, isMocked: false };

export async function seedCafe(id: string, extra: Record<string, unknown> = {}) {
  await db.collection("cafes").doc(id).set({
    name: `Café ${id}`,
    geo: new GeoPoint(CAFE_POS.lat, CAFE_POS.lng),
    checkInRadiusM: 50,
    isActive: true,
    photos: [],
    activeQuestId: null,
    rating: null,
    ...extra,
  });
}

export async function seedUser(uid: string, extra: Record<string, unknown> = {}) {
  await db.collection("users").doc(uid).set({ displayName: `Explorer ${uid}`, xp: 0, level: 1, ...extra });
}

export const doc = async (path: string) => (await db.doc(path).get()).data();
