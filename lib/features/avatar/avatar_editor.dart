import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../ui/components.dart';
import 'avatar_model.dart';
import 'character_painter.dart';

/// مسرح الشخصية: إضاءة، قاعدة، والشخصية تتحرك. اضغطها تحتفل 🎉
class CharacterStage extends StatefulWidget {
  const CharacterStage({super.key, required this.avatar, this.height = 270, this.onRandom});
  final Avatar avatar;
  final double height;
  final VoidCallback? onRandom;

  @override
  State<CharacterStage> createState() => _CharacterStageState();
}

class _CharacterStageState extends State<CharacterStage> {
  bool _cheer = false;

  @override
  void didUpdateWidget(CharacterStage old) {
    super.didUpdateWidget(old);
    if (old.avatar != widget.avatar) _celebrate(short: true);
  }

  Future<void> _celebrate({bool short = false}) async {
    setState(() => _cheer = true);
    await Future<void>.delayed(Duration(milliseconds: short ? 650 : 1400));
    if (mounted) setState(() => _cheer = false);
  }

  @override
  Widget build(BuildContext context) {
    final charW = widget.height * 0.6;
    return SizedBox(
      height: widget.height,
      child: Stack(alignment: Alignment.center, children: [
        // بقعة ضوء
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.1),
                radius: 0.75,
                colors: [AppColors.amber.withValues(alpha: 0.22), AppColors.amber.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
        // القاعدة
        Positioned(
          bottom: widget.height * 0.04,
          child: Container(
            width: charW * 1.15,
            height: charW * 0.26,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.all(Radius.elliptical(charW * 0.575, charW * 0.13)),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF6B4A33), Color(0xFF3A271B)],
              ),
              boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.18), blurRadius: 30)],
            ),
          ),
        ),
        Positioned(
          bottom: widget.height * 0.06,
          child: Semantics(
            label: 'شخصيتك. اضغطها تحتفل',
            button: true,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.mediumImpact();
                _celebrate();
              },
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Character(
                  key: ValueKey(_cheer),
                  avatar: widget.avatar,
                  width: charW,
                  pose: _cheer ? CharacterPose.cheering : CharacterPose.standing,
                  mood: _cheer ? CharacterMood.happy : CharacterMood.calm,
                ),
              ),
            ),
          ),
        ),
        if (widget.onRandom != null)
          PositionedDirectional(
            top: 8,
            end: 8,
            child: GlassIconButton(icon: Icons.casino_outlined, tooltip: 'عشوائي', onTap: widget.onRandom!),
          ),
      ]),
    );
  }
}

enum _Tab { skin, hair, color, outfit }

/// محرر الشخصية: تبويبات + خيارات بمعاينة حيّة.
class AvatarEditor extends StatefulWidget {
  const AvatarEditor({super.key, required this.avatar, required this.onChanged, this.level = 1});
  final Avatar avatar;
  final ValueChanged<Avatar> onChanged;

  /// مستوى المستخدم: بعض اللبس ينفتح بالمستوى.
  final int level;

  static Avatar random([math.Random? r]) {
    final rnd = r ?? math.Random();
    final g = Gender.values[rnd.nextInt(Gender.values.length)];
    final styles = Avatar.stylesFor(g);
    final outfits = Avatar.outfitsFor(g).where((i) => Avatar.outfits[i].level <= 1).toList();
    return Avatar(
      gender: g,
      skin: rnd.nextInt(Avatar.skinTones.length),
      hair: styles[rnd.nextInt(styles.length)].index,
      hairColor: rnd.nextInt(Avatar.hairColors.length),
      outfit: outfits[rnd.nextInt(outfits.length)],
      beard: g == Gender.boy && rnd.nextBool(),
    );
  }

