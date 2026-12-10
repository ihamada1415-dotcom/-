import { initializeApp } from "firebase-admin/app";
import { getDatabase } from "firebase-admin/database";
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { onValueDeleted } from "firebase-functions/v2/database";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { logger } from "firebase-functions";

initializeApp();
const db = getFirestore();

/** مهلة قبل ما نعتبر إن المستخدم طلع فعلًا (عشان انقطاع النت القصير). */
const RECONNECT_GRACE_MS = 20_000;
/** وقت أنيميشن القيام من الكرسي عند الكل. */
const LEAVE_ANIMATION_MS = 3_000;

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

interface Presence {
  roomId: string;
  seatIndex: number;
  sessionId: string;
}

/**
 * انقطع الحضور (التطبيق انقفل بالقوة، النت راح، الجوال طفى...).
 * لو ما رجع خلال المهلة: الشخصية تقوم من الكرسي والجلسة تنحرق.
 */
export const onPresenceGone = onValueDeleted(
  { ref: "/presence/{uid}", timeoutSeconds: 120 },
  async (event) => {
    const uid = event.params.uid;
    const before = event.data.val() as Presence | null;
    if (!before?.sessionId) return;

    await sleep(RECONNECT_GRACE_MS);
    const now = await getDatabase().ref(`presence/${uid}`).get();
    if (now.exists() && now.val()?.sessionId === before.sessionId) {
      logger.info("presence restored", { uid });
      return;
    }

    const sessionRef = db.collection("sessions").doc(before.sessionId);
    const seatRef = db
      .collection("rooms").doc(before.roomId)
      .collection("seats").doc(String(before.seatIndex));

    const burned = await db.runTransaction(async (tx) => {
      const [session, seat] = await Promise.all([tx.get(sessionRef), tx.get(seatRef)]);
      if (!session.exists || session.get("result") !== "running") return false;
      tx.update(sessionRef, { result: "burned", endedAt: FieldValue.serverTimestamp() });
      if (seat.exists && seat.get("sessionId") === before.sessionId) {
        tx.update(seatRef, { state: "leaving" });
      }
      return true;
    });
    if (!burned) return;

    logger.info("session burned after disconnect", { uid, sessionId: before.sessionId });
    await sleep(LEAVE_ANIMATION_MS);
    await deleteSeatIfSession(seatRef, before.sessionId);
  }
);

/** جلسة نجحت → نضيف العملات والدقائق (العميل ما يقدر يعدّلها). */
export const onSessionFinished = onDocumentUpdated("sessions/{id}", async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;
  if (before.result !== "running" || after.result !== "success") return;

  const minutes = Number(after.durationMin) || 0;
  await db.collection("users").doc(after.uid).set(
    {
      coins: FieldValue.increment(minutes),
      totalFocusMin: FieldValue.increment(minutes),
    },
    { merge: true }
  );
});

/** تنظيف: كراسي انتهى وقتها من زمان ولا أحد قوّمها. */
export const cleanupStaleSeats = onSchedule("every 10 minutes", async () => {
  const cutoff = Timestamp.fromMillis(Date.now() - 10 * 60_000);
  const stale = await db.collectionGroup("seats").where("endsAt", "<", cutoff).get();
  await Promise.all(stale.docs.map((d) => d.ref.delete()));
  if (!stale.empty) logger.info("removed stale seats", { count: stale.size });
});

async function deleteSeatIfSession(
  seatRef: FirebaseFirestore.DocumentReference,
  sessionId: string
) {
  await db.runTransaction(async (tx) => {
    const seat = await tx.get(seatRef);
    if (seat.exists && seat.get("sessionId") === sessionId) tx.delete(seatRef);
  });
}
