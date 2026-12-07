#!/usr/bin/env node
// Seeds badges, the SDD quest pool, and (optionally) fictional sample cafés.
//
//   Emulator:   npm run build && node scripts/seed.mjs --emulator
//   Real project (asks for confirmation):
//               GOOGLE_APPLICATION_CREDENTIALS=key.json node scripts/seed.mjs --project=<id> [--no-sample-cafes]
//
// It never creates check-ins, votes, leaderboard rows or weekly results.
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { createInterface } from "node:readline/promises";
import { badges, quests, sampleCafes } from "./seed-data.mjs";

const require = createRequire(import.meta.url);
const args = new Set(process.argv.slice(2));
const flag = (name) => [...args].find((a) => a.startsWith(`--${name}=`))?.split("=")[1];
const useEmulator = args.has("--emulator");
const withSamples = !args.has("--no-sample-cafes");
let projectId = flag("project");

if (useEmulator) {
  process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
  process.env.FIREBASE_AUTH_EMULATOR_HOST ??= "127.0.0.1:9099";
  projectId ??= JSON.parse(readFileSync(new URL("../../.firebaserc", import.meta.url))).projects.default;
} else if (!projectId) {
  console.error("Pass --emulator, or --project=<firebase-project-id> for a real project.");
  process.exit(1);
} else {
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  const answer = await rl.question(`Seed project "${projectId}"${withSamples ? " INCLUDING sample cafés" : ""}? Type the project id to confirm: `);
  rl.close();
  if (answer.trim() !== projectId) { console.log("Cancelled."); process.exit(1); }
}

const { initializeApp } = require("firebase-admin/app");
const { getFirestore, GeoPoint, FieldValue } = require("firebase-admin/firestore");
const { encodeGeohash } = require("../lib/shared/geo.js");
const { weekId } = require("../lib/shared/time.js");

initializeApp({ projectId });
const db = getFirestore();
const writer = db.bulkWriter();

for (const b of badges) {
  const { id, ...data } = b;
  writer.set(db.collection("badges").doc(id), { ...data, iconUrl: data.icon }, { merge: true });
}
for (const qd of quests) {
  const { id, ...data } = qd;
  writer.set(db.collection("quests").doc(id), { ...data, updatedAt: FieldValue.serverTimestamp() }, { merge: true });
}

if (withSamples) {
  const pool = quests.filter((x) => x.type === "single" && x.isActive).map((x) => x.id);
  const week = weekId(new Date());
  sampleCafes.forEach((c, i) => {
    const { id, lat, lng, hours, ...rest } = c;
    const cleanHours = Object.fromEntries(Object.entries(hours).filter(([, v]) => v));
    const questId = pool[(i * 7) % pool.length];
    writer.set(db.collection("cafes").doc(id), {
      ...rest,
      hours: cleanHours,
      geo: new GeoPoint(lat, lng),
      geohash: encodeGeohash(lat, lng, 9),
      nameLower: rest.name.toLowerCase(),
      checkInRadiusM: 50,
      photos: [],
      isActive: true,
      isSample: true,
      activeQuestId: questId,
      activeQuestWeek: week,
      questHistory: [questId],
      createdAt: FieldValue.serverTimestamp(),
    }, { merge: true });
  });
}

await writer.close();
console.log(`Seeded ${badges.length} badges, ${quests.length} quests${withSamples ? `, ${sampleCafes.length} SAMPLE cafés` : ""} into ${projectId}.`);
