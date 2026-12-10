import 'dart:async';

import 'package:firebase_database/firebase_database.dart';

/// الحضور في Realtime Database.
/// لو انقطع النت أو انقفل التطبيق بالقوة، السيرفر يمسح الحضور تلقائيًا
/// (onDisconnect)، وCloud Function تنتظر شوي: إذا ما رجع، تقوّم الشخصية
/// من الكرسي وتحرق الجلسة.
abstract class PresenceGateway {
  Future<void> enter({
    required String uid,
    required String roomId,
    required int seatIndex,
    required String sessionId,
  });
  Future<void> leave(String uid);
}

/// للنسخة التجريبية: ما فيه سيرفر.
class NoopPresence implements PresenceGateway {
  @override
  Future<void> enter({
    required String uid,
    required String roomId,
    required int seatIndex,
    required String sessionId,
  }) async {}

  @override
  Future<void> leave(String uid) async {}
}

class PresenceService implements PresenceGateway {
  PresenceService(this._db);

  final FirebaseDatabase _db;
  StreamSubscription<DatabaseEvent>? _connectedSub;

  DatabaseReference _ref(String uid) => _db.ref('presence/$uid');

  @override
  Future<void> enter({
    required String uid,
    required String roomId,
    required int seatIndex,
    required String sessionId,
  }) async {
    final ref = _ref(uid);
    final data = {
      'roomId': roomId,
      'seatIndex': seatIndex,
      'sessionId': sessionId,
      'at': ServerValue.timestamp,
    };
    Future<void> publish() async {
      await ref.onDisconnect().remove();
      await ref.set(data);
    }

    await publish();
    // لو انقطع النت ورجع بسرعة، نرجّع الحضور قبل ما السيرفر يحرق الجلسة.
    await _connectedSub?.cancel();
    var first = true;
    _connectedSub = _db.ref('.info/connected').onValue.listen((e) {
      if (first) {
        first = false;
        return;
      }
      if (e.snapshot.value == true) publish().catchError((_) {});
    });
  }

  @override
  Future<void> leave(String uid) async {
    await _connectedSub?.cancel();
    _connectedSub = null;
    final ref = _ref(uid);
    await ref.onDisconnect().cancel();
    await ref.remove();
  }
}
