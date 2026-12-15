#!/usr/bin/env node
// Six demo explorers for the local emulators, so the leaderboard, voting, stamps
// and reviews have content in a demo. Emulators only.
//
//   node scripts/demo-accounts.mjs --emulator            add (or refresh) the demo accounts
//   node scripts/demo-accounts.mjs --emulator --remove   delete them and take back their votes
//
// Everything goes through the real Cloud Functions (check-in at the café's
// own coordinates, submitReview, castBallot), so XP, stamps, ratings and the
// weekly leaderboard add up exactly as for real users. Each account is
// flagged users/{uid}.isDemo = true. All demo accounts share one password,
// DEMO_PASSWORD below, so you can sign in as any of them.
//
// The cafés come from the OpenStreetMap import (scripts/osm-cafes.mjs). Demo
// reviews are short and generic on purpose: they are sample data about real
// businesses, so they make no specific claims.
//
// Some explorers also complete the café's weekly quest with a photo from
// data/demo-photos (CC0 drink photos from Wikimedia Commons, see CREDITS.md),
// through startQuest and submitQuest, and make it public. These are generic
// "what I ordered" shots, not pictures of the cafés. To give each photo a
// quest it fits, the script sets those cafés' activeQuestId; the Monday
// rotation picks new quests as usual.
//
// So the app has a Café of the Week to show, the script also adds demo
// ballots for last week (lastWeek below) and closes and announces that week
// with the real closeWeek and announceWeek. It never replaces a real result:
// if last week already has one, this step is skipped. Results it adds are
// flagged isDemo and removed with --remove.
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";

const require = createRequire(import.meta.url);
const args = new Set(process.argv.slice(2));
if (!args.has("--emulator")) {
  console.error("Demo accounts are for the local emulators only. Run with --emulator.");
  process.exit(1);
}

const projectId = JSON.parse(readFileSync(new URL("../../.firebaserc", import.meta.url))).projects.default;
const REGION = "asia-southeast1";
const AUTH = "http://127.0.0.1:9099";
const FUNCTIONS = `http://127.0.0.1:5001/${projectId}/${REGION}`;
process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= "127.0.0.1:9099";
process.env.FIREBASE_STORAGE_EMULATOR_HOST ??= "127.0.0.1:9199";

export const DEMO_PASSWORD = "KapeDemo2026";

/** Cebu cafés with opening hours, from functions/data/cebu-cafes-osm.csv. */
const CAFES = [
  "osm-w1237156737", // Brew101 Cafe + Bar
  "osm-n13362921046", // Coffee First
  "osm-n13461671201", // Dragonfly Cafe
  "osm-n5308311523", // Kapel
  "osm-n12012843485", // Myths Coffee
  "osm-n12546126936", // Quarter Café
  "osm-w677254042", // Taas Cafe
  "osm-n11901491384", // Doppio Coffee
  "osm-w921947959", // Psalms Coffee & Pastries Cebu
  "osm-n12543760118", // Lorenzo's Cafe
];

/** Generic, friendly review texts (no claims about a specific café). */
const TEXTS = {
  5: ["Loved it here. Will be back!", "Cozy spot, perfect for studying.", "Great coffee and a relaxing vibe.", ""],
  4: ["Nice place to hang out with friends.", "Good drinks, comfy seats.", "Chill atmosphere, would visit again.", ""],
  3: ["Decent stop for a quick coffee.", "Okay overall. Gets busy at times.", ""],
};

/** visits: indexes into CAFES with the stars this explorer gives. */
const PEOPLE = [
  { name: "Bloom", email: "bloom.demo@example.com", visits: [[0, 5], [3, 5], [4, 4], [6, 4], [8, 5]] },
  { name: "Stella", email: "stella.demo@example.com", visits: [[0, 4], [1, 5], [2, 4], [5, 3]] },
  { name: "Flora", email: "flora.demo@example.com", visits: [[3, 5], [4, 5], [7, 4], [9, 4], [2, 3], [0, 5]] },
  { name: "Musa", email: "musa.demo@example.com", visits: [[1, 4], [5, 4], [6, 5]] },
  { name: "Tecna", email: "tecna.demo@example.com", visits: [[0, 5], [8, 4], [9, 5], [3, 4]] },
  { name: "Aisha", email: "aisha.demo@example.com", visits: [[3, 4], [6, 4], [0, 4], [1, 3], [8, 5], [7, 5]] },
];

