#!/usr/bin/env node
// Real Metro Cebu cafés from OpenStreetMap, in two steps:
//
//   1. Fetch: downloads every named amenity=cafe in Metro Cebu (Cebu City,
//      Mandaue, Lapu-Lapu, Talisay) and writes data/cebu-cafes-osm.csv in the
//      admin import format. Review or edit that file before importing.
//        npm --prefix functions run build
//        node functions/scripts/osm-cafes.mjs fetch
//
//   2. Import into the emulators (Firestore on 127.0.0.1:8080):
//        node functions/scripts/osm-cafes.mjs import --emulator [--hide-samples]
//      --hide-samples sets isActive: false on the fictional seed cafés so only
//      real ones show. Run it again without the flag and edit them in the admin
//      screen to bring them back.
//
//      On a real project, use the admin screen's CSV import with the same file.
//
//   3. Extra cafés that aren't on OpenStreetMap (data/cebu-cafes-extra.csv,
//      same format, see data/README.md). Imports only that file:
//        node functions/scripts/osm-cafes.mjs import --emulator --extra
//
//   4. Opening hours from café listings (data/cebu-cafes-hours.csv). Fills
//      only cafés that have no hours yet; hours already set are kept:
//        node functions/scripts/osm-cafes.mjs hours --emulator
//      The import step also uses this file for rows with no OSM hours.
//
// Data © OpenStreetMap contributors, available under the Open Database License
// (https://www.openstreetmap.org/copyright). Keep that credit wherever the
// data is shown.

import { createRequire } from "node:module";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath, pathToFileURL } from "node:url";

const require = createRequire(import.meta.url);
const { parseCsv, parseHours, toCsv } = require("../lib/shared/csv.js");

const csvPath = fileURLToPath(new URL("../data/cebu-cafes-osm.csv", import.meta.url));
const extraCsvPath = fileURLToPath(new URL("../data/cebu-cafes-extra.csv", import.meta.url));
const hoursCsvPath = fileURLToPath(new URL("../data/cebu-cafes-hours.csv", import.meta.url));

// Listing hours by café id: { is24h, hours }.
function readListingHours() {
  const [header, ...rows] = parseCsv(readFileSync(hoursCsvPath, "utf8"));
  const col = Object.fromEntries(header.map((h, i) => [h.trim(), i]));
  return new Map(rows.map((r) => [
    r[col.id].trim(),
    { is24h: r[col.is24h].trim() === "true", hours: parseHours(r[col.hours].trim()) ?? {} },
  ]));
}
const HEADER = [
  "id", "name", "description", "address", "lat", "lng", "amenities", "is24h", "hours",
  "verified", "isActive", "checkInRadiusM", "photoUrl",
];

// Metro Cebu: south, west, north, east.
const BBOX = "10.22,123.83,10.42,124.05";
const OVERPASS = [
  "https://overpass-api.de/api/interpreter",
  "https://overpass.private.coffee/api/interpreter",
  "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
];

// Each café is followed by the barangay (admin_level 10) and city (6) it lies in.
const QUERY = `[out:json][timeout:180];
nwr["amenity"="cafe"]["name"](${BBOX})->.c;
foreach.c->.e(
  .e out center tags;
  (node.e; node(w.e);)->.pts;
  .pts is_in->.a;
  area.a[boundary=administrative][admin_level~"^(6|10)$"];
  out tags;
);`;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function overpass(query) {
  for (let attempt = 1; attempt <= 8; attempt++) {
    for (const url of OVERPASS) {
      try {
        const res = await fetch(url, {
          method: "POST",
          headers: { "Content-Type": "application/x-www-form-urlencoded", "User-Agent": "kapequest-osm-import/1.0" },
          body: new URLSearchParams({ data: query }),
          signal: AbortSignal.timeout(240_000),
        });
        const text = await res.text();
        if (res.ok && text.trimStart().startsWith("{")) return JSON.parse(text);
        console.log(`  ${new URL(url).host}: ${res.status} ${text.split("\n").find((l) => l.trim() && !l.startsWith("<")) ?? ""}`.slice(0, 120));
      } catch (e) {
        console.log(`  ${new URL(url).host}: ${e.message}`);
      }
    }
    const wait = Math.min(60, 10 * attempt);
    console.log(`Overpass servers busy, trying again in ${wait}s (attempt ${attempt}/8)…`);
    await sleep(wait * 1000);
  }
  throw new Error("Couldn't reach any Overpass server. Try again later.");
}

