import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../rooms/room_models.dart';

/// المستوى من مجموع دقائق التركيز الناجحة.
///
/// كل مستوى يحتاج أكثر من اللي قبله بنص ساعة: من ١→٢ ساعة، ٢→٣ ساعة ونص...
class Level {
  const Level._(this.number, this.minutesIntoLevel, this.minutesForLevel);

  final int number;
  final int minutesIntoLevel;
  final int minutesForLevel;

  /// دقائق الانتقال من المستوى [level] للي بعده.
  static int cost(int level) => 60 + 30 * (level - 1);

  /// مجموع الدقائق اللازمة للوصول للمستوى [level].
  static int threshold(int level) {
    var total = 0;
    for (var l = 1; l < level; l++) {
      total += cost(l);
    }
    return total;
  }

  factory Level.fromMinutes(int minutes) {
    var level = 1;
    var left = minutes < 0 ? 0 : minutes;
    while (left >= cost(level)) {
      left -= cost(level);
      level++;
    }
    return Level._(level, left, cost(level));
  }

  double get progress => minutesIntoLevel / minutesForLevel;
  int get minutesToNext => minutesForLevel - minutesIntoLevel;

  String get title => titleFor(number);

  static String titleFor(int level) {
    if (level >= 16) return 'أسطورة المكتبة';
    if (level >= 12) return 'راوي';
    if (level >= 9) return 'عالِم';
    if (level >= 6) return 'مثابر';
    if (level >= 4) return 'باحث';
    if (level >= 2) return 'قارئ';
    return 'زائر جديد';
  }
}

/// إنجاز (وسام) يتحسب من سجل الجلسات.
class Achievement {
  const Achievement(this.id, this.icon, this.title, this.description, this.check);

  final String id;
  final String icon;
  final String title;
  final String description;
  final bool Function(ProgressFacts f) check;
}

/// الأرقام اللي تحتاجها الإنجازات.
class ProgressFacts {
  const ProgressFacts({
    required this.totalMinutes,
    required this.successCount,
    required this.streakDays,
    required this.longestSession,
    required this.cleanRun,
    required this.nightOwl,
    required this.earlyBird,
    required this.bestDayMinutes,
  });

  final int totalMinutes;
  final int successCount;
  final int streakDays;
  final int longestSession;

  /// كم جلسة ناجحة ورا بعض بدون حرق (من الأحدث).
  final int cleanRun;

  /// جلسة ناجحة بدأت بعد ١٠ بالليل.
  final bool nightOwl;

  /// جلسة ناجحة بدأت قبل ٧ الصبح.
  final bool earlyBird;
  final int bestDayMinutes;

  factory ProgressFacts.from(List<SessionRecord> history, FocusSummary summary, int totalMinutes) {
    final ok = history.where((s) => s.result == 'success').toList();
    var clean = 0;
    for (final s in history) {
      if (s.result == 'running') continue;
      if (s.result != 'success') break;
      clean++;
    }
    final perDay = <DateTime, int>{};
    for (final s in ok) {
      final d = DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day);
      perDay.update(d, (v) => v + s.durationMin, ifAbsent: () => s.durationMin);
    }
    // أطول سلسلة أيام (عشان الوسام ما ينقفل لو انقطعت السلسلة بعدين)
    final days = perDay.keys.toList()..sort();
    var best = 0, run = 0;
    DateTime? prev;
    for (final d in days) {
      run = prev != null && d.difference(prev).inHours.round() == 24 ? run + 1 : 1;
      if (run > best) best = run;
      prev = d;
    }
    return ProgressFacts(
      totalMinutes: totalMinutes,
      successCount: summary.successCount,
      streakDays: best > summary.streakDays ? best : summary.streakDays,
      longestSession: ok.fold(0, (m, s) => s.durationMin > m ? s.durationMin : m),
      cleanRun: clean,
      nightOwl: ok.any((s) => s.startedAt.hour >= 22),
      earlyBird: ok.any((s) => s.startedAt.hour < 7 && s.startedAt.hour >= 3),
      bestDayMinutes: perDay.values.fold(0, (m, v) => v > m ? v : m),
    );
  }
}

const achievements = <Achievement>[
  Achievement('first', '🌱', 'أول جلسة', 'خلّصت أول جلسة تركيز', _first),
  Achievement('streak3', '🔥', '٣ أيام ورا بعض', 'ركّزت ٣ أيام متتالية', _streak3),
  Achievement('streak7', '📅', 'أسبوع كامل', 'ركّزت ٧ أيام متتالية', _streak7),
  Achievement('long45', '⏳', 'نفس طويل', 'جلسة وحدة ٤٥ دقيقة أو أكثر', _long45),
  Achievement('long90', '🏔️', 'غوص عميق', 'جلسة وحدة ٩٠ دقيقة', _long90),
  Achievement('ten', '⭐', '١٠ جلسات', 'خلّصت ١٠ جلسات ناجحة', _ten),
  Achievement('clean5', '🛡️', 'ما احترقت', '٥ جلسات ورا بعض بدون ما تطلع', _clean5),
  Achievement('day3h', '☀️', 'يوم منتج', '٣ ساعات تركيز في يوم واحد', _day3h),
  Achievement('hours10', '📚', '١٠ ساعات', 'مجموع تركيزك ١٠ ساعات', _hours10),
  Achievement('night', '🌙', 'سهران يذاكر', 'جلسة بعد الساعة ١٠ بالليل', _night),
  Achievement('early', '🌅', 'من بدري', 'جلسة قبل الساعة ٧ الصبح', _early),
  Achievement('hours50', '🏆', '٥٠ ساعة', 'مجموع تركيزك ٥٠ ساعة', _hours50),
];

bool _first(ProgressFacts f) => f.successCount >= 1;
bool _streak3(ProgressFacts f) => f.streakDays >= 3;
bool _streak7(ProgressFacts f) => f.streakDays >= 7;
bool _long45(ProgressFacts f) => f.longestSession >= 45;
bool _long90(ProgressFacts f) => f.longestSession >= 90;
bool _ten(ProgressFacts f) => f.successCount >= 10;
bool _clean5(ProgressFacts f) => f.cleanRun >= 5;
bool _day3h(ProgressFacts f) => f.bestDayMinutes >= 180;
bool _hours10(ProgressFacts f) => f.totalMinutes >= 600;
bool _night(ProgressFacts f) => f.nightOwl;
bool _early(ProgressFacts f) => f.earlyBird;
bool _hours50(ProgressFacts f) => f.totalMinutes >= 3000;

/// اللي فتحها المستخدم.
Set<String> unlockedAchievements(ProgressFacts f) => {
      for (final a in achievements)
        if (a.check(f)) a.id,
    };

final levelProvider = Provider<Level>(
    (ref) => Level.fromMinutes(ref.watch(profileProvider).value?.totalFocusMin ?? 0));

final progressFactsProvider = Provider<ProgressFacts>((ref) => ProgressFacts.from(
      ref.watch(historyProvider).value ?? const [],
      ref.watch(focusSummaryProvider),
      ref.watch(profileProvider).value?.totalFocusMin ?? 0,
    ));

final unlockedProvider = Provider<Set<String>>((ref) => unlockedAchievements(ref.watch(progressFactsProvider)));
