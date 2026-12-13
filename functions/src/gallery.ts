import { onCall } from "firebase-functions/v2/https";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { FieldValue } from "firebase-admin/firestore";
import { randomUUID } from "node:crypto";
import { db, REGION, storage } from "./admin";
import { cafes, enforceAppCheck, fail, requireAdmin, requireUser, str } from "./common";
import { notifyAdmins } from "./notify";

export const AUTO_HIDE_REPORTS = 3;

/**
 * Sets cafes.communityCover to the café's newest public, visible quest photo
 * (or null). The app shows it when an admin hasn't uploaded a cover. Private,
 * hidden and deleted photos therefore drop out of the cover on their own.
 */
export async function refreshCommunityCover(cafeId: string) {
  const ref = cafes().doc(cafeId);
  const [cafe, latest] = await Promise.all([
    ref.get(),
    db.collection("photos")
      .where("cafeId", "==", cafeId)
      .where("visibility", "==", "public")
      .where("hidden", "==", false)
      .orderBy("createdAt", "desc")
      .limit(1)
      .get(),
  ]);
  if (!cafe.exists) return;
  const top = latest.docs[0];
  const cover = top
    ? { photoId: top.id, storagePath: top.get("storagePath") as string, ownerName: (top.get("ownerName") as string) ?? "" }
    : null;
  const current = cafe.get("communityCover") as { photoId?: string } | null | undefined;
  if ((current?.photoId ?? null) === (cover?.photoId ?? null)) return;
  await ref.update({ communityCover: cover });
}

/** Keeps café community covers in step with quest photos. */
export const onPhotoWrite = onDocumentWritten({ document: "photos/{photoId}", region: REGION }, async (event) => {
  const before = event.data?.before;
  const after = event.data?.after;
  const shown = (d: typeof before) =>
    d?.exists ? `${d.get("visibility")}|${d.get("hidden")}|${d.get("cafeId")}|${d.get("createdAt")?.toMillis?.() ?? ""}` : "";
  // Reports, notes and moderation bookkeeping don't change the cover.
  if (shown(before) === shown(after)) return;
  const ids = new Set([before?.get("cafeId"), after?.get("cafeId")].filter((id): id is string => typeof id === "string" && !!id));
  for (const id of ids) await refreshCommunityCover(id);
});

/**
 * Replaces the file's download token so links handed out while a photo was
 * public stop working once it is private or hidden.
 */
async function revokeDownloadLinks(storagePath: string) {
  const file = storage.bucket().file(storagePath);
  const [exists] = await file.exists();
  if (exists) await file.setMetadata({ metadata: { firebaseStorageDownloadTokens: randomUUID() } });
}

/** SDD setPhotoVisibility (CF): owner only. */
export const setPhotoVisibility = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireUser(req, { verified: false });
  const photoId = str(req.data?.photoId, "photo");
  const visibility = req.data?.visibility;
  if (visibility !== "public" && visibility !== "private") fail("invalid-argument", "Choose Public or Private.");
  const ref = db.collection("photos").doc(photoId);
  const snap = await ref.get();
  if (!snap.exists || snap.get("uid") !== uid) fail("permission-denied", "You can only change your own photos.");
  await ref.update({ visibility, updatedAt: FieldValue.serverTimestamp() });
  if (visibility === "private") await revokeDownloadLinks(snap.get("storagePath"));
  return { ok: true, visibility };
});

/** Owner deletes a quest photo (file and metadata). Stamps and XP stay earned. */
export const deletePhoto = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid, admin } = requireUser(req, { verified: false });
  const photoId = str(req.data?.photoId, "photo");
  const ref = db.collection("photos").doc(photoId);
  const snap = await ref.get();
  if (!snap.exists) return { ok: true };
  if (snap.get("uid") !== uid && !admin) fail("permission-denied", "You can only delete your own photos.");
  await storage.bucket().file(snap.get("storagePath")).delete({ ignoreNotFound: true });
  const reports = await db.collection("reports").where("photoId", "==", photoId).get();
  const batch = db.batch();
  reports.docs.forEach((d) => batch.delete(d.ref));
  batch.delete(ref);
  await batch.commit();
  return { ok: true };
});

/** SDD reportPhoto (CF). One report per user per photo; hidden after three. */
export const reportPhoto = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireUser(req);
  const photoId = str(req.data?.photoId, "photo");
  const reason = str(req.data?.reason, "reason", 300);
  const photoRef = db.collection("photos").doc(photoId);
  const reportRef = db.collection("reports").doc(`${photoId}_${uid}`);

  const result = await db.runTransaction(async (tx) => {
    const [photo, existing] = await Promise.all([tx.get(photoRef), tx.get(reportRef)]);
    if (!photo.exists) fail("not-found", "This photo was already removed.");
    if (photo.get("uid") === uid) fail("failed-precondition", "You can't report your own photo.");
    if (existing.exists) fail("already-exists", "You already reported this photo. Thanks, our team will review it.");
    const count = Number(photo.get("reportCount") ?? 0) + 1;
    const hide = count >= AUTO_HIDE_REPORTS && photo.get("hidden") !== true;
    tx.create(reportRef, {
      photoId,
      reporterUid: uid,
      photoOwnerUid: photo.get("uid"),
      cafeId: photo.get("cafeId"),
      reason,
      createdAt: FieldValue.serverTimestamp(),
    });
    tx.update(photoRef, {
      reportCount: count,
      ...(hide ? { hidden: true, hiddenReason: "auto", hiddenAt: FieldValue.serverTimestamp() } : {}),
      needsReview: true,
    });
    return { hide, storagePath: photo.get("storagePath") as string, cafeName: photo.get("cafeName") as string };
  });

  if (result.hide) {
    await revokeDownloadLinks(result.storagePath);
    await notifyAdmins({
      type: "moderation",
      title: "A photo needs review",
      body: `A quest photo at ${result.cafeName} was hidden after ${AUTO_HIDE_REPORTS} reports.`,
      route: "/admin/moderation",
    });
  }
  return { ok: true };
});

/** Admin: hide or restore a photo, or dismiss its reports. */
export const moderatePhoto = onCall({ region: REGION, enforceAppCheck }, async (req) => {
  const { uid } = requireAdmin(req);
  const photoId = str(req.data?.photoId, "photo");
  const action = req.data?.action;
  if (!["hide", "restore"].includes(action)) fail("invalid-argument", "Unknown action.");
  const ref = db.collection("photos").doc(photoId);
  const snap = await ref.get();
  if (!snap.exists) fail("not-found", "Photo not found.");
  if (action === "hide") {
    await ref.update({ hidden: true, hiddenReason: "admin", needsReview: false, moderatedBy: uid, moderatedAt: FieldValue.serverTimestamp() });
    await revokeDownloadLinks(snap.get("storagePath"));
  } else {
    await ref.update({ hidden: false, hiddenReason: null, needsReview: false, moderatedBy: uid, moderatedAt: FieldValue.serverTimestamp() });
  }
  await db.collection("moderationLog").add({
    photoId, action, adminUid: uid, reportCount: snap.get("reportCount") ?? 0, createdAt: FieldValue.serverTimestamp(),
  });
  return { ok: true };
});