// ------------------------------------------------------ opening_hours

const OSM_DAYS = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"];
const DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"];

function dayList(spec) {
  const out = new Set();
  for (const part of spec.split(",")) {
    const m = /^(Mo|Tu|We|Th|Fr|Sa|Su)(?:-(Mo|Tu|We|Th|Fr|Sa|Su))?$/.exec(part.trim());
    if (!m) return null;
    const a = OSM_DAYS.indexOf(m[1]);
    const b = m[2] ? OSM_DAYS.indexOf(m[2]) : a;
    for (let i = a; ; i = (i + 1) % 7) { out.add(i); if (i === b) break; } // Sa-Mo wraps
  }
  return [...out];
}

function time(t) {
  const m = /^(\d{1,2}):(\d{2})$/.exec(t);
  if (!m) return null;
  let h = Number(m[1]);
  const min = Number(m[2]);
  if (min > 59 || h > 48) return null;
  if (h > 24 || (h === 24 && min > 0)) h -= 24; // 26:00 -> 02:00 the next day
  return `${String(h).padStart(2, "0")}:${m[2]}`;
}

/**
 * Converts the common OSM opening_hours forms ("Mo-Fr 07:00-22:00; Su off",
 * "24/7", "10:00-21:00") to the import format. Returns null when the value
 * uses rules this can't express, so the café shows no hours rather than wrong ones.
 */
export function convertHours(oh) {
  const text = (oh ?? "").trim();
  if (!text) return { is24h: false, hours: "" };
  if (/^24\/7$/.test(text)) return { is24h: true, hours: "" };
  const days = new Map();
  for (const rule of text.split(";").map((r) => r.trim()).filter(Boolean)) {
    if (/\b(PH|SH)\b/.test(rule)) continue; // holiday rules
    const m = /^(?:([A-Za-z,\- ]+?)\s+)?(off|closed|[\d:,\- ]+)$/.exec(rule);
    if (!m) return null;
    const ds = m[1] ? dayList(m[1].replace(/\s+/g, "")) : [0, 1, 2, 3, 4, 5, 6];
    if (!ds) return null;
    if (/^(off|closed)$/.test(m[2])) { ds.forEach((d) => days.delete(d)); continue; }
    const ranges = m[2].replace(/\s+/g, "").split(",").map((r) => r.split("-"));
    if (ranges.some((r) => r.length !== 2)) return null;
    const open = time(ranges[0][0]);
    const close = time(ranges[ranges.length - 1][1]);
    if (!open || !close) return null;
    ds.forEach((d) => days.set(d, { open, close }));
  }
  if (days.size === 7 && [...days.values()].every((h) => h.open === "00:00" && h.close === "24:00")) {
    return { is24h: true, hours: "" };
  }
  const hours = [...days.keys()].sort().map((d) => `${DAYS[d]}=${days.get(d).open}-${days.get(d).close}`).join(";");
  return parseHours(hours) ? { is24h: false, hours } : null;
}

// ------------------------------------------------------------- fetch

/** One spelling per city: "Cebu" and "City of Talisay" become "Cebu City" and "Talisay". */
function cityName(name) {
  const n = (name ?? "").trim();
  const key = n.toLowerCase().replace(/^city of /, "").replace(/ city$/, "");
  return { cebu: "Cebu City", mandaue: "Mandaue", "lapu-lapu": "Lapu-Lapu", talisay: "Talisay" }[key] ?? n;
}