  @override
  State<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends State<AvatarEditor> {
  _Tab _tab = _Tab.hair;

  static const _labels = {
    _Tab.skin: 'البشرة',
    _Tab.hair: 'الشعر',
    _Tab.color: 'اللون',
    _Tab.outfit: 'اللبس',
  };

  void _set(Avatar a) {
    HapticFeedback.selectionClick();
    widget.onChanged(a);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.avatar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Segmented(
          labels: [for (final g in Gender.values) g.label],
          index: a.gender.index,
          onChanged: (i) => _set(a.withGender(Gender.values[i])),
        ),
        const SizedBox(height: 12),
        _Segmented(
          labels: [for (final t in _Tab.values) _labels[t]!],
          index: _tab.index,
          onChanged: (i) => setState(() => _tab = _Tab.values[i]),
        ),
        const SizedBox(height: 18),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(anim),
              child: child,
            ),
          ),
          child: KeyedSubtree(key: ValueKey(_tab), child: _options(a)),
        ),
      ],
    );
  }

  Widget _options(Avatar a) {
    switch (_tab) {
      case _Tab.skin:
        return _Swatches(
          colors: Avatar.skinTones,
          selected: a.skin,
          onTap: (i) => _set(a.copyWith(skin: i)),
        );
      case _Tab.color:
        final covering = a.hairStyle.isCovering;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (covering)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                a.hairStyle == HairStyle.hijab ? 'لون الحجاب' : '${a.hairStyle.label} لونها ثابت، اللون يتغير للحواجب واللحية',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          _Swatches(
            colors: a.hairStyle == HairStyle.hijab ? CharacterPainter.hijabTones : Avatar.hairColors,
            selected: a.hairColor,
            onTap: (i) => _set(a.copyWith(hairColor: i)),
          ),
        ]);
      case _Tab.hair:
        final styles = Avatar.stylesFor(a.gender);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _OptionGrid(
            count: styles.length,
            selected: styles.indexOf(a.hairStyle),
            label: (i) => styles[i].label,
            preview: (i) => _HeadPreview(avatar: a.copyWith(hair: styles[i].index)),
            onTap: (i) => _set(a.copyWith(hair: styles[i].index)),
          ),
          if (a.isBoy)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Material(
                color: Colors.white.withValues(alpha: 0.04),
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppColors.outline),
                ),
                child: SwitchListTile(
                  value: a.beard,
                  onChanged: (v) => _set(a.copyWith(beard: v)),
                  title: const Text('دقن'),
                  secondary: const Icon(Icons.face_6_outlined),
                ),
              ),
            ),
        ]);
      case _Tab.outfit:
        final ids = Avatar.outfitsFor(a.gender);
        return _OptionGrid(
          count: ids.length,
          selected: ids.indexOf(a.outfit % Avatar.outfits.length).clamp(0, ids.length - 1),
          label: (i) => Avatar.outfits[ids[i]].label,
          preview: (i) => _BodyPreview(avatar: a.copyWith(outfit: ids[i])),
          lockedAt: (i) => Avatar.outfits[ids[i]].level > widget.level ? Avatar.outfits[ids[i]].level : null,
          onTap: (i) {
            final o = Avatar.outfits[ids[i]];
            if (o.level > widget.level) {
              HapticFeedback.heavyImpact();
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text('ينفتح في المستوى ${o.level} — كمّل تركيز 💪')),
              );
              return;
            }
            _set(a.copyWith(outfit: ids[i]));
          },
        );
    }
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outline),
      ),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / labels.length;
        final rtl = Directionality.of(context) == TextDirection.rtl;
        return Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            left: rtl ? c.maxWidth - w * (index + 1) : w * index,
            width: w,
            top: 0,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.amber,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.3), blurRadius: 12)],
              ),
            ),
          ),
          Row(children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == index,
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(i);
                    },
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: TextStyle(
                          fontFamily: appFont,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: i == index ? AppColors.onAmber : AppColors.textSecondary,
                        ),
                        child: Text(labels[i]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

class _Swatches extends StatelessWidget {
  const _Swatches({required this.colors, required this.selected, required this.onTap});
  final List<Color> colors;
  final int selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        for (var i = 0; i < colors.length; i++)
          Semantics(
            selected: i == selected % colors.length,
            button: true,
            label: 'لون ${i + 1}',
            child: Pressable(
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: i == selected % colors.length ? AppColors.amber : Colors.transparent,
                    width: 2.4,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-0.3, -0.4),
                      colors: [Color.lerp(colors[i], Colors.white, 0.18)!, colors[i]],
                    ),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 6, offset: const Offset(0, 2))],
                  ),
                  child: i == selected % colors.length
                      ? Icon(Icons.check_rounded,
                          size: 22,
                          color: colors[i].computeLuminance() > 0.45 ? Colors.black87 : Colors.white)
                      : null,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _OptionGrid extends StatelessWidget {
  const _OptionGrid({
    required this.count,
    required this.selected,
    required this.label,
    required this.preview,
    required this.onTap,
    this.lockedAt,
  });

  final int count;
  final int selected;
  final String Function(int) label;
  final Widget Function(int) preview;
  final ValueChanged<int> onTap;

  /// لو مقفول: المستوى اللي ينفتح فيه.
  final int? Function(int)? lockedAt;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.78,
      ),
      itemCount: count,
      itemBuilder: (_, i) {
        final sel = i == selected % count;
        final lock = lockedAt?.call(i);
        return Semantics(
          selected: sel,
          button: true,
          label: lock == null ? label(i) : '${label(i)}، مقفول لين المستوى $lock',
          child: Pressable(
            onTap: () => onTap(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: sel
                      ? [AppColors.amber.withValues(alpha: 0.28), AppColors.amber.withValues(alpha: 0.08)]
                      : [Colors.white.withValues(alpha: 0.06), Colors.white.withValues(alpha: 0.02)],
                ),
                border: Border.all(
                  color: sel ? AppColors.amber : AppColors.outline,
                  width: sel ? 1.8 : 1,
                ),
              ),
              child: Column(children: [
                Expanded(
                  child: Stack(fit: StackFit.expand, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Opacity(opacity: lock == null ? 1 : 0.35, child: preview(i)),
                    ),
                    if (lock != null)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text('🔒 $lock',
                              style: const TextStyle(
                                  fontFamily: appFont, fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Text(label(i),
                      style: TextStyle(
                        fontFamily: appFont,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: sel ? AppColors.text : AppColors.textSecondary,
                      )),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _HeadPreview extends StatelessWidget {
  const _HeadPreview({required this.avatar});
  final Avatar avatar;

  @override
  Widget build(BuildContext context) => CharacterPortrait(avatar: avatar, zoom: 2.2, alignY: -0.955);
}

class _BodyPreview extends StatelessWidget {
  const _BodyPreview({required this.avatar});
  final Avatar avatar;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => OverflowBox(
          maxWidth: c.maxWidth * 1.45,
          maxHeight: c.maxWidth * 1.45 * 1.5,
          alignment: const Alignment(0, -0.62),
          child: Character(avatar: avatar, width: c.maxWidth * 1.45, animate: false),
        ),
      );
}
