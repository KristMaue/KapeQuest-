import { onCall } from "firebase-functions/v2/https";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { AggregateField, FieldValue } from "firebase-admin/firestore";
import { db, REGION } from "./admin";
import { cafes, enforceAppCheck, fail, requireAdmin, requireUser, str, users } from "./common";
import { notifyAdmins } from "./notify";

/** Longest review text, in characters. */
export const REVIEW_MAX_CHARS = 500;
/** Reviews are hidden for admin review after this many reports. */
export const REVIEW_AUTO_HIDE_REPORTS = 3;

const reviews = () => db.collection("reviews");

/** One review per user per café. */
export const reviewDocId = (cafeId: string, uid: string) => `${cafeId}_${uid}`;

/** A whole number of stars from 1 to 5. */
export function parseRating(v: unknown): number {
  if (typeof v !== "number" || !Number.isInteger(v) || v < 1 || v > 5) fail("invalid-argument", "Choose 1 to 5 stars.");
  return v;
}

/** Optional review text: trimmed, at most REVIEW_MAX_CHARS. */
export function parseReviewText(v: unknown): string {
  if (v == null) return "";
  if (typeof v !== "string") fail("invalid-argument", "Invalid review text.");
  const text = v.trim();
  if (text.length > REVIEW_MAX_CHARS) fail("invalid-argument", `Keep your review under ${REVIEW_MAX_CHARS} characters.`);
  return text;
}

/**
 * Sets cafes.rating to { avg, count } over the café's visible reviews, or
 * null when it has none. Hidden reviews don't count.
 *
 * Several reviews can land at once, each starting its own run. The café is
 * read first and the reviews counted inside one transaction, so runs on the
 * same café take turns and the last to commit has seen every review; an
 * older, slower run can't overwrite a newer total.
 */
export async function refreshCafeRating(cafeId: string) {
  const ref = cafes().doc(cafeId);
  const visible = reviews().where("cafeId", "==", cafeId).where("hidden", "==", false);
  await db.runTransaction(async (tx) => {
    const cafe = await tx.get(ref);
    if (!cafe.exists) return;
    const agg = await tx.get(visible.aggregate({ count: AggregateField.count(), avg: AggregateField.average("rating") }));
    const count = agg.data().count;
    const avg = agg.data().avg ?? 0;
    const rating = count > 0 ? { avg: Math.round(avg * 100) / 100, count } : null;
    const current = cafe.get("rating") as { avg?: number; count?: number } | null | undefined;
    if ((current?.avg ?? null) === (rating?.avg ?? null) && (current?.count ?? 0) === (rating?.count ?? 0)) return;
    tx.update(ref, { rating });
  });
}

/** Keeps each café's rating summary in step with its reviews. */
export const onReviewWrite = onDocumentWritten({ document: "reviews/{reviewId}", region: REGION }, async (event) => {
  const before = event.data?.before;
  const after = event.data?.after;
  const counted = (d: typeof before) => (d?.exists ? `${d.get("cafeId")}|${d.get("rating")}|${d.get("hidden")}` : "");
  // Reports and text edits don't change the rating.
  if (counted(before) === counted(after)) return;
  const ids = new Set([before?.get("cafeId"), after?.get("cafeId")].filter((id): id is string => typeof id === "string" && !!id));
  for (const id of ids) await refreshCafeRating(id);
});

/**
 * Creates or updates the caller's review of a café. Only explorers who have
 * checked in there (they hold its stamp) may review it.
 */