function address(tags, areas) {
  if (tags["addr:full"]) return tags["addr:full"];
  const street = [tags["addr:housenumber"], tags["addr:street"]].filter(Boolean).join(" ");
  const barangay = tags["addr:suburb"] || tags["addr:quarter"] || tags["addr:neighbourhood"] || areas["10"];
  const city = cityName(tags["addr:city"] || areas["6"]);
  const parts = [];
  for (const p of [tags["addr:place"], street, barangay, city]) {
    const v = (p ?? "").trim();
    if (v && !parts.some((x) => x.toLowerCase() === v.toLowerCase())) parts.push(v);
  }
  return parts.join(", ") || "Metro Cebu";
}

const hasWifi = (tags) => /^(wlan|yes|wifi|wired)/i.test(tags.internet_access ?? "") && tags["internet_access:fee"] !== "yes";

async function fetchCafes() {
  console.log("Downloading Metro Cebu cafés from OpenStreetMap…");
  const { elements } = await overpass(QUERY);
  const cafes = [];
  for (const el of elements) {
    if (el.type === "area") {
      const c = cafes[cafes.length - 1];
      if (c && !c.areas[el.tags.admin_level]) c.areas[el.tags.admin_level] = el.tags.name;
    } else {
      cafes.push({ el, areas: {} });
    }
  }

  let noHours = 0;
  let oddHours = 0;
  const rows = [];
  for (const { el, areas } of cafes) {
    const t = el.tags ?? {};
    if (t.disused || t["disused:amenity"]) continue;
    const lat = el.lat ?? el.center?.lat;
    const lng = el.lon ?? el.center?.lon;
    if (lat == null || lng == null) continue;
    let h = convertHours(t.opening_hours);
    if (!t.opening_hours) noHours++;
    else if (!h) { oddHours++; h = { is24h: false, hours: "" }; }
    rows.push([
      `osm-${el.type[0]}${el.id}`,
      t.name.trim(),
      "",
      address(t, areas),
      lat.toFixed(6),
      lng.toFixed(6),
      hasWifi(t) ? "wifi" : "",
      h.is24h ? "true" : "false",
      h.hours,
      "false",
      "true",
      "50",
      "",
    ]);
  }
  rows.sort((a, b) => a[1].localeCompare(b[1]) || a[0].localeCompare(b[0]));
  mkdirSync(new URL("../data/", import.meta.url), { recursive: true });
  writeFileSync(csvPath, toCsv([HEADER, ...rows]));
  console.log(`Wrote ${rows.length} cafés to ${csvPath}`);
  console.log(`  ${rows.length - noHours - oddHours} with opening hours, ${noHours} without, ${oddHours} with hours too complex to convert (left blank).`);
}

// ------------------------------------------------------------ import