/**
 * Quest photos: [explorer, café index, file in data/demo-photos]. Each
 * explorer checked in at that café above. QUEST_FOR sets a quest the photo fits.
 */
const PHOTOS = [
  ["Bloom", 0, "hot-cappuccino.jpg"],
  ["Stella", 0, "hot-latte-cafe-cup.jpg"],
  ["Musa", 1, "yellow-cup-latte.jpg"],
  ["Stella", 2, "iced-latte.jpg"],
  ["Flora", 3, "latte-art-tulip.jpg"],
  ["Bloom", 4, "latte-dark-cup.jpg"],
  ["Musa", 5, "latte-top-down.jpg"],
  ["Aisha", 6, "red-cup-mocha.jpg"],
  ["Flora", 7, "latte-art-glass.jpg"],
  ["Tecna", 8, "matcha-latte.jpg"],
  ["Tecna", 9, "iced-coffee-cream.jpg"],
];
const QUEST_FOR = {
  0: "df04", // Order something hot
  1: "pc06", // Find something yellow
  2: "df03", // Order something iced
  3: "df10", // Capture latte art
  4: "df01", // Order the café's best-seller
  5: "pc05", // Top-down shot of your drink
  6: "pc02", // Something red with your cup
  7: "df10", // Capture latte art
  8: "df05", // Try a non-coffee drink
  9: "df02", // A drink you have never ordered before
};

/** Last week's demo ballots: indexes into CAFES, favourite first. */
const LAST_WEEK = {
  Bloom: [3, 8, 4],
  Stella: [1, 2, 0],
  Flora: [3, 7, 9],
  Musa: [6, 1, 5],
  Tecna: [9, 3, 8],
  Aisha: [8, 3, 7],
};

const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getStorage } = require("firebase-admin/storage");
initializeApp({ projectId, storageBucket: `${projectId}.firebasestorage.app` });
const db = getFirestore();
const bucket = getStorage().bucket();

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const owner = { Authorization: "Bearer owner", "Content-Type": "application/json" };