export const submitReview = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireUser(req);
  const cafeId = str(req.data?.cafeId, "café");
  const rating = parseRating(req.data?.rating);
  const text = parseReviewText(req.data?.text);

  const [cafe, stamp, user] = await Promise.all([
    cafes().doc(cafeId).get(),
    users().doc(uid).collection("stamps").doc(cafeId).get(),
    users().doc(uid).get(),
  ]);
  if (!cafe.exists || cafe.get("isActive") === false) fail("not-found", "This café isn't available.");
  if (!stamp.exists) fail("failed-precondition", "Check in at this café first, then you can review it.");

  const ref = reviews().doc(reviewDocId(cafeId, uid));
  const author = {
    authorName: (user.get("displayName") as string | undefined) ?? "Explorer",
    authorAvatarUrl: (user.get("avatarUrl") as string | null | undefined) ?? null,
  };
  const created = await db.runTransaction(async (tx) => {
    const existing = await tx.get(ref);
    if (existing.exists) {
      // Hidden reviews stay hidden after an edit until an admin restores them.
      tx.update(ref, { ...author, rating, text, edited: true, updatedAt: FieldValue.serverTimestamp() });
      return false;
    }
    tx.create(ref, {
      cafeId,
      cafeName: (cafe.get("name") as string | undefined) ?? "",
      uid,
      ...author,
      rating,
      text,
      hidden: false,
      needsReview: false,
      reportCount: 0,
      edited: false,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    return true;
  });
  return { ok: true, created, reviewId: ref.id };
});

/** The author or an admin deletes a review, with its reports. */
export const deleteReview = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid, admin } = requireUser(req, { verified: false });
  const reviewId = str(req.data?.reviewId, "review");
  const ref = reviews().doc(reviewId);
  const snap = await ref.get();
  if (!snap.exists) return { ok: true };
  if (snap.get("uid") !== uid && !admin) fail("permission-denied", "You can only delete your own review.");
  const reports = await db.collection("reports").where("reviewId", "==", reviewId).get();
  const batch = db.batch();
  reports.docs.forEach((d) => batch.delete(d.ref));
  batch.delete(ref);
  await batch.commit();
  return { ok: true };
});

/** One report per user per review; the review is hidden after three. */
export const reportReview = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireUser(req);
  const reviewId = str(req.data?.reviewId, "review");
  const reason = str(req.data?.reason, "reason", 300);
  const reviewRef = reviews().doc(reviewId);
  const reportRef = db.collection("reports").doc(`review_${reviewId}_${uid}`);

  const result = await db.runTransaction(async (tx) => {
    const [review, existing] = await Promise.all([tx.get(reviewRef), tx.get(reportRef)]);
    if (!review.exists) fail("not-found", "This review was already removed.");
    if (review.get("uid") === uid) fail("failed-precondition", "You can't report your own review.");
    if (existing.exists) fail("already-exists", "You already reported this review. Thanks, our team will review it.");
    const count = Number(review.get("reportCount") ?? 0) + 1;
    const hide = count >= REVIEW_AUTO_HIDE_REPORTS && review.get("hidden") !== true;
    tx.create(reportRef, {
      kind: "review",
      reviewId,
      reporterUid: uid,
      reviewOwnerUid: review.get("uid"),
      cafeId: review.get("cafeId"),
      reason,
      createdAt: FieldValue.serverTimestamp(),
    });
    tx.update(reviewRef, {
      reportCount: count,
      needsReview: true,
      ...(hide ? { hidden: true, hiddenReason: "auto", hiddenAt: FieldValue.serverTimestamp() } : {}),
    });
    return { hide, cafeName: review.get("cafeName") as string };
  });

  if (result.hide) {
    await notifyAdmins({
      type: "moderation",
      title: "A review needs review",
      body: `A review of ${result.cafeName} was hidden after ${REVIEW_AUTO_HIDE_REPORTS} reports.`,
      route: "/admin/moderation",
    });
  }
  return { ok: true };
});

/** Admin: hide or restore a review, or dismiss its reports (restore). */
export const moderateReview = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireAdmin(req);
  const reviewId = str(req.data?.reviewId, "review");
  const action = req.data?.action;
  if (action !== "hide" && action !== "restore") fail("invalid-argument", "Unknown action.");
  const ref = reviews().doc(reviewId);
  const snap = await ref.get();
  if (!snap.exists) fail("not-found", "Review not found.");
  await ref.update({
    hidden: action === "hide",
    hiddenReason: action === "hide" ? "admin" : null,
    needsReview: false,
    moderatedBy: uid,
    moderatedAt: FieldValue.serverTimestamp(),
  });
  await db.collection("moderationLog").add({
    reviewId, action, adminUid: uid, reportCount: snap.get("reportCount") ?? 0, createdAt: FieldValue.serverTimestamp(),
  });
  return { ok: true };
});
