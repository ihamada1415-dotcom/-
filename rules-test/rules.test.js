// اختبارات قواعد الأمان: npm test (يشغّل Firebase Emulator)
import { readFileSync } from "node:fs";
import { after, before, beforeEach, test } from "node:test";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";
import { doc, getDoc, serverTimestamp, setDoc, Timestamp, updateDoc, deleteDoc } from "firebase/firestore";
import { ref, set } from "firebase/database";

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-library",
    firestore: { rules: readFileSync("../firestore.rules", "utf8") },
    database: { rules: readFileSync("../database.rules.json", "utf8") },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
});

const as = (uid) => env.authenticatedContext(uid).firestore();
const seat = (uid) => ({
  uid, name: uid, avatar: {}, sessionId: "s", state: "sitting",
  startedAt: serverTimestamp(), endsAt: Timestamp.now(),
});

test("المستخدم ما يقدر يعطي نفسه عملات", async () => {
  const db = as("a");
  await assertSucceeds(setDoc(doc(db, "users/a"), { name: "a", avatar: {} }));
  await assertFails(setDoc(doc(db, "users/a"), { name: "a", avatar: {}, coins: 999 }, { merge: true }));
  await assertFails(setDoc(doc(db, "users/b"), { name: "b", avatar: {} }));
});

test("كل واحد يجلس ويقوم بكرسيه بس", async () => {
  await assertSucceeds(setDoc(doc(as("a"), "rooms/public-1/seats/0"), seat("a")));
  await assertFails(setDoc(doc(as("b"), "rooms/public-1/seats/1"), seat("a")));
  await assertFails(setDoc(doc(as("b"), "rooms/public-1/seats/12"), seat("b")));
  await assertFails(updateDoc(doc(as("b"), "rooms/public-1/seats/0"), { state: "leaving" }));
  await assertFails(deleteDoc(doc(as("b"), "rooms/public-1/seats/0")));
  await assertSucceeds(updateDoc(doc(as("a"), "rooms/public-1/seats/0"), { state: "leaving" }));
  await assertSucceeds(deleteDoc(doc(as("a"), "rooms/public-1/seats/0")));
});

test("الغرف: العامة بالاسم الصحيح، والخاصة لصاحبها", async () => {
  const db = as("a");
  await assertSucceeds(setDoc(doc(db, "rooms/public-3"), { type: "public", name: "x" }));
  await assertFails(setDoc(doc(db, "rooms/hack"), { type: "public", name: "x" }));
  await assertSucceeds(setDoc(doc(db, "rooms/r1"), { type: "private", ownerUid: "a", code: "ABC234" }));
  await assertFails(setDoc(doc(db, "rooms/r2"), { type: "private", ownerUid: "b", code: "ABC234" }));
});

async function createSession(uid, id, durationMin = 25) {
  await assertSucceeds(setDoc(doc(as(uid), `sessions/${id}`), {
    uid, roomId: "public-1", durationMin, startedAt: serverTimestamp(), result: "running",
  }));
}

test("ما تقدر تنجح الجلسة قبل ما يخلص وقتها، بس تقدر تحرقها", async () => {
  await createSession("a", "s1");
  await assertFails(updateDoc(doc(as("a"), "sessions/s1"), { result: "success", endedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(as("b"), "sessions/s1"), { result: "burned", endedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(as("a"), "sessions/s1"), { result: "burned", endedAt: serverTimestamp() }));
  // بعد الحرق ما ينفع تغيّرها
  await assertFails(updateDoc(doc(as("a"), "sessions/s1"), { result: "success", endedAt: serverTimestamp() }));
});

test("الجلسة تنجح لما يخلص وقتها", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "sessions/old"), {
      uid: "a", roomId: "public-1", durationMin: 10, result: "running",
      startedAt: Timestamp.fromMillis(Date.now() - 11 * 60_000),
    });
  });
  await assertSucceeds(updateDoc(doc(as("a"), "sessions/old"), { result: "success", endedAt: serverTimestamp() }));
  await assertSucceeds(getDoc(doc(as("a"), "sessions/old")));
  await assertFails(getDoc(doc(as("b"), "sessions/old")));
});

test("مدة غير منطقية أو تاريخ مزوّر ترفض", async () => {
  const db = as("a");
  await assertFails(setDoc(doc(db, "sessions/x"), {
    uid: "a", roomId: "r", durationMin: 1, startedAt: serverTimestamp(), result: "running",
  }));
  await assertFails(setDoc(doc(db, "sessions/y"), {
    uid: "a", roomId: "r", durationMin: 25, result: "running",
    startedAt: Timestamp.fromMillis(Date.now() - 3600_000),
  }));
});

test("الحضور: كل واحد يكتب حضوره بس", async () => {
  const mine = env.authenticatedContext("a").database();
  await assertSucceeds(set(ref(mine, "presence/a"), { roomId: "r", seatIndex: 0, sessionId: "s" }));
  await assertFails(set(ref(mine, "presence/b"), { roomId: "r" }));
});
