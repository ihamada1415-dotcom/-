import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/features/session/session_controller.dart';

class FakeProbe implements ScreenStateProbe {
  bool lockedNow = false;
  bool lockedFlag = false;

  @override
  Future<bool> isLockedNow() async => lockedNow;
  @override
  Future<bool> wasLockedSinceReset() async => lockedFlag;
  @override
  Future<void> resetLockFlag() async => lockedFlag = lockedNow;

  void lock() => lockedNow = lockedFlag = true;
  void unlock() => lockedNow = false;
}

class FakeBackend implements SessionBackend {
  final burns = <BurnReason>[];
  int completes = 0;

  @override
  Future<void> onBurn(BurnReason reason) async => burns.add(reason);
  @override
  Future<void> onComplete() async => completes++;
}

void main() {
  late FakeProbe probe;
  late FakeBackend backend;

  SessionController make(FakeAsync async) => SessionController(
        backend: backend,
        probe: probe,
        clock: () => async.getClock(DateTime(2026)).now(),
      );

  setUp(() {
    probe = FakeProbe();
    backend = FakeBackend();
  });

  test('تكتمل الجلسة لما يخلص الوقت', () {
    fakeAsync((async) {
      final c = make(async)..start(const Duration(minutes: 25));
      async.elapse(const Duration(minutes: 24, seconds: 59));
      expect(c.status, SessionStatus.running);
      async.elapse(const Duration(seconds: 2));
      expect(c.status, SessionStatus.completed);
      expect(backend.completes, 1);
      expect(backend.burns, isEmpty);
    });
  });

  test('الخروج من التطبيق أكثر من مهلة السماح يحرق الروم', () {
    fakeAsync((async) {
      final c = make(async)..start(const Duration(minutes: 25));
      async.elapse(const Duration(minutes: 3));
      c.onBackgrounded();
      async.elapse(const Duration(seconds: 6));
      expect(c.status, SessionStatus.burned);
      expect(c.burnReason, BurnReason.leftApp);
      expect(backend.burns, [BurnReason.leftApp]);
    });
  });

  test('الرجوع خلال مهلة السماح ما يحرق', () {
    fakeAsync((async) {
      final c = make(async)..start(const Duration(minutes: 25));
      c.onBackgrounded();
      async.elapse(const Duration(seconds: 3));
      c.onResumed();
      async.elapse(const Duration(seconds: 10));
      expect(c.status, SessionStatus.running);
      expect(backend.burns, isEmpty);
    });
  });

  test('قفل الشاشة ما يحرق، والجلسة تكمل وهي مقفلة', () {
    fakeAsync((async) {
      final c = make(async)..start(const Duration(minutes: 10));
      probe.lock();
      c.onBackgrounded();
      async.elapse(const Duration(minutes: 5));
      expect(c.status, SessionStatus.running);
      probe.unlock();
      c.onResumed();
      async.flushMicrotasks();
      expect(c.status, SessionStatus.running);
      async.elapse(const Duration(minutes: 5, seconds: 1));
      expect(c.status, SessionStatus.completed);
      expect(backend.burns, isEmpty);
    });
  });

  test('الجلسة تخلص والشاشة مقفلة → تنحسب ناجحة', () {
    fakeAsync((async) {
      final c = make(async)..start(const Duration(minutes: 10));
      probe.lock();
      c.onBackgrounded();
      async.elapse(const Duration(minutes: 12));
      expect(c.status, SessionStatus.completed);
    });
  });

  test('iOS: المؤقت ما اشتغل بالخلفية، والحساب يصير عند الرجوع', () {
    fakeAsync((async) {
      // نحاكي إن التطبيق كان موقوف: الساعة تمشي بدون ما أي مؤقت يشتغل
      var now = DateTime(2026);
      final c = SessionController(backend: backend, probe: probe, clock: () => now)
        ..start(const Duration(minutes: 25));
      c.onBackgrounded();
      now = now.add(const Duration(minutes: 2));
      c.onResumed();
      async.flushMicrotasks();
      expect(c.status, SessionStatus.burned);
    });
  });

  test('الاستسلام يحرق الروم مرة وحدة بس', () {
    fakeAsync((async) {
      final c = make(async)..start(const Duration(minutes: 25));
      c.giveUp();
      c.giveUp();
      c.onBackgrounded();
      async.elapse(const Duration(seconds: 10));
      expect(backend.burns, [BurnReason.gaveUp]);
      expect(c.status, SessionStatus.burned);
    });
  });

  test('سحب الإشعارات (inactive) ما يأثر، والخلفية قبل البداية ما تحرق', () {
    fakeAsync((async) {
      final c = make(async);
      c.onBackgrounded();
      async.elapse(const Duration(seconds: 10));
      expect(c.status, SessionStatus.idle);
      expect(backend.burns, isEmpty);
    });
  });
}