async function importCafes(args) {
  if (!args.has("--emulator")) {
    console.error("Only --emulator is supported here. For a real project, use the admin screen's CSV import.");
    process.exit(1);
  }
  process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
  const projectId = JSON.parse(readFileSync(new URL("../../.firebaserc", import.meta.url))).projects.default;
  const { initializeApp } = require("firebase-admin/app");
  const { getFirestore, GeoPoint, FieldValue } = require("firebase-admin/firestore");
  const { encodeGeohash } = require("../lib/shared/geo.js");
  const { weekId } = require("../lib/shared/time.js");
  initializeApp({ projectId });
  const db = getFirestore();

  const extra = args.has("--extra");
  const [header, ...rows] = parseCsv(readFileSync(extra ? extraCsvPath : csvPath, "utf8"));
  const col = Object.fromEntries(header.map((h, i) => [h.trim(), i]));
  const get = (r, k) => (r[col[k]] ?? "").trim();

  const pool = (await db.collection("quests").where("isActive", "==", true).where("type", "==", "single").get()).docs.map((d) => d.id);
  if (!pool.length) throw new Error("No active quests in the emulator. Run the seed script first.");
  const week = weekId(new Date());

  const existing = new Set((await db.collection("cafes").select().get()).docs.map((d) => d.id));
  const listing = readListingHours();
  const writer = db.bulkWriter();
  let added = 0;
  rows.forEach((r, i) => {
    const id = get(r, "id");
    const name = get(r, "name");
    const lat = Number(get(r, "lat"));
    const lng = Number(get(r, "lng"));
    const data = {
      name,
      nameLower: name.toLowerCase(),
      description: get(r, "description"),
      address: get(r, "address"),
      geo: new GeoPoint(lat, lng),
      geohash: encodeGeohash(lat, lng, 9),
      amenities: get(r, "amenities").split(/[;|]/).map((a) => a.trim()).filter(Boolean),
      is24h: get(r, "is24h") === "true",
      hours: parseHours(get(r, "hours")) ?? {},
      verified: get(r, "verified") === "true",
      isActive: get(r, "isActive") !== "false",
      checkInRadiusM: Number(get(r, "checkInRadiusM")) || 50,
      isSample: false,
      source: extra ? "listing" : "openstreetmap",
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (!data.is24h && !Object.keys(data.hours).length && listing.has(id)) Object.assign(data, listing.get(id));
    if (!existing.has(id)) {
      // New café: give it a quest for this week, as the seed does.
      const quest = pool[(i * 7) % pool.length];
      Object.assign(data, {
        photos: [],
        activeQuestId: quest,
        activeQuestWeek: week,
        questHistory: [quest],
        createdAt: FieldValue.serverTimestamp(),
      });
      added++;
    }
    writer.set(db.collection("cafes").doc(id), data, { merge: true });
  });

  let hidden = 0;
  if (args.has("--hide-samples")) {
    const samples = await db.collection("cafes").where("isSample", "==", true).where("isActive", "==", true).get();
    samples.forEach((d) => writer.update(d.ref, { isActive: false }));
    hidden = samples.size;
  }
  await writer.close();
  console.log(`Imported ${rows.length} ${extra ? "extra" : "OpenStreetMap"} cafés into ${projectId} (${added} new, ${rows.length - added} updated).`);
  if (hidden) console.log(`Hid ${hidden} sample cafés (isActive: false).`);
}

// -------------------------------------------------------------- main

// Fills in listing hours, only for cafés that have none yet.
async function importHours(args) {
  if (!args.has("--emulator")) throw new Error("Pass --emulator. On a real project, add hours in the admin screen.");
  process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
  const projectId = JSON.parse(readFileSync(new URL("../../.firebaserc", import.meta.url))).projects.default;
  const { initializeApp } = require("firebase-admin/app");
  const { getFirestore, FieldValue } = require("firebase-admin/firestore");
  initializeApp({ projectId });
  const db = getFirestore();

  let filled = 0, kept = 0, missing = 0;
  for (const [id, h] of readListingHours()) {
    const snap = await db.collection("cafes").doc(id).get();
    if (!snap.exists) { missing++; continue; }
    const d = snap.data();
    if (d.is24h || Object.keys(d.hours ?? {}).length) { kept++; continue; }
    await snap.ref.update({ ...h, updatedAt: FieldValue.serverTimestamp() });
    filled++;
  }
  console.log(`Filled hours for ${filled} cafés (${kept} already had hours, ${missing} not in ${projectId}).`);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [command, ...rest] = process.argv.slice(2);
  if (command === "fetch") await fetchCafes();
  else if (command === "import") await importCafes(new Set(rest));
  else if (command === "hours") await importHours(new Set(rest));
  else {
    console.error("Usage: osm-cafes.mjs fetch | import --emulator [--hide-samples] [--extra] | hours --emulator");
    process.exit(1);
  }
}
