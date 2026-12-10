import 'package:cloud_firestore/cloud_firestore.dart';

import '../rooms/room_models.dart';

class SessionRepository {
  SessionRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _sessions => _db.collection('sessions');

  String newSessionId() => _sessions.doc().id;

  Future<void> create({
    required String id,
    required String uid,
    required String roomId,
    required int durationMin,
  }) =>
      _sessions.doc(id).set({
        'uid': uid,
        'roomId': roomId,
        'durationMin': durationMin,
        'startedAt': FieldValue.serverTimestamp(),
        'result': 'running',
      });

  /// result = success | burned. قواعد الأمان تمنع success قبل انتهاء الوقت فعليًا.
  Future<void> finish(String id, String result) => _sessions.doc(id).update({
        'result': result,
        'endedAt': FieldValue.serverTimestamp(),
      });

  Stream<List<SessionRecord>> watchHistory(String uid, {int limit = 50}) => _sessions
      .where('uid', isEqualTo: uid)
      .orderBy('startedAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(SessionRecord.fromDoc).toList());
}
