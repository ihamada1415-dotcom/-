import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../theme.dart';
import '../../ui/components.dart';
import '../progress/progress.dart';
import '../progress/progress_widgets.dart';
import '../rooms/room_models.dart';

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    final profile = ref.watch(profileProvider).value;
    final summary = ref.watch(focusSummaryProvider);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('سجلّك')),
      body: AppBackground(
        child: history.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (list) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              // الرقم الأساسي
              FadeSlideIn(
                child: GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('مجموع تركيزك', style: t.bodyMedium),
                    const SizedBox(height: 2),
                    Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      Text(_hours(profile?.totalFocusMin ?? 0),
                          style: const TextStyle(
                              fontFamily: appFont, fontSize: 48, fontWeight: FontWeight.w700, color: AppColors.text)),
                    ]),
                    const SizedBox(height: 14),
                    Row(children: [
                      _Kpi(label: 'جلسة ناجحة', value: '${summary.successCount}', icon: '⭐'),
                      _Kpi(label: 'روم محروق', value: '${summary.burnedCount}', icon: '🔥'),
                      _Kpi(label: 'أيام متتالية', value: '${summary.streakDays}', icon: '📅'),
                    ]),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              FadeSlideIn(
                delay: const Duration(milliseconds: 40),
                child: GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    LevelBar(level: ref.watch(levelProvider)),
                    const SizedBox(height: 16),
                    Text('الأوسمة  ${ref.watch(unlockedProvider).length}/${achievements.length}', style: t.titleMedium),
                    const SizedBox(height: 10),
                    AchievementsGrid(unlocked: ref.watch(unlockedProvider)),
                    const SizedBox(height: 16),
                    Text('لبس ينفتح بالمستوى', style: t.titleMedium),
                    const SizedBox(height: 6),
                    UnlocksRow(level: ref.watch(levelProvider).number),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              FadeSlideIn(
                delay: const Duration(milliseconds: 80),
                child: GlassCard(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('دقائق التركيز — آخر ٧ أيام', style: t.titleMedium),
                    Text('الجلسات الناجحة بس', style: t.bodySmall),
                    const SizedBox(height: 14),
                    WeekChart(days: summary.lastWeek),
                  ]),
                ),
              ),
              const SizedBox(height: 22),
              Text('الجلسات', style: t.titleMedium),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Column(children: [
                    const Text('📚', style: TextStyle(fontSize: 44)),
                    const SizedBox(height: 10),
                    Text('ما فيه جلسات للحين', style: t.titleMedium),
                    Text('ادخل المكتبة واجلس أول جلسة', style: t.bodyMedium),
                  ]),
                ),
              for (final (i, s) in list.indexed)
                FadeSlideIn(
                  delay: Duration(milliseconds: 120 + 30 * i.clamp(0, 10)),
                  child: _SessionRow(record: s),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String _hours(int minutes) {
    if (minutes < 60) return '$minutes د';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h س' : '$h س $m د';
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final String icon;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Row(children: [
          Text(icon, style: const TextStyle(fontSize: 17)),
          const SizedBox(width: 6),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value,
                style: const TextStyle(fontFamily: appFont, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
            Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5)),
          ]),
        ]),
      );
}

/// أعمدة آخر ٧ أيام. سلسلة وحدة بلون مفحوص (AppColors.chart)، أعمدة رفيعة
/// (≤ 24)، زوايا 4 من فوق ومربعة عند الأساس، رقم على عمود اليوم والأعلى بس،
/// والضغط على أي عمود يطلع قيمته.
class WeekChart extends StatefulWidget {
  const WeekChart({super.key, required this.days, this.height = 160});
  final List<({DateTime day, int minutes})> days;
  final double height;

  static const _names = ['إثن', 'ثلث', 'أرب', 'خمس', 'جمع', 'سبت', 'أحد'];

  @override
  State<WeekChart> createState() => _WeekChartState();
}

class _WeekChartState extends State<WeekChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    final maxV = days.fold<int>(0, (m, d) => d.minutes > m ? d.minutes : m);
    final top = maxV == 0 ? 60 : (maxV * 1.2).ceil();
    final maxIndex = maxV == 0 ? -1 : days.indexWhere((d) => d.minutes == maxV);
    const labelH = 20.0;
    const valueH = 20.0;
    final plotH = widget.height - labelH - valueH;
    final t = Theme.of(context).textTheme;

    return SizedBox(
      height: widget.height,
      child: Stack(children: [
        // خط الأساس (هادي)
        Positioned(
          left: 0,
          right: 0,
          bottom: labelH,
          child: Container(height: 1, color: Colors.white.withValues(alpha: 0.14)),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < days.length; i++)
              Expanded(
                child: Semantics(
                  label: '${i == days.length - 1 ? 'اليوم' : WeekChart._names[days[i].day.weekday - 1]}: ${days[i].minutes} دقيقة',
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selected = _selected == i ? null : i);
                    },
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      SizedBox(
                        height: valueH,
                        child: (i == days.length - 1 || i == maxIndex || i == _selected) && days[i].minutes > 0
                            ? Text('${days[i].minutes}',
                                style: TextStyle(
                                  fontFamily: appFont,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: i == _selected ? AppColors.text : AppColors.textSecondary,
                                ))
                            : null,
                      ),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: days[i].minutes / top),
                        duration: Duration(milliseconds: 600 + i * 60),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => Container(
                          width: 22,
                          height: days[i].minutes == 0 ? 2 : (plotH * v).clamp(4.0, plotH),
                          decoration: BoxDecoration(
                            color: days[i].minutes == 0
                                ? Colors.white.withValues(alpha: 0.12)
                                : (_selected == null || _selected == i
                                    ? AppColors.chart
                                    : AppColors.chart.withValues(alpha: 0.45)),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: labelH,
                        child: Center(
                          child: Text(
                            i == days.length - 1 ? 'اليوم' : WeekChart._names[days[i].day.weekday - 1],
                            style: t.bodySmall?.copyWith(
                              fontSize: 11.5,
                              fontWeight: i == days.length - 1 ? FontWeight.w700 : FontWeight.w400,
                              color: i == days.length - 1 ? AppColors.text : AppColors.textTertiary,
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      ]),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.record});
  final SessionRecord record;

  @override
  Widget build(BuildContext context) {
    final s = record;
    final (icon, label, color) = switch (s.result) {
      'success' => ('⭐', 'نجحت', AppColors.success),
      'burned' => ('🔥', 'محروقة', AppColors.fire),
      _ => ('⏳', 'شغّالة', AppColors.amber),
    };
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
          child: Center(child: Text(icon, style: const TextStyle(fontSize: 18))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${s.durationMin} دقيقة', style: t.titleMedium),
            Text(_when(s.startedAt), style: t.bodySmall),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Text(label, style: const TextStyle(fontFamily: appFont, fontSize: 12, color: AppColors.text)),
        ),
      ]),
    );
  }

  static String _when(DateTime d) {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final time = '${two(d.hour)}:${two(d.minute)}';
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days == 0) return 'اليوم $time';
    if (days == 1) return 'أمس $time';
    return '${d.year}/${two(d.month)}/${two(d.day)} · $time';
  }
}
