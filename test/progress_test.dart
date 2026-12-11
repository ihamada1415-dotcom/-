import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/features/progress/progress.dart';
import 'package:library_focus/features/rooms/room_models.dart';
import 'package:library_focus/providers.dart';

SessionRecord _s(DateTime at, int min, [String result = 'success']) =>
    SessionRecord(id: '${at.millisecondsSinceEpoch}', durationMin: min, startedAt: at, result: result);

void main() {
  group('Level', () {
    test('يبدأ من ١ ويحتاج ساعة للثاني', () {
      expect(Level.fromMinutes(0).number, 1);
      expect(Level.fromMinutes(59).number, 1);
      expect(Level.fromMinutes(60).number, 2);
      expect(Level.fromMinutes(60).minutesIntoLevel, 0);
      expect(Level.fromMinutes(149).number, 2);
      expect(Level.fromMinutes(150).number, 3);
    });

    test('العتبة تطابق الحساب', () {
      for (var l = 1; l < 20; l++) {
        expect(Level.fromMinutes(Level.threshold(l)).number, l);
        expect(Level.fromMinutes(Level.threshold(l + 1) - 1).number, l);
      }
    });

    test('التقدّم بين ٠ و ١', () {
      final lv = Level.fromMinutes(90);
      expect(lv.progress, closeTo(30 / 90, 1e-9));
      expect(lv.minutesToNext, 60);
      expect(Level.titleFor(12), 'راوي');
    });
  });

  group('الأوسمة', () {
    final now = DateTime(2026, 12, 10, 15);

    ProgressFacts facts(List<SessionRecord> h, int total) =>
        ProgressFacts.from(h, FocusSummary.from(h, now), total);

    test('بدون جلسات: ولا وسام', () {
      expect(unlockedAchievements(facts(const [], 0)), isEmpty);
    });

    test('أول جلسة + سهران + نفس طويل', () {
      final h = [_s(DateTime(2026, 12, 9, 23), 50)];
      final u = unlockedAchievements(facts(h, 50));
      expect(u, containsAll(['first', 'night', 'long45']));
      expect(u, isNot(contains('long90')));
    });

    test('السلسلة الأطول تبقى حتى لو انقطعت', () {
      final h = [
        for (var d = 1; d <= 3; d++) _s(DateTime(2026, 12, d, 12), 25),
      ].reversed.toList();
      expect(unlockedAchievements(facts(h, 75)), contains('streak3'));
    });

    test('الحرق يقطع سلسلة النظافة', () {
      final h = [
        for (var i = 0; i < 4; i++) _s(now.subtract(Duration(hours: i + 1)), 25),
        _s(now.subtract(const Duration(hours: 6)), 25, 'burned'),
        for (var i = 0; i < 5; i++) _s(now.subtract(Duration(hours: 7 + i)), 25),
      ];
      expect(facts(h, 225).cleanRun, 4);
      expect(unlockedAchievements(facts(h, 225)), isNot(contains('clean5')));
    });
  });
}
