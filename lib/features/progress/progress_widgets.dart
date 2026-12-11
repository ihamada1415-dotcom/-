import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../avatar/avatar_model.dart';
import 'progress.dart';

/// شارة المستوى وشريط التقدّم للي بعده.
class LevelBar extends StatelessWidget {
  const LevelBar({super.key, required this.level, this.compact = false});
  final Level level;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: 'المستوى ${level.number}، ${level.title}. باقي ${level.minutesToNext} دقيقة للمستوى اللي بعده',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          _LevelBadge(number: level.number, size: compact ? 22 : 30),
          const SizedBox(width: 8),
          Expanded(
            child: Text(level.title,
                style: (compact ? t.bodySmall : t.titleMedium)?.copyWith(color: AppColors.amberLight),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          if (!compact) Text('باقي ${level.minutesToNext} د', style: t.bodySmall),
        ]),
        SizedBox(height: compact ? 5 : 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: level.progress),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: compact ? 4 : 7,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: const AlwaysStoppedAnimation(AppColors.amber),
            ),
          ),
        ),
      ]),
    );
  }
}

class _LevelBadge extends StatelessWidget {
  const _LevelBadge({required this.number, required this.size});
  final int number;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.amberLight, AppColors.amberDeep],
          ),
          boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.35), blurRadius: 10)],
        ),
        child: Text('$number',
            style: TextStyle(
                fontFamily: appFont, fontSize: size * 0.48, fontWeight: FontWeight.w700, color: AppColors.onAmber)),
      );
}

/// شبكة الأوسمة: المفتوح ملوّن، والمقفول باهت وعليه وصفه.
class AchievementsGrid extends StatelessWidget {
  const AchievementsGrid({super.key, required this.unlocked});
  final Set<String> unlocked;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.8,
      ),
      itemCount: achievements.length,
      itemBuilder: (context, i) {
        final a = achievements[i];
        final on = unlocked.contains(a.id);
        return Semantics(
          label: '${a.title}: ${a.description}${on ? '' : '، مقفول'}',
          button: true,
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text('${a.icon} ${a.title} — ${a.description}${on ? ' ✓' : ''}')),
              );
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: on ? AppColors.amber.withValues(alpha: 0.13) : Colors.white.withValues(alpha: 0.03),
                border: Border.all(color: on ? AppColors.amber.withValues(alpha: 0.5) : AppColors.outline),
              ),
              child: Column(children: [
                Expanded(
                  child: Center(
                    child: Opacity(
                      opacity: on ? 1 : 0.28,
                      child: Text(a.icon, style: const TextStyle(fontSize: 30)),
                    ),
                  ),
                ),
                Text(
                  a.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                    fontFamily: appFont,
                    fontSize: 11.5,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: on ? AppColors.text : AppColors.textTertiary,
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// المكافآت الجاية: اللبس اللي ينفتح بالمستوى.
class UnlocksRow extends StatelessWidget {
  const UnlocksRow({super.key, required this.level});
  final int level;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final items = Avatar.outfits.where((o) => o.level > 1).toList();
    return Column(children: [
      for (final o in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: o.color,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.white24),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(o.label, style: t.bodyLarge)),
            if (o.level <= level)
              const Text('✓ مفتوح', style: TextStyle(fontFamily: appFont, color: AppColors.success, fontSize: 13))
            else
              Text('🔒 مستوى ${o.level}', style: t.bodySmall),
          ]),
        ),
    ]);
  }
}
