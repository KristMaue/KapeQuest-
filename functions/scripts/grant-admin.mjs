#!/usr/bin/env node
// Bootstraps the first administrator (later admins can be added in the app).
//
//   Emulator:      node scripts/grant-admin.mjs you@example.com --emulator
//   Real project:  GOOGLE_APPLICATION_CREDENTIALS=key.json node scripts/grant-admin.mjs you@example.com --project=<id>
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";

const require = createRequire(import.meta.url);
const argv = process.argv.slice(2);
const email = argv.find((a) => !a.startsWith("--"));
const emulator = argv.includes("--emulator");
let projectId = argv.find((a) => a.startsWith("--project="))?.split("=")[1];
if (!email) { console.error("Usage: node scripts/grant-admin.mjs <email> [--emulator | --project=<id>] [--revoke]"); process.exit(1); }
if (emulator) {
  process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
  process.env.FIREBASE_AUTH_EMULATOR_HOST ??= "127.0.0.1:9099";
  projectId ??= JSON.parse(readFileSync(new URL("../../.firebaserc", import.meta.url))).projects.default;
}
const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");
initializeApp(projectId ? { projectId } : undefined);
const admin = !argv.includes("--revoke");
const user = await getAuth().getUserByEmail(email);
await getAuth().setCustomUserClaims(user.uid, { ...(user.customClaims ?? {}), admin });
await getFirestore().collection("users").doc(user.uid).set({ role: admin ? "admin" : "explorer" }, { merge: true });
console.log(`${email} is ${admin ? "now an admin" : "no longer an admin"}. They must sign out and back in.`);
