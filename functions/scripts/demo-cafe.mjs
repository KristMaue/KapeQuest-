#!/usr/bin/env node
// A clearly labelled sample café on the CIT-U campus, so check-in and quests
// can be shown live during a presentation there. It is not a real café: the
// app tags it "Sample" everywhere it appears.
//
//   node functions/scripts/demo-cafe.mjs --emulator                 # add or update it
//   node functions/scripts/demo-cafe.mjs --emulator --at 10.2953,123.8809   # move the pin
//   node functions/scripts/demo-cafe.mjs --emulator --remove        # hide it again
//
// --remove sets isActive: false (like the other sample cafés) instead of
// deleting it, so stamps and photos earned there during the demo stay valid.

import { createRequire } from "node:module";
import { readFileSync } from "node:fs";

const require = createRequire(import.meta.url);
const args = process.argv.slice(2);
if (!args.includes("--emulator")) {
  console.error("Pass --emulator. This sample café is for local demos only.");
  process.exit(1);
}

const ID = "sample-citu-demo";
// CIT-U main campus, N. Bacalso Avenue, Cebu City.
let [lat, lng] = [10.29568, 123.88022];
const at = args.indexOf("--at");
if (at >= 0) {
  [lat, lng] = String(args[at + 1]).split(",").map(Number);
  if (!(Math.abs(lat) <= 90 && Math.abs(lng) <= 180)) {
    console.error("--at takes latitude,longitude, for example --at 10.2953,123.8809");
    process.exit(1);
  }
}

process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
const projectId = JSON.parse(readFileSync(new URL("../../.firebaserc", import.meta.url))).projects.default;
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, GeoPoint, FieldValue } = require("firebase-admin/firestore");
const { encodeGeohash } = require("../lib/shared/geo.js");
const { weekId } = require("../lib/shared/time.js");
initializeApp({ projectId });
const db = getFirestore();
const ref = db.collection("cafes").doc(ID);

if (args.includes("--remove")) {
  await ref.set({ isActive: false, updatedAt: FieldValue.serverTimestamp() }, { merge: true });
  console.log(`Hid the CIT-U demo café (${ID}).`);
  process.exit(0);
}

// A quest anyone can finish in a classroom: no time rule, just a photo.
const QUEST = "ss01";
const quest = await db.collection("quests").doc(QUEST).get();
if (!quest.exists || quest.get("isActive") !== true) throw new Error(`Quest ${QUEST} isn't active. Run the seed script first.`);

const existing = await ref.get();
const name = "KapeQuest Demo Café (Sample)";
await ref.set({
  name,
  nameLower: name.toLowerCase(),
  description: "Not a real café. A sample stop on the CIT-U campus for presenting KapeQuest's check-in and quests.",
  address: "CIT-U campus, N. Bacalso Avenue, Cebu City (demo only)",
  geo: new GeoPoint(lat, lng),
  geohash: encodeGeohash(lat, lng, 9),
  amenities: ["wifi", "outlets", "quiet"],
  is24h: true,
  hours: {},
  verified: false,
  isActive: true,
  // The largest radius the app allows, since indoor GPS drifts.
  checkInRadiusM: 100,
  isSample: true,
  source: "demo",
  activeQuestId: QUEST,
  activeQuestWeek: weekId(new Date()),
  updatedAt: FieldValue.serverTimestamp(),
  ...(existing.exists ? {} : { photos: [], questHistory: [QUEST], rating: null, createdAt: FieldValue.serverTimestamp() }),
}, { merge: true });

console.log(`${existing.exists ? "Updated" : "Added"} "${name}" at ${lat},${lng} (check-in within 100 m).`);
console.log(`Quest: ${quest.get("title")}`);