async function authPost(path, body, headers = { "Content-Type": "application/json" }) {
  const res = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/${path}`, { method: "POST", headers, body: JSON.stringify(body) });
  return res.json();
}

async function signIn(email) {
  const r = await authPost("accounts:signInWithPassword?key=fake", { email, password: DEMO_PASSWORD, returnSecureToken: true });
  if (r.error) throw new Error(`Sign-in failed for ${email}: ${r.error.message}`);
  return { uid: r.localId, token: r.idToken };
}

/** Creates the account if needed, verifies its email, and signs in. */
async function account(person) {
  const created = await authPost("accounts:signUp?key=fake", { email: person.email, password: DEMO_PASSWORD, displayName: person.name });
  if (created.error && created.error.message !== "EMAIL_EXISTS") throw new Error(`${person.email}: ${created.error.message}`);
  const { uid } = await signIn(person.email);
  await authPost(`projects/${projectId}/accounts:update`, { localId: uid, emailVerified: true, displayName: person.name }, owner);
  return signIn(person.email); // fresh token that carries email_verified
}

async function call(user, name, data) {
  const res = await fetch(`${FUNCTIONS}/${name}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${user.token}` },
    body: JSON.stringify({ data }),
  });
  const body = await res.json();
  if (body.error) {
    const err = new Error(body.error.message);
    err.status = body.error.status;
    throw err;
  }
  return body.result;
}

async function waitForProfile(uid) {
  for (let i = 0; i < 30; i++) {
    if ((await db.doc(`users/${uid}`).get()).exists) return;
    await sleep(500);
  }
  throw new Error(`Profile for ${uid} was not created. Are the Functions emulators running?`);
}

/** Completes the café's quest with a demo photo and makes the photo public. */
async function questPhoto(user, cafeId, g, file) {
  let session;
  try {
    session = await call(user, "startQuest", { cafeId });
  } catch (e) {
    if (e.status === "ALREADY_EXISTS") return false; // done this week already
    throw e;
  }
  const photoId = "demo-" + createHash("sha1").update(`${user.uid}/${cafeId}/${session.questId}/${file}`).digest("hex").slice(0, 20);
  const bytes = readFileSync(new URL(`../data/demo-photos/${file}`, import.meta.url));
  await bucket.file(`quest_photos/${user.uid}/${photoId}.jpg`).save(bytes, {
    contentType: "image/jpeg",
    metadata: { metadata: { source: "in_app_camera" } },
  });
  await call(user, "submitQuest", { submissionId: session.submissionId, photoId, lat: g.latitude, lng: g.longitude, accuracy: 8, isMocked: false });
  await call(user, "setPhotoVisibility", { photoId, visibility: "public" });
  return true;
}

/**
 * Fills last week's leaderboard with the demo ballots, then closes and
 * announces it with the Cloud Functions' own code (built into lib/).
 */
async function lastWeekWinner(name, photo) {
  const { ballotDelta } = require("../lib/shared/scoring.js");
  const { previousWeekId } = require("../lib/shared/time.js");
  const { closeWeek, announceWeek } = require("../lib/votes.js");
  const week = previousWeekId(new Date());
  if ((await db.doc(`weeklyResults/${week}`).get()).exists) {
    console.log(`${week} already has a Café of the Week, so no demo result was added.`);
    return;
  }
  const board = db.doc(`leaderboard/${week}`);
  const totals = new Map();
  for (const ranks of Object.values(LAST_WEEK)) {
    for (const [cafeId, d] of ballotDelta(null, ranks.map((i) => CAFES[i]))) {
      const t = totals.get(cafeId) ?? { points: 0, voters: 0 };
      totals.set(cafeId, { points: t.points + d.points, voters: t.voters + d.voters });
    }
  }
  const batch = db.batch();
  for (const [cafeId, t] of totals) {
    batch.set(board.collection("cafes").doc(cafeId), {
      cafeId, points: t.points, voterCount: t.voters, cafeName: name.get(cafeId), cafePhoto: photo.get(cafeId),
      updatedAt: FieldValue.serverTimestamp(),
    });
  }
  batch.set(board, { weekId: week, status: "open", ballotCount: Object.keys(LAST_WEEK).length, isDemo: true });
  await batch.commit();
  await closeWeek(week);
  const result = await announceWeek(week);
  await db.doc(`weeklyResults/${week}`).update({ isDemo: true });
  console.log(`Café of the Week for ${week}: ${result.winnerName} (${result.winnerPoints} points from ${result.winnerVoters} explorers).`);
}

async function add() {
  const cafeDocs = await db.getAll(...CAFES.map((id) => db.doc(`cafes/${id}`)));
  const missing = cafeDocs.filter((d) => !d.exists || d.get("isActive") !== true || !d.get("geo")).map((d) => d.id);
  if (missing.length) {
    console.error(`These cafés are missing or inactive: ${missing.join(", ")}.`);
    console.error("Import the OpenStreetMap cafés first: npm run osm-cafes -- import --emulator");
    process.exit(1);
  }
  const geo = new Map(cafeDocs.map((d) => [d.id, d.get("geo")]));
  const name = new Map(cafeDocs.map((d) => [d.id, d.get("name")]));
  const photo = new Map(cafeDocs.map((d) => [d.id, (d.get("photos") ?? [])[0] ?? null]));
  let pick = 0;
  let votingClosed = false;

  // Give each café with a demo photo a quest that the photo fits.
  await Promise.all(Object.entries(QUEST_FOR).map(([i, questId]) => db.doc(`cafes/${CAFES[i]}`).update({ activeQuestId: questId })));

  for (const person of PEOPLE) {
    const user = await account(person);
    await call(user, "ensureProfile", { displayName: person.name });
    await waitForProfile(user.uid);
    await db.doc(`users/${user.uid}`).set({ isDemo: true }, { merge: true });

    for (const [i, stars] of person.visits) {
      const cafeId = CAFES[i];
      const g = geo.get(cafeId);
      try {
        await call(user, "checkIn", { cafeId, lat: g.latitude, lng: g.longitude, accuracy: 8, isMocked: false });
      } catch (e) {
        if (e.status !== "ALREADY_EXISTS") throw e; // checked in earlier today: fine
      }
      const texts = TEXTS[stars];
      await call(user, "submitReview", { cafeId, rating: stars, text: texts[pick++ % texts.length] });
    }

    let photos = 0;
    for (const [who, i, file] of PHOTOS) {
      if (who === person.name && (await questPhoto(user, CAFES[i], geo.get(CAFES[i]), file))) photos++;
    }

    // Ballot: up to three visited cafés, the explorer's favourites first.
    const ranked = [...person.visits].sort((a, b) => b[1] - a[1]).slice(0, 3).map(([i]) => CAFES[i]);
    if (!votingClosed) {
      try {
        await call(user, "castBallot", { rankings: ranked });
      } catch (e) {
        if (e.status !== "FAILED_PRECONDITION") throw e;
        votingClosed = true;
        console.log("Voting is closed right now (Sunday 23:59 to Monday), so no demo ballots were cast.");
      }
    }
    console.log(`✓ ${person.name}: ${person.visits.length} check-ins and reviews${photos ? `, ${photos} quest photo${photos > 1 ? "s" : ""}` : ""}${votingClosed ? "" : `, ballot ${ranked.map((id) => name.get(id)).join(" > ")}`}`);
  }
  await lastWeekWinner(name, photo);
  console.log(`\n${PEOPLE.length} demo explorers ready. Sign in as any of them with password ${DEMO_PASSWORD}.`);
}

async function remove() {
  const { ballotDelta } = require("../lib/shared/scoring.js");
  // Demo Café of the Week results, and the leaderboards they were ranked from.
  const results = await db.collection("weeklyResults").where("isDemo", "==", true).get();
  for (const r of results.docs) {
    await db.recursiveDelete(db.doc(`leaderboard/${r.id}`));
    await r.ref.delete();
    console.log(`✓ removed the demo Café of the Week for ${r.id}`);
  }

  const demo = await db.collection("users").where("isDemo", "==", true).get();
  if (demo.empty) return console.log("No demo accounts to remove.");

  for (const u of demo.docs) {
    // Take their votes back out of the weekly totals (deleteAccount would
    // keep them anonymously, which is right for real users but not for demos).
    const ballots = await db.collection("ballots").where("uid", "==", u.id).get();
    for (const b of ballots.docs) {
      const week = b.get("weekId");
      const board = db.doc(`leaderboard/${week}`);
      await db.runTransaction(async (tx) => {
        const delta = ballotDelta(b.get("rankings") ?? [], []);
        for (const [cafeId, d] of delta) {
          tx.set(board.collection("cafes").doc(cafeId), { points: FieldValue.increment(d.points), voterCount: FieldValue.increment(d.voters) }, { merge: true });
        }
        tx.set(board, { ballotCount: FieldValue.increment(-1) }, { merge: true });
        tx.delete(b.ref);
      });
      const rows = await board.collection("cafes").where("voterCount", "<=", 0).get();
      await Promise.all(rows.docs.map((r) => r.ref.delete()));
    }
    // Everything else (stamps, check-ins, reviews and ratings, quest photos, inbox, Auth)
    // goes the same way as a real account deletion.
    const email = u.get("email");
    try {
      await call(await signIn(email), "deleteAccount", {});
    } catch (e) {
      console.warn(`Couldn't delete ${email} through deleteAccount (${e.message}); removing the profile only.`);
      await db.recursiveDelete(u.ref);
    }
    console.log(`✓ removed ${u.get("displayName")} (${email})`);
  }
}

try {
  await (args.has("--remove") ? remove() : add());
} catch (e) {
  if (String(e.message).includes("fetch failed")) {
    console.error("Couldn't reach the emulators. Start them first (docs/SETUP.md, section 3).");
  } else {
    console.error(e.message);
  }
  process.exit(1);
}
