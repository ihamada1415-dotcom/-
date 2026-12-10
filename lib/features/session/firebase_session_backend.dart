import 'dart:async';

import 'package:wakelock_plus/wakelock_plus.dart';

import '../presence/presence_service.dart';
import '../rooms/room_models.dart';
import '../rooms/room_repository.dart';
import 'session_controller.dart';
import 'session_repository.dart';

/// ينفّذ نتيجة الجلسة على Firebase:
/// - الحرق: الكرسي يصير "leaving" (الكل يشوف الشخصية تقوم)، ثم ينحذف.
/// - النجاح: الكرسي يصير "celebrating"، ثم ينحذف، والعملات تنضاف من السيرفر.
class FirebaseSessionBackend implements SessionBackend {
  FirebaseSessionBackend({
    required this.rooms,
    required this.sessions,
    required this.presence,
    required this.uid,
    required this.roomId,
    required this.seatIndex,
    required this.sessionId,
    this.leaveAnimation = const Duration(milliseconds: 2500),
  });

  final RoomRepository rooms;
  final SessionRepository sessions;
  final PresenceService presence;
  final String uid;
  final String roomId;
  final int seatIndex;
  final String sessionId;
  final Duration leaveAnimation;

  @override
  Future<void> onBurn(BurnReason reason) =>
      _end(result: 'burned', seatState: SeatState.leaving);

  @override
  Future<void> onComplete() => _end(result: 'success', seatState: SeatState.celebrating);

  Future<void> _end({required String result, required SeatState seatState}) async {
    unawaited(WakelockPlus.disable().catchError((_) {}));
    await _try(() => rooms.setSeatState(roomId, seatIndex, seatState));
    await _try(() => sessions.finish(sessionId, result));
    await Future<void>.delayed(leaveAnimation);
    await _try(() => rooms.freeSeat(roomId, seatIndex));
    await _try(() => presence.leave(uid));
  }

  Future<void> _try(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {
      // لو فشل (مثلًا بدون نت)، Cloud Function بتنظف لما ينقطع الحضور.
    }
  }
}
