import { onCall } from "firebase-functions/v2/https";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { FieldValue, GeoPoint, Timestamp } from "firebase-admin/firestore";
import { db, REGION } from "./admin";
import { cafes, enforceAppCheck, fail, requireAdmin } from "./common";
import { rotateAllQuests } from "./quests";
import { announceWeek, closeWeek } from "./votes";
import { encodeGeohash, isValidCoordinate } from "./shared/geo";
import { AMENITIES, formatHours, parseCsv, parseHours, toCsv } from "./shared/csv";
import { previousWeekId, weekId } from "./shared/time";

/** Keeps cafes.geohash in step with cafes.geo, whoever edited the café. */
export const onCafeWrite = onDocumentWritten({ document: "cafes/{cafeId}", region: REGION }, async (event) => {
  const after = event.data?.after;
  if (!after?.exists) return;
  const geo = after.get("geo") as GeoPoint | undefined;
  if (!geo) return;
  const hash = encodeGeohash(geo.latitude, geo.longitude, 9);
  if (after.get("geohash") !== hash) await after.ref.update({ geohash: hash });
});

export const CAFE_CSV_HEADER = [
  "id", "name", "description", "address", "lat", "lng", "amenities", "is24h", "hours",
  "verified", "isActive", "checkInRadiusM", "photoUrl",
];

const truthy = (v: string | undefined) => ["true", "yes", "1", "y"].includes((v ?? "").trim().toLowerCase());

/**
 * Admin CSV import of the curated café list. Rows are validated first; if any
 * row is invalid nothing is written and every problem is reported.
 */
export const importCafes = onCall({ region: REGION, enforceAppCheck, timeoutSeconds: 120 }, async (req) => {
  requireAdmin(req);
  const text = typeof req.data?.csv === "string" ? req.data.csv : "";
  if (!text.trim()) fail("invalid-argument", "The file is empty.");
  if (text.length > 2_000_000) fail("invalid-argument", "The file is too large (2 MB max).");
  const rows = parseCsv(text);
  const header = rows.shift()?.map((h) => h.trim()) ?? [];
  const col = (name: string) => header.indexOf(name);
  for (const required of ["name", "address", "lat", "lng"]) {
    if (col(required) < 0) fail("invalid-argument", `Missing column "${required}". Expected: ${CAFE_CSV_HEADER.join(", ")}`);
  }
  const get = (r: string[], name: string) => (col(name) >= 0 ? (r[col(name)] ?? "").trim() : "");

  const errors: string[] = [];
  const docs: { id: string | null; data: Record<string, unknown> }[] = [];
  rows.forEach((r, i) => {
    const line = i + 2;
    const name = get(r, "name");
    const lat = Number(get(r, "lat"));
    const lng = Number(get(r, "lng"));
    if (!name) errors.push(`Row ${line}: name is required.`);
    if (!isValidCoordinate(lat, lng) || get(r, "lat") === "" || get(r, "lng") === "") errors.push(`Row ${line}: invalid lat/lng.`);
    const amenities = get(r, "amenities").split(/[;|]/).map((a) => a.trim().toLowerCase()).filter(Boolean);
    const unknown = amenities.filter((a) => !(AMENITIES as readonly string[]).includes(a));
    if (unknown.length) errors.push(`Row ${line}: unknown amenities ${unknown.join(", ")} (use ${AMENITIES.join(", ")}).`);
    const hours = parseHours(get(r, "hours"));
    if (hours == null) errors.push(`Row ${line}: hours must look like mon-fri=07:00-22:00;sat=08:00-23:00.`);
    const radiusText = get(r, "checkInRadiusM");
    const radius = radiusText ? Number(radiusText) : 50;
    if (!Number.isInteger(radius) || radius < 50 || radius > 100) errors.push(`Row ${line}: checkInRadiusM must be 50 to 100.`);
    const id = get(r, "id");
    if (id && !/^[A-Za-z0-9_-]{3,60}$/.test(id)) errors.push(`Row ${line}: id may use letters, numbers, - and _ only.`);
    const photo = get(r, "photoUrl");
    docs.push({
      id: id || null,
      data: {
        name,
        description: get(r, "description"),
        address: get(r, "address"),
        geo: isValidCoordinate(lat, lng) ? new GeoPoint(lat, lng) : null,
        geohash: isValidCoordinate(lat, lng) ? encodeGeohash(lat, lng, 9) : null,
        amenities,
        is24h: truthy(get(r, "is24h")),
        hours: hours ?? {},
        verified: truthy(get(r, "verified")),
        isActive: get(r, "isActive") === "" ? true : truthy(get(r, "isActive")),
        checkInRadiusM: radius,
        ...(photo ? { photos: [photo] } : {}),
        isSample: false,
        nameLower: name.toLowerCase(),
        updatedAt: FieldValue.serverTimestamp(),
      },
    });
  });
  if (errors.length) fail("invalid-argument", errors.slice(0, 20).join("\n"));

  const writer = db.bulkWriter();
  for (const d of docs) {
    const ref = d.id ? cafes().doc(d.id) : cafes().doc();
    writer.set(ref, { ...d.data, createdAt: FieldValue.serverTimestamp() }, { merge: true });
  }
  await writer.close();
  return { imported: docs.length };
});

