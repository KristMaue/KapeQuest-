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
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";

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

const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
initializeApp({ projectId });
const db = getFirestore();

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
  let pick = 0;
  let votingClosed = false;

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
    console.log(`✓ ${person.name}: ${person.visits.length} check-ins and reviews${votingClosed ? "" : `, ballot ${ranked.map((id) => name.get(id)).join(" > ")}`}`);
  }
  console.log(`\n${PEOPLE.length} demo explorers ready. Sign in as any of them with password ${DEMO_PASSWORD}.`);
}

async function remove() {
  const { ballotDelta } = require("../lib/shared/scoring.js");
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
    // Everything else (stamps, check-ins, reviews and ratings, inbox, Auth)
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
