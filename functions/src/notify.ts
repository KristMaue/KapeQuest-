import { FieldValue } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { logger } from "firebase-functions";
import { db } from "./admin";

/** Notification categories the user can switch off in Profile > Settings. */
export type PrefKey = "newQuests" | "winner" | "voteReminder" | "rewards" | "account";

export interface Note {
  type: string;
  title: string;
  body: string;
  cafeId?: string;
  route?: string;
}

/** In-app inbox entry (users/{uid}/notifications). Always written; push is optional. */
export async function addInbox(uid: string, note: Note): Promise<void> {
  await db.collection("users").doc(uid).collection("notifications").add({
    ...note,
    read: false,
    createdAt: FieldValue.serverTimestamp(),
  });
}

function wantsPush(user: FirebaseFirestore.DocumentData | undefined, pref: PrefKey): boolean {
  const prefs = (user?.notifPrefs ?? {}) as Record<string, unknown>;
  return prefs[pref] !== false && typeof user?.fcmToken === "string" && user.fcmToken.length > 0;
}

/**
 * Sends one push to many users through FCM in batches of 500 tokens, and
 * clears tokens FCM reports as invalid.
 */
export async function pushToUsers(
  userDocs: FirebaseFirestore.QueryDocumentSnapshot[],
  pref: PrefKey,
  note: Note,
  opts: { inbox?: boolean } = {},
): Promise<number> {
  const targets = userDocs.filter((d) => wantsPush(d.data(), pref));
  let sent = 0;
  for (let i = 0; i < targets.length; i += 500) {
    const chunk = targets.slice(i, i + 500);
    const tokens = chunk.map((d) => d.get("fcmToken") as string);
    const res = await getMessaging().sendEachForMulticast({
      tokens,
      notification: { title: note.title, body: note.body },
      data: { type: note.type, cafeId: note.cafeId ?? "", route: note.route ?? "" },
      android: { priority: "high" },
      apns: { payload: { aps: { sound: "default" } } },
    });
    sent += res.successCount;
    const stale = res.responses
      .map((r, idx) => (!r.success && isInvalidToken(r.error?.code) ? chunk[idx].ref : null))
      .filter((r): r is FirebaseFirestore.DocumentReference => r != null);
    await Promise.all(stale.map((ref) => ref.update({ fcmToken: FieldValue.delete() })));
  }
  if (opts.inbox) {
    // Inbox for everyone in the audience, not only those with push enabled.
    const writer = db.bulkWriter();
    for (const d of userDocs) {
      writer.create(d.ref.collection("notifications").doc(), {
        ...note, read: false, createdAt: FieldValue.serverTimestamp(),
      });
    }
    await writer.close();
  }
  logger.info(`push ${note.type}: ${sent}/${targets.length} delivered`);
  return sent;
}

function isInvalidToken(code?: string): boolean {
  return code === "messaging/registration-token-not-registered" || code === "messaging/invalid-registration-token" ||
    code === "messaging/invalid-argument";
}

/** Inbox entry plus a push to one user, respecting their preference. */
export async function notifyUser(uid: string, pref: PrefKey, note: Note): Promise<void> {
  try {
    await addInbox(uid, note);
    const snap = await db.collection("users").doc(uid).get();
    if (!snap.exists || !wantsPush(snap.data(), pref)) return;
    await getMessaging().send({
      token: snap.get("fcmToken"),
      notification: { title: note.title, body: note.body },
      data: { type: note.type, cafeId: note.cafeId ?? "", route: note.route ?? "" },
    });
  } catch (e) {
    // A failed notification must never undo a reward that was already saved.
    logger.warn(`notifyUser ${note.type} failed`, e);
  }
}

/** Notifies every admin (role == admin) in their inbox and by push. */
export async function notifyAdmins(note: Note): Promise<void> {
  const admins = await db.collection("users").where("role", "==", "admin").get();
  await pushToUsers(admins.docs, "account", note, { inbox: true });
}