const tsText = (t: unknown) => (t instanceof Timestamp ? t.toDate().toISOString() : "");

/** Admin CSV exports: cafés, weekly voting results, or moderation activity. */
export const exportReport = onCall({ region: REGION, enforceAppCheck, timeoutSeconds: 120 }, async (req) => {
  requireAdmin(req);
  const type = req.data?.type;
  if (type === "cafes") {
    const snap = await cafes().orderBy("name").get();
    const rows: unknown[][] = [[...CAFE_CSV_HEADER, "activeQuestId", "isSample"]];
    for (const d of snap.docs) {
      const c = d.data();
      rows.push([
        d.id, c.name, c.description, c.address, c.geo?.latitude, c.geo?.longitude,
        (c.amenities ?? []).join(";"), c.is24h ? "true" : "false", formatHours(c.hours),
        c.verified ? "true" : "false", c.isActive ? "true" : "false", c.checkInRadiusM ?? 50,
        (c.photos ?? [])[0] ?? "", c.activeQuestId ?? "", c.isSample ? "true" : "false",
      ]);
    }
    return { filename: "kapequest-cafes.csv", csv: toCsv(rows), count: snap.size };
  }
  if (type === "weekly") {
    const snap = await db.collection("weeklyResults").orderBy("weekId", "desc").limit(52).get();
    const rows: unknown[][] = [["weekId", "rank", "cafeId", "cafeName", "points", "voterCount", "announced"]];
    for (const d of snap.docs) {
      for (const r of (d.get("top10") ?? []) as { rank: number; cafeId: string; cafeName: string; points: number; voterCount: number }[]) {
        rows.push([d.id, r.rank, r.cafeId, r.cafeName, r.points, r.voterCount, d.get("announced") ? "yes" : "no"]);
      }
    }
    return { filename: "kapequest-weekly-results.csv", csv: toCsv(rows), count: snap.size };
  }
  if (type === "moderation") {
    const [reports, log] = await Promise.all([
      db.collection("reports").orderBy("createdAt", "desc").limit(1000).get(),
      db.collection("moderationLog").orderBy("createdAt", "desc").limit(1000).get(),
    ]);
    // Photo and review entries share the file; "item" says which one.
    const item = (d: FirebaseFirestore.QueryDocumentSnapshot) => (d.get("reviewId") ? "review" : "photo");
    const itemId = (d: FirebaseFirestore.QueryDocumentSnapshot) => d.get("reviewId") ?? d.get("photoId");
    const rows: unknown[][] = [["kind", "item", "itemId", "cafeId", "reasonOrAction", "createdAt"]];
    reports.docs.forEach((d) => rows.push(["report", item(d), itemId(d), d.get("cafeId"), d.get("reason"), tsText(d.get("createdAt"))]));
    log.docs.forEach((d) => rows.push(["moderation", item(d), itemId(d), "", d.get("action"), tsText(d.get("createdAt"))]));
    return { filename: "kapequest-moderation.csv", csv: toCsv(rows), count: rows.length - 1 };
  }
  if (type === "summary") {
    const week = weekId(new Date());
    const count = async (q: FirebaseFirestore.Query) => (await q.count().get()).data().count;
    const rows = [
      ["metric", "value"],
      ["generatedAt", new Date().toISOString()],
      ["currentWeek", week],
      ["users", await count(db.collection("users"))],
      ["activeCafes", await count(cafes().where("isActive", "==", true))],
      ["verifiedCafes", await count(cafes().where("verified", "==", true))],
      ["checkinsThisWeek", await count(db.collection("checkins").where("weekId", "==", week))],
      ["questsCompletedThisWeek", await count(db.collection("submissions").where("weekId", "==", week).where("status", "==", "accepted"))],
      ["ballotsThisWeek", await count(db.collection("ballots").where("weekId", "==", week))],
      ["photosAwaitingReview", await count(db.collection("photos").where("needsReview", "==", true))],
    ];
    return { filename: `kapequest-summary-${week}.csv`, csv: toCsv(rows), count: rows.length - 1 };
  }
  fail("invalid-argument", "Unknown report type.");
});

/**
 * Runs a scheduled job on demand. Scheduled functions don't fire in the
 * emulator, and an admin may need to re-run a missed job.
 */
export const adminRunJob = onCall({ region: REGION, enforceAppCheck, timeoutSeconds: 300 }, async (req) => {
  requireAdmin(req);
  const job = req.data?.job;
  const now = new Date();
  switch (job) {
    case "rotateQuests":
      return { message: `Assigned quests to ${await rotateAllQuests(now)} cafés.` };
    case "closeWeek": {
      const r = await closeWeek(weekId(now));
      return { message: `Closed ${weekId(now)}: ${r.count} cafés ranked.` };
    }
    case "announcePrevious": {
      const prev = previousWeekId(now);
      const exists = await db.collection("weeklyResults").doc(prev).get();
      if (!exists.exists) await closeWeek(prev);
      const r = await announceWeek(prev);
      return { message: r?.winnerName ? `Announced ${prev}: ${r.winnerName}.` : `No votes in ${prev}.` };
    }
    default:
      fail("invalid-argument", "Unknown job.");
  }
});
