import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../features/avatar/avatar_model.dart';
import '../features/avatar/character_painter.dart';
import '../theme.dart';

/// خلفية دافئة فيها توهجات ناعمة.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: AppColors.bg),
      child: Stack(children: [
        Positioned(
          top: -160,
          right: -120,
          child: _Orb(color: AppColors.amber.withValues(alpha: 0.16), size: 420),
        ),
        Positioned(
          bottom: -200,
          left: -160,
          child: _Orb(color: const Color(0xFF8A3644).withValues(alpha: 0.18), size: 480),
        ),
        Positioned.fill(child: child),
      ]),
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
          ),
        ),
      );
}

/// كرت زجاجي (blur + حد خفيف).
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = AppRadius.card,
    this.blur = 22,
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blur;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                (tint ?? const Color(0xFF2A211C)).withValues(alpha: 0.78),
                (tint ?? const Color(0xFF1A1411)).withValues(alpha: 0.86),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// يكبر ويصغر بلطف لما تضغط عليه.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.haptic = true});
  final Widget child;
  final VoidCallback? onTap;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: () => setState(() => _down = false),
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTap: enabled
          ? () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: _down ? 0.965 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// الزر الرئيسي: عنبري متدرج مع توهج.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.loading = false,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final base = color ?? AppColors.amber;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: enabled ? 1 : 0.45,
          child: Container(
            height: 58,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.button),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.lerp(base, Colors.white, 0.22)!, base, Color.lerp(base, Colors.black, 0.08)!],
              ),
              boxShadow: [
                BoxShadow(color: base.withValues(alpha: 0.30), blurRadius: 30, spreadRadius: -8, offset: const Offset(0, 12)),
              ],
              border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 0.8),
            ),
            alignment: Alignment.center,
            child: loading
                ? const SizedBox(
                    width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.onAmber))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[Icon(icon, color: AppColors.onAmber, size: 21), const SizedBox(width: 8)],
                      Text(label,
                          style: const TextStyle(
                              fontFamily: appFont,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onAmber)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// زر ثانوي زجاجي.
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.onPressed, this.icon, this.height = 54});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Pressable(
        onTap: onPressed,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.button),
            color: Colors.white.withValues(alpha: 0.06),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, color: AppColors.text, size: 19), const SizedBox(width: 8)],
              Text(label,
                  style: const TextStyle(
                      fontFamily: appFont, fontSize: 15.5, fontWeight: FontWeight.w600, color: AppColors.text)),
            ],
          ),
        ),
      ),
    );
  }
}

/// زر تضغطه مطولًا عشان تأكد (للاستسلام): يمنع الضغط بالغلط.
class HoldToConfirmButton extends StatefulWidget {
  const HoldToConfirmButton({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.color = AppColors.fire,
    this.duration = const Duration(milliseconds: 1300),
  });

  final String label;
  final VoidCallback onConfirmed;
  final Color color;
  final Duration duration;

  @override
  State<HoldToConfirmButton> createState() => _HoldToConfirmButtonState();
}

class _HoldToConfirmButtonState extends State<HoldToConfirmButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        HapticFeedback.heavyImpact();
        widget.onConfirmed();
        _c.value = 0;
      }
    });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _start() {
    HapticFeedback.lightImpact();
    _c.forward();
  }

  void _cancel() {
    if (_c.status != AnimationStatus.completed) _c.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      onTap: widget.onConfirmed,
      child: GestureDetector(
        onTapDown: (_) => _start(),
        onTapUp: (_) => _cancel(),
        onTapCancel: _cancel,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Container(
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.button),
              color: widget.color.withValues(alpha: 0.10),
              border: Border.all(color: widget.color.withValues(alpha: 0.35)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.button),
              child: Stack(children: [
                // يتعبى من اليمين (RTL)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: _c.value,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          widget.color.withValues(alpha: 0.55),
                          widget.color.withValues(alpha: 0.85),
                        ]),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Text(
                    _c.value > 0 ? 'كمّل ضغط... 🔥' : widget.label,
                    style: TextStyle(
                      fontFamily: appFont,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color.lerp(widget.color, Colors.white, 0.35 + _c.value * 0.65),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// رأس الشخصية داخل دائرة (للبروفايل والقوائم).
class CharacterBust extends StatelessWidget {
  const CharacterBust({super.key, required this.avatar, this.size = 52, this.ring = true});
  final Avatar avatar;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(0, -0.3),
          colors: [Color(0xFF4A3628), Color(0xFF2A1E17)],
        ),
        border: ring ? Border.all(color: AppColors.amber.withValues(alpha: 0.55), width: 1.6) : null,
      ),
      child: ClipOval(child: CharacterPortrait(avatar: avatar)),
    );
  }
}

/// حبّة صغيرة فيها أيقونة ونص (عملات، دقائق...).
class InfoPill extends StatelessWidget {
  const InfoPill({super.key, required this.icon, required this.text, this.color = AppColors.amber});
  final String icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(icon, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          Text(text,
              style: const TextStyle(
                  fontFamily: appFont, fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.text)),
        ]),
      );
}

/// زر أيقونة دائري زجاجي.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({super.key, required this.icon, required this.onTap, this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final btn = Pressable(
      onTap: onTap,
      child: ClipOval(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.32),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Icon(icon, size: 20, color: AppColors.text),
          ),
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

/// ظهور ناعم (fade + slide) مع تأخير اختياري.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({super.key, required this.child, this.delay = Duration.zero, this.offset = 18});
  final Widget child;
  final Duration delay;
  final double offset;

  @override
  Widget build(BuildContext context) {
    final total = const Duration(milliseconds: 520) + delay;
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      builder: (_, v, child) {
        final t = Curves.easeOutCubic.transform(((v - start) / (1 - start)).clamp(0.0, 1.0));
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, (1 - t) * offset), child: child),
        );
      },
      child: child,
    );
  }
}

/// ورقة سفلية زجاجية.
Future<T?> showGlassSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: GlassCard(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
                ),
                child,
              ]),
            ),
          ),
        ),
      ),
    );

