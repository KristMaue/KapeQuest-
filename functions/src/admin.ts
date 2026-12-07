import { initializeApp, getApps } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";

if (getApps().length === 0) initializeApp();

export const db = getFirestore();
export const auth = getAuth();
export const storage = getStorage();

/** All weekly logic uses this timezone (requirements: Asia/Manila). */
export const TIMEZONE = "Asia/Manila";
export const REGION = "asia-southeast1";
