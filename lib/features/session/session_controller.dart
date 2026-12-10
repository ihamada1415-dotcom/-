import 'dart:async';

import 'package:flutter/foundation.dart';

enum SessionStatus { idle, running, burned, completed }

enum BurnReason { leftApp, gaveUp }

/// يكشف إذا الشاشة انقفلت. قفل الشاشة ما يحرق الجلسة (مثل Forest)،
/// لكن الخروج لتطبيق ثاني يحرقها.
abstract class ScreenStateProbe {
  /// هل الشاشة مقفلة / مطفية الحين؟
  Future<bool> isLockedNow();

  /// هل انقفلت الشاشة في أي لحظة من آخر [resetLockFlag]؟
  Future<bool> wasLockedSinceReset();

  Future<void> resetLockFlag();
}

/// اللي ينفّذ أثر الجلسة على السيرفر (Firestore / RTDB).
abstract class SessionBackend {
  Future<void> onBurn(BurnReason reason);
  Future<void> onComplete();
}

/// منطق الجلسة بدون أي اعتماد على Firebase أو الواجهة، عشان يكون قابل للاختبار.
///
/// القواعد:
/// - التطبيق يروح للخلفية → تبدأ مهلة سماح [grace].
/// - لو رجع قبل المهلة → ما صار شي.
/// - لو خلصت المهلة والشاشة ما انقفلت → تحترق الجلسة (الشخصية تقوم من الكرسي).
/// - لو الشاشة انقفلت → الجلسة تكمل عادي.
/// - على iOS المؤقتات تتوقف في الخلفية، فنعيد الحساب لحظة الرجوع للتطبيق.
class SessionController extends ChangeNotifier {
  SessionController({
    required this.backend,
    required this.probe,
    this.grace = const Duration(seconds: 5),
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final SessionBackend backend;
  final ScreenStateProbe probe;
  final Duration grace;
  final DateTime Function() _now;

  SessionStatus _status = SessionStatus.idle;
  SessionStatus get status => _status;

  BurnReason? _burnReason;
  BurnReason? get burnReason => _burnReason;

  Duration _duration = Duration.zero;
  Duration get duration => _duration;

  DateTime? _endsAt;
  DateTime? get endsAt => _endsAt;

  DateTime? _backgroundedAt;
  bool _lockedWhileAway = false;
  Timer? _ticker;
  Timer? _graceTimer;

  Duration get remaining {
    final end = _endsAt;
    if (end == null) return Duration.zero;
    final r = end.difference(_now());
    return r.isNegative ? Duration.zero : r;
  }

  bool get isRunning => _status == SessionStatus.running;

  void start(Duration duration) {
    if (isRunning) return;
    _duration = duration;
    _endsAt = _now().add(duration);
    _status = SessionStatus.running;
    _burnReason = null;
    _backgroundedAt = null;
    _lockedWhileAway = false;
    probe.resetLockFlag();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    notifyListeners();
  }

  void _tick() {
    if (!isRunning) return;
    // لو التطبيق بالخلفية والشاشة مقفلة، نكمّل الجلسة لما يرجع.
    if (_now().isBefore(_endsAt!)) {
      notifyListeners();
      return;
    }
    if (_backgroundedAt == null || _lockedWhileAway) {
      _complete();
    }
  }

  /// التطبيق راح للخلفية (AppLifecycleState.paused / hidden).
  void onBackgrounded() {
    if (!isRunning || _backgroundedAt != null) return;
    _backgroundedAt = _now();
    _graceTimer?.cancel();
    _graceTimer = Timer(grace, _evaluateAway);
  }

  Future<void> _evaluateAway() async {
    if (!isRunning || _backgroundedAt == null) return;
    if (await _screenWasLocked()) {
      _lockedWhileAway = true;
      return;
    }
    if (!isRunning || _backgroundedAt == null) return;
    burn(BurnReason.leftApp);
  }

  /// المستخدم رجع للتطبيق (AppLifecycleState.resumed).
  Future<void> onResumed() async {
    _graceTimer?.cancel();
    final since = _backgroundedAt;
    if (!isRunning || since == null) return;

    final awayFor = _now().difference(since);
    final locked = _lockedWhileAway || await _screenWasLocked();
    _backgroundedAt = null;
    _lockedWhileAway = false;
    await probe.resetLockFlag();

    if (!isRunning) return;
    if (awayFor >= grace && !locked) {
      burn(BurnReason.leftApp);
      return;
    }
    if (!_now().isBefore(_endsAt!)) _complete();
  }

  Future<bool> _screenWasLocked() async {
    try {
      return await probe.wasLockedSinceReset() || await probe.isLockedNow();
    } catch (_) {
      // لو ما قدرنا نعرف، نفترض إنه طلع من التطبيق.
      return false;
    }
  }

  /// "حرق الروم": الجلسة تفشل والشخصية تقوم من الكرسي.
  void burn(BurnReason reason) {
    if (!isRunning) return;
    _status = SessionStatus.burned;
    _burnReason = reason;
    _stopTimers();
    notifyListeners();
    backend.onBurn(reason);
  }

  void giveUp() => burn(BurnReason.gaveUp);

  void _complete() {
    if (!isRunning) return;
    _status = SessionStatus.completed;
    _stopTimers();
    notifyListeners();
    backend.onComplete();
  }

  void _stopTimers() {
    _ticker?.cancel();
    _graceTimer?.cancel();
    _ticker = null;
    _graceTimer = null;
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }
}
