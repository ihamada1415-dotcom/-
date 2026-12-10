import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'avatar_model.dart';

enum CharacterPose { sitting, standing, walking, cheering }

enum CharacterMood { calm, focused, happy, sad }

/// يرسم الشخصية بالفيكتور على إحداثيات 100×150 بنسب جسم شبه واقعية
/// (الراس تقريبًا خُمس الطول)، وتتكبر بأي حجم بدون ما تتبكسل.
///
/// الإضاءة: ضوء دافي من فوق يسار (لمبات المكتبة)، وحافة ضوء باردة من ورا
/// (القمر من النافذة).
///
/// [time] بالثواني: يحرّك الرمش والتنفس والمشي وقلب الصفحات.
class CharacterPainter extends CustomPainter {
  CharacterPainter({
    required this.avatar,
    this.pose = CharacterPose.standing,
    this.mood = CharacterMood.calm,
    this.time = 0,
    this.seed = 0,
    this.clipBottom,
  });

  final Avatar avatar;
  final CharacterPose pose;
  final CharacterMood mood;
  final double time;

  /// يخلي كل شخصية ترمش وتقلب الصفحة بوقت مختلف، ويحدد هل تقرأ كتاب أو تشتغل على لابتوب.
  final int seed;

  /// بوحدات الرسام: الجسم ما ينرسم تحت هذا الخط (طرف الطاولة البعيد).
  /// الكتاب واللابتوب واليدين يتعدونه لأنهم على الطاولة.
  final double? clipBottom;

  static const aspect = 150 / 100;

  /// وين يقطع طرف الطاولة الشخصية الجالسة (بوحدات الرسام).
  static const tableLine = 104.0;

  /// ألوان الحجاب.
  static const hijabTones = <Color>[
    Color(0xFF2B2830), Color(0xFF6E5246), Color(0xFFA9774F), Color(0xFFD9C6AA),
    Color(0xFF7E3F4B), Color(0xFF34507C), Color(0xFF5F7A5C), Color(0xFFAE9CC6),
  ];

  /// ألوان الكاب.
  static const capTones = <Color>[
    Color(0xFF22252B), Color(0xFF8A2F2F), Color(0xFF2F4C7A), Color(0xFFE9E4D8),
    Color(0xFF3E5E45), Color(0xFF4A5A73), Color(0xFF5A3E73), Color(0xFF7D7F86),
  ];

  static const _irisTones = <Color>[
    Color(0xFF3A2416), Color(0xFF55361C), Color(0xFF2A1C13), Color(0xFF6B4A2A), Color(0xFF4E5A3A),
  ];

  // ── ألوان ──
  static Color _shade(Color c, double amount) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  static const _rimColor = Color(0xFFBFD3FF);
  static const _ink = Color(0xFF231915);

  Color get _skin => avatar.skinColor;
  Color get _skinShadow => _mix(_shade(_skin, -0.13), const Color(0xFF7A2E3A), 0.12);
  Color get _skinLight => _mix(_skin, const Color(0xFFFFF1DF), 0.35);
  Color get _hair => avatar.hairColorValue;
  Outfit get _outfit => avatar.outfitValue;
  Color get _cloth => _outfit.color;
  HairStyle get _style => avatar.hairStyle;
  bool get _seated => pose == CharacterPose.sitting;
  bool get _laptop => _seated && seed % 4 == 3;
  bool get _softFeatures =>
      _style == HairStyle.long || _style == HairStyle.bun || _style == HairStyle.hijab || _style == HairStyle.curly;

  double get _offset => seed * 1.37;
  bool get _blinking => (time + _offset + 2.0) % 4.6 < 0.13;
  double get _breath => math.sin((time + _offset) * 1.9) * 0.45;
  double get _walk => math.sin(time * 9.0);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 150);

    final bob = pose == CharacterPose.walking ? -_walk.abs() * 1.8 : 0.0;
    canvas.translate(0, bob);

    // الجسم (يتقص عند الطاولة)
    canvas.save();
    final cut = clipBottom ?? (_seated ? tableLine : null);
    if (cut != null) canvas.clipRect(Rect.fromLTRB(-60, -60, 160, cut - bob));

    _backLayer(canvas);
    if (!_seated) _legs(canvas);
    _neck(canvas);
    canvas.save();
    canvas.translate(0, _seated ? _breath * 0.5 : 0);
    _torso(canvas);
    if (pose == CharacterPose.standing || pose == CharacterPose.walking) _armsDown(canvas);
    if (_seated) _upperArmsSeated(canvas);
    canvas.restore();
    _ears(canvas);
    _head(canvas);
    _frontCover(canvas);
    if (pose == CharacterPose.cheering) _armsUp(canvas);
    canvas.restore();

    // اللي بيده (فوق الطاولة)
    if (_seated) {
      if (_laptop) {
        _laptopProp(canvas);
      } else {
        _book(canvas);
      }
    }

    canvas.restore();
  }

  // ═══════════════ أدوات رسم ═══════════════

  /// طرف (يد/رجل) مدوّر من [a] إلى [b] بعرض يتغير، مظلّل بالعرض.
  Path _limb(Offset a, Offset b, double wa, double wb) {
    final d = b - a;
    final len = d.distance;
    if (len == 0) return Path()..addOval(Rect.fromCircle(center: a, radius: wa / 2));
    final n = Offset(-d.dy / len, d.dx / len);
    return Path()
      ..moveTo(a.dx + n.dx * wa / 2, a.dy + n.dy * wa / 2)
      ..lineTo(b.dx + n.dx * wb / 2, b.dy + n.dy * wb / 2)
      ..arcToPoint(Offset(b.dx - n.dx * wb / 2, b.dy - n.dy * wb / 2), radius: Radius.circular(wb / 2), clockwise: false)
      ..lineTo(a.dx - n.dx * wa / 2, a.dy - n.dy * wa / 2)
      ..arcToPoint(Offset(a.dx + n.dx * wa / 2, a.dy + n.dy * wa / 2), radius: Radius.circular(wa / 2), clockwise: false)
      ..close();
  }

  /// ظل بالعرض: الجهة اليسرى منوّرة واليمنى أغمق.
  Paint _roundShade(Color base, Rect r, {double light = 0.07, double dark = -0.10}) => Paint()
    ..shader = ui.Gradient.linear(
      r.centerLeft,
      r.centerRight,
      [_shade(base, light), base, base, _shade(base, dark)],
      const [0, 0.35, 0.6, 1],
    );

  Paint _vertical(Color top, Color bottom, Rect r) => Paint()
    ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [top, bottom]);

  /// حافة ضوء باردة على الجهة العلوية من الشكل (القمر من ورا).
  void _rim(Canvas canvas, Path shape, {double dy = 1.1, double dx = 0.5, double alpha = 0.45}) {
    final edge = Path.combine(PathOperation.difference, shape, shape.shift(Offset(dx, dy)));
    canvas.drawPath(
        edge,
        Paint()
          ..color = _rimColor.withValues(alpha: alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.35));
  }

  /// ظل ناعم يرميه [shape] على اللي تحته، داخل [clip].
  void _castShadow(Canvas canvas, Path clip, Path shape, Offset by, {double alpha = 0.28, double blur = 1.4}) {
    canvas.save();
    canvas.clipPath(clip);
    canvas.drawPath(
        shape.shift(by),
        Paint()
          ..color = const Color(0xFF1A0E0A).withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
    canvas.restore();
  }

  void _stroke(Canvas canvas, Path p, Color c, double w) => canvas.drawPath(
      p,
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);

  // ═══════════════ أشكال ثابتة ═══════════════

  static final Path _facePath = Path()
    ..moveTo(50, 8.6)
    ..cubicTo(57.8, 8.6, 63.5, 13.9, 63.5, 21.6)
    ..cubicTo(63.5, 28.6, 62.5, 33.6, 59.2, 37.6)
    ..cubicTo(56.4, 40.6, 53.2, 41.9, 50, 41.9)
    ..cubicTo(46.8, 41.9, 43.6, 40.6, 40.8, 37.6)
    ..cubicTo(37.5, 33.6, 36.5, 28.6, 36.5, 21.6)
    ..cubicTo(36.5, 13.9, 42.2, 8.6, 50, 8.6)
    ..close();

  static final Path _neckPath = Path()
    ..moveTo(44.4, 33)
    ..lineTo(55.6, 33)
    ..cubicTo(55.4, 39, 55.8, 44, 57.2, 48.5)
    ..lineTo(42.8, 48.5)
    ..cubicTo(44.2, 44, 44.6, 39, 44.4, 33)
    ..close();

  static final Path _torsoPath = Path()
    ..moveTo(43.6, 46.6)
    ..quadraticBezierTo(50, 51.4, 56.4, 46.6)
    ..cubicTo(61.6, 47.6, 67.8, 48.8, 71.0, 52.0)
    ..cubicTo(73.4, 54.4, 73.2, 58.6, 70.0, 62.6)
    ..cubicTo(68.8, 72, 67.8, 84, 67.6, 92)
    ..lineTo(68.4, 101.5)
    ..lineTo(31.6, 101.5)
    ..lineTo(32.4, 92)
    ..cubicTo(32.2, 84, 31.2, 72, 30.0, 62.6)
    ..cubicTo(26.8, 58.6, 26.6, 54.4, 29.0, 52.0)
    ..cubicTo(32.2, 48.8, 38.4, 47.6, 43.6, 46.6)
    ..close();

  // ═══════════════ الطبقة الخلفية ═══════════════
  void _backLayer(Canvas canvas) {
    switch (_style) {
      case HairStyle.long:
        final p = Path()
          ..moveTo(50, 7)
          ..cubicTo(63.5, 7, 68.6, 16, 67.6, 30)
          ..cubicTo(67.2, 46, 70.6, 62, 72.2, 77)
          ..quadraticBezierTo(61, 81, 50, 79.5)
          ..quadraticBezierTo(39, 81, 27.8, 77)
          ..cubicTo(29.4, 62, 32.8, 46, 32.4, 30)
          ..cubicTo(31.4, 16, 36.5, 7, 50, 7)
          ..close();
        canvas.drawPath(p, _vertical(_shade(_hair, -0.04), _shade(_hair, -0.12), const Rect.fromLTWH(27, 7, 46, 74)));
      case HairStyle.curly:
        final p = Path()..addOval(const Rect.fromLTWH(31, 5, 38, 44));
        canvas.drawPath(p, Paint()..color = _shade(_hair, -0.10));
      default:
        break;
    }
    if (_outfit.kind == OutfitKind.hoodie) {
      // الكبوس متكوّم ورا الرقبة
      final hood = Path()
        ..moveTo(35, 50)
        ..cubicTo(34, 42, 40, 38.5, 50, 38.5)
        ..cubicTo(60, 38.5, 66, 42, 65, 50)
        ..close();
      canvas.drawPath(hood, _vertical(_shade(_cloth, -0.06), _shade(_cloth, -0.18), hood.getBounds()));
      _rim(canvas, hood, alpha: 0.3);
    }
  }

  // ═══════════════ الرجلين ═══════════════
  void _legs(Canvas canvas) {
    final walking = pose == CharacterPose.walking;
    final w = walking ? _walk : 0.0;
    final pants = _outfit.long
        ? _shade(_cloth, -0.06)
        : (_outfit.kind == OutfitKind.jacket ? const Color(0xFF3A3F48) : const Color(0xFF2C3446));
    final shoe = _outfit.long ? const Color(0xFF3B2A20) : const Color(0xFFEDE9E2);

    void leg(double hipX, double lift, double sway) {
      final hip = Offset(hipX, 99);
      final knee = Offset(hipX + sway * 0.5, 121 - lift * 0.4);
      final ankle = Offset(hipX + sway, 141 - lift);
      final thigh = _limb(hip, knee, 11.5, 9.4);
      final shin = _limb(knee, ankle, 9.4, 7.6);
      final r = Rect.fromLTRB(hipX - 6, 98, hipX + 6, 143);
      canvas.drawPath(thigh, _roundShade(pants, r));
      canvas.drawPath(shin, _roundShade(_shade(pants, -0.02), r));
      // طية الركبة
      _stroke(canvas, Path()..moveTo(knee.dx - 2.4, knee.dy - 0.6)..quadraticBezierTo(knee.dx, knee.dy + 0.8, knee.dx + 2.2, knee.dy - 0.4),
          Colors.black.withValues(alpha: 0.18), 0.6);
      // الجزمة
      final s = Path()
        ..moveTo(ankle.dx - 4.4, ankle.dy - 1)
        ..cubicTo(ankle.dx - 5.6, ankle.dy + 3.4, ankle.dx - 4.6, ankle.dy + 5.6, ankle.dx, ankle.dy + 5.8)
        ..cubicTo(ankle.dx + 4.6, ankle.dy + 5.6, ankle.dx + 5.6, ankle.dy + 3.4, ankle.dx + 4.4, ankle.dy - 1)
        ..close();
      canvas.drawPath(s, _roundShade(shoe, s.getBounds(), light: 0.04, dark: -0.14));
      canvas.drawRect(Rect.fromLTRB(ankle.dx - 5, ankle.dy + 4.3, ankle.dx + 5, ankle.dy + 5.8),
          Paint()..color = _shade(shoe, -0.22));
    }

    leg(44, math.max(0, w) * 4.2, w * 1.2);
    leg(56, math.max(0, -w) * 4.2, w * 1.2);

    if (_outfit.long) {
      final hem = 143.0 - (walking ? w.abs() * 1.6 : 0);
      final sway = walking ? w * 1.4 : 0.0;
      final robe = Path()
        ..moveTo(32, 100)
        ..lineTo(68, 100)
        ..cubicTo(69.5, 116, 71 + sway, 130, 72.5 + sway, hem)
        ..quadraticBezierTo(50 + sway, hem + 2.6, 27.5 + sway, hem)
        ..cubicTo(29 + sway, 130, 30.5, 116, 32, 100)
        ..close();
      canvas.drawPath(robe, _roundShade(_cloth, robe.getBounds()));
      // طيات طويلة
      final fold = Colors.black.withValues(alpha: _outfit.kind == OutfitKind.abaya ? 0.35 : 0.08);
      for (final x in const [40.0, 50.0, 60.0]) {
        _stroke(canvas, Path()..moveTo(x, 104)..quadraticBezierTo(x + 1 + sway * 0.4, 124, x + (x - 50) * 0.18 + sway, hem - 1), fold, 0.6);
      }
      if (_outfit.kind == OutfitKind.abaya) {
        _stroke(canvas, Path()..moveTo(50, 100)..lineTo(50 + sway, hem + 1.5), const Color(0xFFB8975A).withValues(alpha: 0.7), 0.5);
      }
    }
  }

  // ═══════════════ الرقبة والجسم ═══════════════
  void _neck(Canvas canvas) {
    if (_style == HairStyle.hijab) return;
    final p = _neckPath;
    canvas.drawPath(p, _roundShade(_shade(_skin, -0.05), p.getBounds(), light: 0.02, dark: -0.08));
    // ظل الذقن
    canvas.save();
    canvas.clipPath(p);
    canvas.drawOval(const Rect.fromLTWH(41, 30, 18, 12.5),
        Paint()
          ..color = _skinShadow.withValues(alpha: 0.7)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6));
    canvas.restore();
  }

  void _torso(Canvas canvas) {
    final path = _torsoPath;
    final b = path.getBounds();
    canvas.drawPath(path, _roundShade(_cloth, b, light: 0.06, dark: -0.12));
    canvas.save();
    canvas.clipPath(path);
    // ضوء من فوق، وظل تحت الصدر
    canvas.drawRect(
        b,
        Paint()
          ..shader = ui.Gradient.linear(b.topCenter, b.bottomCenter, [
            Colors.white.withValues(alpha: 0.07),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.16),
          ], const [0, 0.35, 1]));
    _outfitDetails(canvas);
    // طيات تحت الإبط
    final fold = Colors.black.withValues(alpha: 0.13);
    _stroke(canvas, Path()..moveTo(33, 64)..quadraticBezierTo(37, 70, 36, 78), fold, 0.8);
    _stroke(canvas, Path()..moveTo(67, 64)..quadraticBezierTo(63, 70, 64, 78), fold, 0.8);
    canvas.restore();
    _rim(canvas, path, alpha: 0.32);
  }

  void _outfitDetails(Canvas canvas) {
    final dark = _shade(_cloth, -0.14);
    final light = _shade(_cloth, 0.10);
    switch (_outfit.kind) {
      case OutfitKind.tee:
        // ياقة مضلّعة
        _stroke(canvas, Path()..moveTo(43.4, 46.9)..quadraticBezierTo(50, 52.2, 56.6, 46.9), dark, 1.6);
        _stroke(canvas, Path()..moveTo(43.4, 46.9)..quadraticBezierTo(50, 51.6, 56.6, 46.9), light.withValues(alpha: 0.5), 0.4);
        _stroke(canvas, Path()..moveTo(40, 84)..quadraticBezierTo(50, 86.5, 60, 84), Colors.black.withValues(alpha: 0.07), 0.8);
      case OutfitKind.hoodie:
        // حبال + جيب كنغر + حافة مضلّعة
        final cord = _shade(_cloth, 0.30);
        _stroke(canvas, Path()..moveTo(46.2, 50)..quadraticBezierTo(45.4, 57, 45.8, 64), cord, 0.9);
        _stroke(canvas, Path()..moveTo(53.8, 50)..quadraticBezierTo(54.6, 57, 54.2, 64), cord, 0.9);
        for (final x in const [45.8, 54.2]) {
          canvas.drawRRect(RRect.fromLTRBR(x - 0.9, 63.6, x + 0.9, 66.4, const Radius.circular(0.6)),
              Paint()..color = const Color(0xFFD8D2C6));
        }
        final pocket = Path()
          ..moveTo(37, 86)
          ..lineTo(63, 86)
          ..lineTo(65.5, 97)
          ..lineTo(34.5, 97)
          ..close();
        canvas.drawPath(pocket, Paint()..color = _shade(_cloth, -0.03));
        _stroke(canvas, pocket, dark.withValues(alpha: 0.6), 0.5);
        _stroke(canvas, Path()..moveTo(37, 86.4)..lineTo(63, 86.4), light.withValues(alpha: 0.5), 0.4);
        canvas.drawRect(const Rect.fromLTRB(30, 97.5, 70, 101.5), Paint()..color = dark);
      case OutfitKind.sweater:
        // ياقة قميص + حبكة تريكو
        for (var x = 36.0; x <= 64; x += 2.2) {
          _stroke(canvas, Path()..moveTo(x, 56)..lineTo(x, 96), Colors.black.withValues(alpha: 0.05), 0.5);
        }
        final collar = const Color(0xFFF3EFE6);
        canvas.drawPath(Path()..moveTo(43.4, 46.4)..lineTo(50, 53.4)..lineTo(44.2, 55.2)..lineTo(41.2, 48.2)..close(), Paint()..color = collar);
        canvas.drawPath(Path()..moveTo(56.6, 46.4)..lineTo(50, 53.4)..lineTo(55.8, 55.2)..lineTo(58.8, 48.2)..close(), Paint()..color = _shade(collar, -0.06));
        _stroke(canvas, Path()..moveTo(43.4, 46.6)..quadraticBezierTo(50, 51.8, 56.6, 46.6), dark, 1.4);
        canvas.drawRect(const Rect.fromLTRB(30, 96, 70, 101.5), Paint()..color = dark);
        for (var x = 31.0; x <= 69; x += 1.4) {
          _stroke(canvas, Path()..moveTo(x, 96.4)..lineTo(x, 101.2), Colors.black.withValues(alpha: 0.12), 0.4);
        }
      case OutfitKind.thobe:
        final collar = Path()
          ..moveTo(43.2, 46.2)
          ..quadraticBezierTo(50, 49.6, 56.8, 46.2)
          ..lineTo(56.8, 43.6)
          ..quadraticBezierTo(50, 46.8, 43.2, 43.6)
          ..close();
        canvas.drawPath(collar, Paint()..color = _shade(_cloth, -0.02));
        _stroke(canvas, collar, Colors.black.withValues(alpha: 0.12), 0.4);
        _stroke(canvas, Path()..moveTo(50, 48.4)..lineTo(50, 72), Colors.black.withValues(alpha: 0.12), 0.5);
        for (final y in const [53.0, 58.5, 64.0]) {
          canvas.drawCircle(Offset(50.9, y), 0.75, Paint()..color = const Color(0xFFBDB5A6));
        }
        _stroke(canvas, Path()..moveTo(40, 70)..quadraticBezierTo(42, 84, 40, 100), Colors.black.withValues(alpha: 0.05), 0.8);
        _stroke(canvas, Path()..moveTo(60, 70)..quadraticBezierTo(58, 84, 60, 100), Colors.black.withValues(alpha: 0.05), 0.8);
      case OutfitKind.abaya:
        _stroke(canvas, Path()..moveTo(50, 50)..lineTo(50, 102), const Color(0xFFB8975A).withValues(alpha: 0.55), 0.5);
        _stroke(canvas, Path()..moveTo(43.6, 47)..quadraticBezierTo(50, 51.4, 56.4, 47), const Color(0xFFB8975A).withValues(alpha: 0.45), 0.5);
        // لمعة القماش
        canvas.drawPath(
            Path()..moveTo(36, 56)..quadraticBezierTo(40, 76, 37, 98),
            Paint()
              ..color = Colors.white.withValues(alpha: 0.08)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.6
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1));
      case OutfitKind.jacket:
        // تيشيرت أبيض تحت + ياقة + سحاب + جيوب
        final tee = Path()
          ..moveTo(43.6, 46.6)
          ..quadraticBezierTo(50, 51.4, 56.4, 46.6)
          ..lineTo(55, 102)
          ..lineTo(45, 102)
          ..close();
        canvas.drawPath(tee, _vertical(const Color(0xFFF1EDE6), const Color(0xFFD9D3C9), tee.getBounds()));
        for (final side in const [-1.0, 1.0]) {
          final lapel = Path()
            ..moveTo(50 + side * 6.6, 46.4)
            ..quadraticBezierTo(50 + side * 11, 49, 50 + side * 13.6, 50)
            ..lineTo(50 + side * 7.4, 66)
            ..lineTo(50 + side * 5.2, 66)
            ..close();
          canvas.drawPath(lapel, Paint()..color = side < 0 ? light : _shade(_cloth, 0.02));
          _stroke(canvas, Path()..moveTo(50 + side * 5.2, 66)..lineTo(50 + side * 5.4, 102), dark, 0.7);
          canvas.drawRRect(
              RRect.fromLTRBR(50 + side * 9 - 4, 84, 50 + side * 9 + 4, 85.2, const Radius.circular(0.5)), Paint()..color = dark);
        }
    }
  }

  // ═══════════════ اليدين ═══════════════
  Color get _sleeve => _outfit.kind == OutfitKind.abaya ? _cloth : _shade(_cloth, -0.03);

  /// يرسم ذراع من الكتف للكوع للرسغ. التيشيرت يبيّن الجلد من نص العضد.
  void _arm(Canvas canvas, Offset shoulder, Offset elbow, Offset wrist) {
    final upper = _limb(shoulder, elbow, 9.6, 8.2);
    final fore = _limb(elbow, wrist, 8.2, 6.6);
    final r = Rect.fromPoints(shoulder, wrist).inflate(6);
    if (_outfit.kind == OutfitKind.tee) {
      final skinPaint = _roundShade(_skin, r, light: 0.04, dark: -0.08);
      canvas.drawPath(fore, skinPaint);
      canvas.drawPath(upper, skinPaint);
      // الكم القصير
      final sleeveEnd = Offset.lerp(shoulder, elbow, 0.55)!;
      final sleeve = _limb(shoulder, sleeveEnd, 10.4, 9.6);
      canvas.drawPath(sleeve, _roundShade(_sleeve, r));
      _rim(canvas, sleeve, alpha: 0.28);
    } else {
      final wide = _outfit.kind == OutfitKind.abaya ? 1.18 : 1.0;
      final upperC = _limb(shoulder, elbow, 9.6 * wide, 8.4 * wide);
      final foreC = _limb(elbow, wrist, 8.4 * wide, 7.4 * wide);
      canvas.drawPath(foreC, _roundShade(_shade(_sleeve, -0.03), r));
      canvas.drawPath(upperC, _roundShade(_sleeve, r));
      _stroke(canvas, Path()..moveTo(elbow.dx - 2.4, elbow.dy - 1)..quadraticBezierTo(elbow.dx, elbow.dy + 0.4, elbow.dx + 2.4, elbow.dy - 1),
          Colors.black.withValues(alpha: 0.2), 0.6);
      // الكفة
      final cuffA = Offset.lerp(elbow, wrist, 0.82)!;
      final cuff = _limb(cuffA, wrist, 7.8 * wide, 7.4 * wide);
      final cuffColor = switch (_outfit.kind) {
        OutfitKind.thobe => _shade(_cloth, -0.04),
        OutfitKind.jacket => _shade(_cloth, -0.08),
        _ => _shade(_sleeve, -0.10),
      };
      canvas.drawPath(cuff, Paint()..color = cuffColor);
      _rim(canvas, upperC, alpha: 0.28);
    }
  }

  /// كف من الخلف: [angle] اتجاه الأصابع (0 = تحت).
  void _hand(Canvas canvas, Offset wrist, double angle, {double mirror = 1}) {
    canvas.save();
    canvas.translate(wrist.dx, wrist.dy);
    canvas.rotate(angle);
    canvas.scale(mirror, 1);
    final palm = Path()
      ..moveTo(-2.9, 0)
      ..cubicTo(-3.4, 2.6, -3.3, 5.4, -2.4, 7.4)
      ..quadraticBezierTo(0, 8.8, 2.4, 7.2)
      ..cubicTo(3.2, 5.2, 3.3, 2.4, 2.8, 0)
      ..close();
    final thumb = Path()
      ..moveTo(2.4, 1.2)
      ..quadraticBezierTo(5.0, 2.6, 4.4, 5.2)
      ..quadraticBezierTo(3.4, 5.6, 2.6, 4.2)
      ..close();
    final paint = _roundShade(_skin, const Rect.fromLTRB(-3.5, 0, 5, 9), light: 0.05, dark: -0.08);
    canvas.drawPath(thumb, paint);
    canvas.drawPath(palm, paint);
    final crease = _skinShadow.withValues(alpha: 0.55);
    for (final x in const [-1.2, 0.3, 1.6]) {
      _stroke(canvas, Path()..moveTo(x, 4.8)..lineTo(x * 1.05, 7.6), crease, 0.35);
    }
    // أظافر خفيفة
    canvas.restore();
  }

  void _armsDown(Canvas canvas) {
    final swing = pose == CharacterPose.walking ? -_walk * 3.2 : 0.0;
    final ls = const Offset(30.6, 55.4), rs = const Offset(69.4, 55.4);
    final le = Offset(28.4 + swing * 0.3, 77), re = Offset(71.6 - swing * 0.3, 77);
    final lw = Offset(29.6 + swing, 95.5), rw = Offset(70.4 - swing, 95.5);
    _arm(canvas, ls, le, lw);
    _arm(canvas, rs, re, rw);
    _hand(canvas, lw, swing * 0.02);
    _hand(canvas, rw, -swing * 0.02, mirror: -1);
  }

  void _armsUp(Canvas canvas) {
    final wave = math.sin(time * 10) * 2.2;
    _arm(canvas, const Offset(30.6, 55.4), Offset(22.5, 40 + wave), Offset(19.5 - wave * 0.4, 23.5));
    _arm(canvas, const Offset(69.4, 55.4), Offset(77.5, 40 - wave), Offset(80.5 + wave * 0.4, 23.5));
    _hand(canvas, Offset(19.5 - wave * 0.4, 23.5), math.pi + 0.15);
    _hand(canvas, Offset(80.5 + wave * 0.4, 23.5), math.pi - 0.15, mirror: -1);
  }

  /// العضد للجالس (الساعد يترسم مع الكتاب عشان يكون فوق الطاولة).
  void _upperArmsSeated(Canvas canvas) {
    for (final side in const [-1.0, 1.0]) {
      final shoulder = Offset(50 + side * 19.4, 55.6);
      final elbow = Offset(50 + side * 22.4, 79);
      final upper = _limb(shoulder, elbow, 9.6, 8.4);
      final r = upper.getBounds();
      if (_outfit.kind == OutfitKind.tee) {
        canvas.drawPath(upper, _roundShade(_skin, r, light: 0.04, dark: -0.08));
        final sleeve = _limb(shoulder, Offset.lerp(shoulder, elbow, 0.55)!, 10.4, 9.6);
        canvas.drawPath(sleeve, _roundShade(_sleeve, r));
        _rim(canvas, sleeve, alpha: 0.28);
      } else {
        final wide = _outfit.kind == OutfitKind.abaya ? 1.18 : 1.0;
        final u = _limb(shoulder, elbow, 9.6 * wide, 8.4 * wide);
        canvas.drawPath(u, _roundShade(_sleeve, r));
        _rim(canvas, u, alpha: 0.28);
      }
    }
  }

  /// الساعد من الكوع لليد (فوق الطاولة).
  void _forearm(Canvas canvas, Offset elbow, Offset wrist) {
    final r = Rect.fromPoints(elbow, wrist).inflate(5);
    if (_outfit.kind == OutfitKind.tee) {
      canvas.drawPath(_limb(elbow, wrist, 8.0, 6.6), _roundShade(_skin, r, light: 0.04, dark: -0.08));
      return;
    }
    final wide = _outfit.kind == OutfitKind.abaya ? 1.18 : 1.0;
    canvas.drawPath(_limb(elbow, wrist, 8.4 * wide, 7.4 * wide), _roundShade(_shade(_sleeve, -0.03), r));
    final cuffA = Offset.lerp(elbow, wrist, 0.8)!;
    canvas.drawPath(_limb(cuffA, wrist, 7.8 * wide, 7.4 * wide), Paint()..color = _shade(_sleeve, -0.10));
  }

  // ═══════════════ الراس ═══════════════
  void _ears(Canvas canvas) {
    if (_style.isCovering || _style == HairStyle.long) return;
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(50 + side * 13.6, 25.6);
      canvas.scale(side, 1);
      final ear = Path()
        ..moveTo(0, -3.6)
        ..cubicTo(2.6, -5.2, 4.4, -2.8, 3.8, 0.6)
        ..cubicTo(3.4, 3.4, 1.8, 5.2, 0, 4.6)
        ..close();
      canvas.drawPath(ear, Paint()..color = side < 0 ? _skin : _shade(_skin, -0.04));
      _stroke(canvas, Path()..moveTo(0.8, -2.2)..cubicTo(2.6, -2.8, 3.0, 0, 2.0, 2.2), _skinShadow.withValues(alpha: 0.7), 0.6);
      canvas.restore();
    }
  }

  void _head(Canvas canvas) {
    final face = _facePath;
    canvas.drawPath(
        face,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.35),
            radius: 0.95,
            colors: [_skinLight, _skin, _shade(_skin, -0.06)],
            stops: const [0, 0.5, 1],
          ).createShader(face.getBounds()));

    canvas.save();
    canvas.clipPath(face);
    final b = face.getBounds();
    // ظل الخد الأيمن والفك
    canvas.drawRect(
        b,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(52, 0), const Offset(64, 0), [
            Colors.transparent,
            _skinShadow.withValues(alpha: 0.35),
          ]));
    canvas.drawRect(
        b,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, 33), const Offset(0, 42), [
            Colors.transparent,
            _skinShadow.withValues(alpha: 0.25),
          ]));
    // تجويف العيون
    for (final x in const [44.2, 55.8]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 24.2), width: 9.5, height: 5.6),
          Paint()
            ..color = _skinShadow.withValues(alpha: 0.22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));
    }
    // خدود
    for (final x in const [41.4, 58.6]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 31.2), width: 7.5, height: 4.4),
          Paint()
            ..color = const Color(0xFFE0706A).withValues(alpha: mood == CharacterMood.happy ? 0.26 : 0.16)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4));
    }
    // لمعة الجبهة
    canvas.drawOval(const Rect.fromLTWH(42, 11.5, 10, 5),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6));
    canvas.restore();

    _face(canvas);
    _rim(canvas, face, dx: -0.6, dy: 0.9, alpha: 0.22);
  }

  // ═══════════════ ملامح الوجه ═══════════════
  double get _gazeY => _seated && !_laptop ? 0.55 : 0.0;

  void _face(Canvas canvas) {
    final sad = mood == CharacterMood.sad;
    final happy = mood == CharacterMood.happy;

    // الحواجب
    final browColor = _style.isCovering
        ? _mix(const Color(0xFF2B1D16), _skin, 0.15)
        : _mix(_shade(_hair, -0.06), _skin, 0.12);
    for (final side in const [-1.0, 1.0]) {
      final innerLift = sad ? -1.5 : (mood == CharacterMood.focused ? 0.45 : 0.0);
      final thick = _softFeatures ? 0.8 : 1.15;
      final ix = 50 + side * 2.6, ox = 50 + side * 10.2, px = 50 + side * 6.8;
      final iy = 21.2 + innerLift, oy = 21.5 + (sad ? 0.5 : 0), py = 19.6 + (sad ? -0.3 : 0);
      final brow = Path()
        ..moveTo(ix, iy - thick * 0.55)
        ..quadraticBezierTo(px - side * 1.5, py - thick * 0.5, ox, oy)
        ..quadraticBezierTo(px - side * 1.2, py + thick * 0.55, ix, iy + thick * 0.6)
        ..close();
      canvas.drawPath(brow, Paint()..color = browColor);
    }

    // العيون
    for (final side in const [-1.0, 1.0]) {
      _eye(canvas, 50 + side * 5.8, 25.4, side, happy: happy, sad: sad);
    }

    // الأنف
    canvas.drawPath(
        Path()
          ..moveTo(51.4, 24.6)
          ..quadraticBezierTo(52.4, 28.4, 52.4, 30.8),
        Paint()
          ..color = _skinShadow.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.7));
    canvas.drawOval(const Rect.fromLTWH(48.2, 32.0, 4.4, 1.5),
        Paint()
          ..color = _skinShadow.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6));
    canvas.drawCircle(const Offset(49.6, 30.2), 1.3,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6));
    _stroke(canvas, Path()..moveTo(47.9, 31.3)..quadraticBezierTo(48.6, 32.6, 50, 32.5)..quadraticBezierTo(51.4, 32.6, 52.1, 31.3),
        _skinShadow.withValues(alpha: 0.85), 0.5);
    for (final x in const [48.8, 51.2]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 31.9), width: 1.2, height: 0.6),
          Paint()..color = _mix(_skinShadow, _ink, 0.3).withValues(alpha: 0.55));
    }

    _mouth(canvas);
  }

  void _eye(Canvas canvas, double x, double y, double side, {required bool happy, required bool sad}) {
    final lashColor = _mix(_ink, _skin, 0.08);
    final droop = sad ? 0.5 : 0.0;

    if (_blinking || happy) {
      // عين مغمضة أو مبتسمة
      final curve = happy ? -1.4 : 0.9;
      final p = Path()
        ..moveTo(x - 3.1, y + 0.2)
        ..quadraticBezierTo(x, y + curve, x + 3.1, y + 0.2);
      _stroke(canvas, p, lashColor, 0.75);
      if (happy) {
        _stroke(canvas, Path()..moveTo(x - 2.4, y + 1.8)..quadraticBezierTo(x, y + 1.2, x + 2.4, y + 1.8),
            _skinShadow.withValues(alpha: 0.5), 0.4);
      }
      return;
    }

    final outerX = x + side * 3.2, innerX = x - side * 3.0;
    final outerY = y + 0.1 + droop, innerY = y + 0.3;
    final upper = Path()
      ..moveTo(innerX, innerY)
      ..cubicTo(x - side * 1.6, y - 2.5, x + side * 1.4, y - 2.6 + droop * 0.5, outerX, outerY);
    final eye = Path.from(upper)
      ..cubicTo(x + side * 1.4, y + 1.9, x - side * 1.4, y + 1.9, innerX, innerY)
      ..close();

    // بياض العين
    canvas.drawPath(eye, Paint()..color = const Color(0xFFF2ECE6));
    canvas.save();
    canvas.clipPath(eye);
    final iris = _irisTones[(avatar.skin + avatar.hairColor + avatar.hair) % _irisTones.length];
    final ic = Offset(x - side * 0.15, y + 0.1 + _gazeY);
    canvas.drawCircle(
        ic,
        1.95,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, 0.4),
            colors: [_shade(iris, 0.16), iris, _shade(iris, -0.10)],
            stops: const [0, 0.6, 1],
          ).createShader(Rect.fromCircle(center: ic, radius: 1.95)));
    canvas.drawCircle(ic, 0.85, Paint()..color = const Color(0xFF0E0908));
    // ظل الجفن على العين
    canvas.drawRect(
        Rect.fromLTRB(x - 4, y - 3, x + 4, y + 2),
        Paint()
          ..shader = ui.Gradient.linear(Offset(x, y - 2.4), Offset(x, y + 0.2), [
            Colors.black.withValues(alpha: 0.32),
            Colors.transparent,
          ]));
    // لمعة
    canvas.drawCircle(Offset(ic.dx - 0.65, ic.dy - 0.75), 0.48, Paint()..color = Colors.white.withValues(alpha: 0.95));
    canvas.drawCircle(Offset(ic.dx + 0.7, ic.dy + 0.6), 0.22, Paint()..color = Colors.white.withValues(alpha: 0.5));
    // جفن نازل (يقرأ)
    if (_gazeY > 0) {
      final lid = Path()
        ..moveTo(innerX - 1, y - 3)
        ..lineTo(outerX + side, y - 3)
        ..lineTo(outerX + side, outerY - 0.2)
        ..cubicTo(x + side * 1.4, y - 0.6, x - side * 1.6, y - 0.6, innerX - side, innerY)
        ..close();
      canvas.drawPath(lid, Paint()..color = _shade(_skin, -0.03));
    }
    canvas.restore();

    // الرموش والجفن العلوي
    final lidLine = _gazeY > 0
        ? (Path()
          ..moveTo(innerX, innerY)
          ..cubicTo(x - side * 1.6, y - 0.6, x + side * 1.4, y - 0.6, outerX, outerY))
        : upper;
    _stroke(canvas, lidLine, lashColor, _softFeatures ? 0.95 : 0.75);
    if (_softFeatures) {
      // رمش خارجي
      _stroke(canvas, Path()..moveTo(outerX, outerY)..quadraticBezierTo(outerX + side * 0.9, outerY - 0.5, outerX + side * 1.4, outerY - 1.3), lashColor, 0.55);
    }
    // ثنية الجفن
    _stroke(canvas, Path()..moveTo(innerX + side * 0.6, innerY - 1.6)..cubicTo(x - side * 1.4, y - 3.6, x + side * 1.4, y - 3.6, outerX - side * 0.2, outerY - 1.4),
        _skinShadow.withValues(alpha: 0.55), 0.4);
    // الجفن السفلي
    _stroke(canvas, Path()..moveTo(innerX + side * 0.4, innerY + 0.2)..cubicTo(x - side * 1.4, y + 2.0, x + side * 1.4, y + 2.0, outerX, outerY + 0.1),
        _skinShadow.withValues(alpha: 0.35), 0.35);
  }

  void _mouth(Canvas canvas) {
    final lip = _mix(_skin, const Color(0xFFA4434C), _softFeatures ? 0.5 : 0.36);
    final lipDark = _shade(lip, -0.10);
    switch (mood) {
      case CharacterMood.happy:
        final open = Path()
          ..moveTo(46.2, 35.2)
          ..quadraticBezierTo(50, 36.1, 53.8, 35.2)
          ..quadraticBezierTo(50, 40.6, 46.2, 35.2)
          ..close();
        canvas.drawPath(open, Paint()..color = const Color(0xFF5A1E22));
        canvas.save();
        canvas.clipPath(open);
        canvas.drawRect(const Rect.fromLTRB(45, 34.8, 55, 36.9), Paint()..color = const Color(0xFFF6F1EA));
        canvas.drawOval(const Rect.fromLTWH(47.6, 37.8, 4.8, 2.4), Paint()..color = const Color(0xFFC2525A));
        canvas.restore();
        _stroke(canvas, Path()..moveTo(46.6, 39.6)..quadraticBezierTo(50, 41.2, 53.4, 39.6), lip.withValues(alpha: 0.6), 0.6);
        _stroke(canvas, Path()..moveTo(45.4, 34.6)..quadraticBezierTo(45.9, 35.6, 46.4, 35.2), _skinShadow.withValues(alpha: 0.6), 0.4);
        _stroke(canvas, Path()..moveTo(54.6, 34.6)..quadraticBezierTo(54.1, 35.6, 53.6, 35.2), _skinShadow.withValues(alpha: 0.6), 0.4);
      case CharacterMood.sad:
      case CharacterMood.calm:
      case CharacterMood.focused:
        final sad = mood == CharacterMood.sad;
        final corner = sad ? 36.9 : 36.0;
        final upper = Path()
          ..moveTo(46.6, corner)
          ..quadraticBezierTo(48.2, 35.0, 49.2, 35.2)
          ..quadraticBezierTo(50, 35.5, 50.8, 35.2)
          ..quadraticBezierTo(51.8, 35.0, 53.4, corner)
          ..quadraticBezierTo(50, 36.1, 46.6, corner)
          ..close();
        canvas.drawPath(upper, Paint()..color = lipDark);
        final lower = Path()
          ..moveTo(47.0, corner + 0.1)
          ..quadraticBezierTo(50, 36.2, 53.0, corner + 0.1)
          ..quadraticBezierTo(50, 38.6, 47.0, corner + 0.1)
          ..close();
        canvas.drawPath(lower, Paint()..color = lip);
        canvas.drawOval(const Rect.fromLTWH(48.8, 36.8, 2.6, 0.8), Paint()..color = Colors.white.withValues(alpha: 0.22));
        _stroke(canvas, Path()..moveTo(46.6, corner)..quadraticBezierTo(50, sad ? 35.6 : 36.25, 53.4, corner),
            _mix(lipDark, _ink, 0.45), 0.45);
        // ظل تحت الشفة
        canvas.drawOval(const Rect.fromLTWH(48, 38.6, 4, 1.2),
            Paint()
              ..color = _skinShadow.withValues(alpha: 0.3)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.5));
    }
  }

  // ═══════════════ الشعر وغطاء الراس ═══════════════
  Color get _coverColor => switch (_style) {
        HairStyle.ghutra || HairStyle.shemagh => const Color(0xFFF7F5F0),
        HairStyle.hijab => hijabTones[avatar.hairColor % hijabTones.length],
        HairStyle.cap => capTones[avatar.hairColor % capTones.length],
        _ => _hair,
      };

  Paint _hairPaint(Rect r) => Paint()
    ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, [
      _shade(_hair, 0.08),
      _hair,
      _shade(_hair, -0.07),
    ], const [0, 0.45, 1]);

  /// خصلات وتلميع داخل شكل الشعر.
  void _strands(Canvas canvas, Path shape, List<Path> strands, {Rect? sheen}) {
    canvas.save();
    canvas.clipPath(shape);
    final dark = _shade(_hair, -0.10).withValues(alpha: 0.75);
    final light = _shade(_hair, 0.16).withValues(alpha: 0.6);
    for (var i = 0; i < strands.length; i++) {
      _stroke(canvas, strands[i], i.isEven ? dark : light, i.isEven ? 0.55 : 0.4);
    }
    if (sheen != null) {
      canvas.drawOval(
          sheen,
          Paint()
            ..color = Colors.white.withValues(alpha: _hair.computeLuminance() > 0.25 ? 0.18 : 0.13)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4));
    }
    canvas.restore();
  }

  void _frontCover(Canvas canvas) {
    switch (_style) {
      case HairStyle.short:
        final p = Path()
          ..moveTo(36.1, 26)
          ..cubicTo(34.4, 15, 39.6, 6.2, 50.4, 6.0)
          ..cubicTo(61, 5.8, 66.4, 13.6, 64.0, 26)
          ..cubicTo(63.2, 22, 62.4, 19.2, 61.0, 17.4)
          ..cubicTo(56.6, 18.2, 50.4, 16.8, 45.8, 14.4)
          ..cubicTo(43.4, 17.0, 40.4, 18.4, 38.4, 19.0)
          ..cubicTo(37.4, 21.0, 36.8, 23.4, 36.1, 26)
          ..close();
        _castShadow(canvas, _facePath, p, const Offset(0.4, 1.4));
        canvas.drawPath(p, _hairPaint(p.getBounds()));
        _strands(canvas, p, [
          for (var i = 0; i < 9; i++)
            Path()
              ..moveTo(44.5 + i * 0.4, 7.4)
              ..quadraticBezierTo(48 + i * 2.1, 9 + i * 0.4, 52 + i * 1.7, 15 + i * 0.5),
          for (var i = 0; i < 4; i++)
            Path()
              ..moveTo(44 - i * 0.3, 7.6)
              ..quadraticBezierTo(40 - i * 0.8, 11, 38.6 - i * 0.4, 17.0 + i),
        ], sheen: const Rect.fromLTWH(41, 7, 13, 4.6));
        // سوالف
        for (final side in const [-1.0, 1.0]) {
          canvas.drawPath(
              Path()
                ..moveTo(50 + side * 13.9, 21)
                ..lineTo(50 + side * 12.6, 21)
                ..lineTo(50 + side * 12.9, 28.4)
                ..lineTo(50 + side * 13.7, 27.4)
                ..close(),
              Paint()..color = _shade(_hair, -0.02));
        }
        _rim(canvas, p, alpha: 0.5);
      case HairStyle.long:
        final p = Path()
          ..moveTo(50, 7.0)
          ..cubicTo(58.6, 7.0, 65.8, 12.4, 66.0, 23)
          ..cubicTo(66.2, 36, 66.4, 52, 68.8, 68)
          ..quadraticBezierTo(64.6, 70.4, 61.6, 66.6)
          ..cubicTo(61.8, 52, 62.6, 36, 61.8, 24.6)
          ..cubicTo(60.6, 16.2, 55.2, 12.6, 50, 11.6)
          ..cubicTo(44.8, 12.6, 39.4, 16.2, 38.2, 24.6)
          ..cubicTo(37.4, 36, 38.2, 52, 38.4, 66.6)
          ..quadraticBezierTo(35.4, 70.4, 31.2, 68)
          ..cubicTo(33.6, 52, 33.8, 36, 34.0, 23)
          ..cubicTo(34.2, 12.4, 41.4, 7.0, 50, 7.0)
          ..close();
        _castShadow(canvas, _facePath, p, const Offset(0.3, 1.2));
        canvas.drawPath(p, _hairPaint(p.getBounds()));
        _strands(canvas, p, [
          for (var i = 0; i < 7; i++)
            Path()
              ..moveTo(50, 8)
              ..cubicTo(56 + i * 1.2, 9.0 + i, 62 + i * 0.6, 22, 62.8 + i * 0.7, 66),
          for (var i = 0; i < 7; i++)
            Path()
              ..moveTo(50, 8)
              ..cubicTo(44 - i * 1.2, 9.0 + i, 38 - i * 0.6, 22, 37.2 - i * 0.7, 66),
        ], sheen: const Rect.fromLTWH(38, 9, 12, 5));
        _stroke(canvas, Path()..moveTo(50, 7.2)..lineTo(50, 11.6), _shade(_hair, -0.12), 0.6);
        _rim(canvas, p, alpha: 0.5);
      case HairStyle.curly:
        final base = Path()
          ..moveTo(35.4, 27)
          ..cubicTo(31, 12, 40, 3.6, 50, 3.6)
          ..cubicTo(60, 3.6, 69, 12, 64.6, 27)
          ..cubicTo(62.6, 20, 58, 16.4, 50, 16.0)
          ..cubicTo(42, 16.4, 37.4, 20, 35.4, 27)
          ..close();
        _castShadow(canvas, _facePath, base, const Offset(0.3, 1.4));
        canvas.drawPath(base, _hairPaint(base.getBounds()));
        final rnd = math.Random(7);
        final curls = <(Offset, double)>[];
        for (var i = 0; i <= 13; i++) {
          final a = math.pi * 0.92 + i * math.pi * 1.16 / 13;
          curls.add((Offset(50 + math.cos(a) * 16.8, 21 + math.sin(a) * 15.6), 3.4 + rnd.nextDouble() * 0.9));
        }
        for (final x in const [42.0, 46.5, 51.0, 55.5, 59.0]) {
          curls.add((Offset(x, 15.6 + rnd.nextDouble() * 1.2), 2.9 + rnd.nextDouble() * 0.5));
        }
        for (final (c, r) in curls) {
          final rect = Rect.fromCircle(center: c, radius: r);
          canvas.drawCircle(
              c,
              r,
              Paint()
                ..shader = RadialGradient(
                  center: const Alignment(-0.4, -0.5),
                  colors: [_shade(_hair, 0.10), _hair, _shade(_hair, -0.10)],
                ).createShader(rect));
          canvas.drawArc(Rect.fromCircle(center: c, radius: r * 0.55), 0.6, 3.6, false,
              Paint()
                ..color = _shade(_hair, -0.14)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.45);
        }
        _rim(canvas, Path()..addOval(const Rect.fromLTWH(32, 3, 36, 30)), alpha: 0.25);
      case HairStyle.bun:
        final bun = Path()..addOval(Rect.fromCircle(center: const Offset(50, 5.2), radius: 6.2));
        canvas.drawPath(bun, _hairPaint(bun.getBounds()));
        _strands(canvas, bun, [
          for (var i = 0; i < 6; i++)
            Path()..addArc(Rect.fromCircle(center: const Offset(50, 5.2), radius: 1.5 + i * 0.8), 0.4 + i, 3.6),
        ], sheen: const Rect.fromLTWH(45.5, 1, 5, 2.6));
        _rim(canvas, bun, alpha: 0.5);
        final p = Path()
          ..moveTo(36.2, 25)
          ..cubicTo(34.6, 14, 40.6, 7.6, 50, 7.6)
          ..cubicTo(59.4, 7.6, 65.4, 14, 63.8, 25)
          ..cubicTo(62.6, 18.6, 58, 14.2, 50, 13.6)
          ..cubicTo(42, 14.2, 37.4, 18.6, 36.2, 25)
          ..close();
        _castShadow(canvas, _facePath, p, const Offset(0.2, 1.1));
        canvas.drawPath(p, _hairPaint(p.getBounds()));
        _strands(canvas, p, [
          for (var i = 0; i < 10; i++)
            Path()
              ..moveTo(37.5 + i * 2.8, 20 - (i - 4.5).abs() * 0.8)
              ..quadraticBezierTo(42 + i * 1.6, 10, 50, 8),
        ], sheen: const Rect.fromLTWH(41, 8.4, 12, 3.6));
        canvas.drawRRect(RRect.fromLTRBR(46, 9.8, 54, 11.2, const Radius.circular(0.7)), Paint()..color = _shade(_hair, -0.14));
        _rim(canvas, p, alpha: 0.45);
      case HairStyle.cap:
        _cap(canvas);
      case HairStyle.hijab:
        _hijab(canvas);
      case HairStyle.ghutra:
      case HairStyle.shemagh:
        _ghutra(canvas, red: _style == HairStyle.shemagh);
    }
  }

  void _cap(Canvas canvas) {
    final c = _coverColor;
    // شعر قصير من الجوانب
    for (final side in const [-1.0, 1.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(50 + side * 13.9, 15)
            ..quadraticBezierTo(50 + side * 14.6, 22, 50 + side * 13.4, 27.4)
            ..lineTo(50 + side * 12.4, 20)
            ..close(),
          Paint()..color = _shade(const Color(0xFF2A211D), 0.02));
    }
    final crown = Path()
      ..moveTo(35.4, 18.6)
      ..cubicTo(35.0, 10.0, 41.6, 5.6, 50, 5.6)
      ..cubicTo(58.4, 5.6, 65.0, 10.0, 64.6, 18.6)
      ..close();
    canvas.drawPath(crown, _roundShade(c, crown.getBounds(), light: 0.10, dark: -0.10));
    for (final x in const [43.0, 57.0]) {
      _stroke(canvas, Path()..moveTo(50 + (x - 50) * 0.3, 6.0)..quadraticBezierTo(x, 10, x + (x - 50) * 0.08, 18.4), _shade(c, -0.10), 0.4);
    }
    canvas.drawCircle(const Offset(50, 5.8), 0.9, Paint()..color = _shade(c, -0.15));
    // الكاب يرمي ظل على الجبهة
    final brim = Path()
      ..moveTo(33.8, 18.2)
      ..quadraticBezierTo(50, 15.8, 66.2, 18.2)
      ..cubicTo(68.6, 19.0, 68.2, 22.8, 65.4, 23.4)
      ..quadraticBezierTo(50, 26.2, 34.6, 23.4)
      ..cubicTo(31.8, 22.8, 31.4, 19.0, 33.8, 18.2)
      ..close();
    _castShadow(canvas, _facePath, brim, const Offset(0, 2.2), alpha: 0.45, blur: 1.4);
    canvas.drawPath(brim, _vertical(_shade(c, 0.02), _shade(c, -0.16), brim.getBounds()));
    _stroke(canvas, Path()..moveTo(34.6, 18.6)..quadraticBezierTo(50, 16.4, 65.4, 18.6), Colors.white.withValues(alpha: 0.22), 0.45);
    _stroke(canvas, Path()..moveTo(35.2, 22.6)..quadraticBezierTo(50, 25.2, 64.8, 22.6), _shade(c, -0.24), 0.6);
    _rim(canvas, crown, alpha: 0.5);
  }

  void _hijab(Canvas canvas) {
    final c = _coverColor;
    final outer = Path()
      ..moveTo(50, 4.6)
      ..cubicTo(62.6, 4.6, 69.2, 14, 68.6, 27)
      ..cubicTo(68.2, 36, 66.8, 42, 66.2, 46)
      ..cubicTo(72.4, 50, 76.6, 56, 77.2, 66)
      ..quadraticBezierTo(77.4, 74, 74.6, 80.5)
      ..quadraticBezierTo(50, 87, 25.4, 80.5)
      ..quadraticBezierTo(22.6, 74, 22.8, 66)
      ..cubicTo(23.4, 56, 27.6, 50, 33.8, 46)
      ..cubicTo(33.2, 42, 31.8, 36, 31.4, 27)
      ..cubicTo(30.8, 14, 37.4, 4.6, 50, 4.6)
      ..close();
    final opening = Path()
      ..moveTo(50, 12.2)
      ..cubicTo(57.6, 12.2, 62.4, 17.4, 62.4, 24)
      ..cubicTo(62.4, 31, 60.8, 36.4, 57.8, 39.6)
      ..cubicTo(55.6, 41.8, 52.8, 42.8, 50, 42.8)
      ..cubicTo(47.2, 42.8, 44.4, 41.8, 42.2, 39.6)
      ..cubicTo(39.2, 36.4, 37.6, 31, 37.6, 24)
      ..cubicTo(37.6, 17.4, 42.4, 12.2, 50, 12.2)
      ..close();
    final cloth = Path.combine(PathOperation.difference, outer, opening);
    _castShadow(canvas, _facePath, cloth, const Offset(0.3, 0.9), alpha: 0.35, blur: 1.3);
    canvas.drawPath(cloth, _roundShade(c, cloth.getBounds(), light: 0.08, dark: -0.10));
    canvas.save();
    canvas.clipPath(cloth);
    // طيات
    final fold = Colors.black.withValues(alpha: 0.18);
    final hi = Colors.white.withValues(alpha: 0.10);
    _stroke(canvas, Path()..moveTo(36, 48)..quadraticBezierTo(50, 58, 64, 48), fold, 1.0);
    _stroke(canvas, Path()..moveTo(30, 60)..quadraticBezierTo(50, 72, 70, 60), fold, 1.2);
    _stroke(canvas, Path()..moveTo(32, 64)..quadraticBezierTo(50, 75, 68, 64), hi, 1.4);
    _stroke(canvas, Path()..moveTo(27, 72)..quadraticBezierTo(50, 82, 73, 72), fold, 0.9);
    _stroke(canvas, Path()..moveTo(34.5, 22)..quadraticBezierTo(33, 34, 36, 45), fold, 0.8);
    _stroke(canvas, Path()..moveTo(65.5, 22)..quadraticBezierTo(67, 34, 64, 45), fold, 0.8);
    canvas.restore();
    // طرحة داخلية عند الجبهة
    _stroke(canvas, Path()..moveTo(39.2, 16.6)..quadraticBezierTo(50, 11.0, 60.8, 16.6), _shade(c, 0.06).withValues(alpha: 0.7), 0.9);
    _rim(canvas, outer, alpha: 0.42);
  }

  void _ghutra(Canvas canvas, {required bool red}) {
    final c = _coverColor;
    final outer = Path()
      ..moveTo(50, 3.4)
      ..cubicTo(53, 3.8, 60, 5.4, 64.6, 9.8)
      ..cubicTo(67.8, 13.4, 68.4, 18.6, 68.2, 24)
      ..cubicTo(68.0, 33, 69.0, 40, 71.6, 46)
      ..cubicTo(75.6, 50, 78.8, 58, 78.6, 70)
      ..cubicTo(78.4, 78, 77, 84, 74.6, 88)
      ..quadraticBezierTo(66, 91, 58.4, 87.6)
      ..lineTo(41.6, 87.6)
      ..quadraticBezierTo(34, 91, 25.4, 88)
      ..cubicTo(23, 84, 21.6, 78, 21.4, 70)
      ..cubicTo(21.2, 58, 24.4, 50, 28.4, 46)
      ..cubicTo(31, 40, 32, 33, 31.8, 24)
      ..cubicTo(31.6, 18.6, 32.2, 13.4, 35.4, 9.8)
      ..cubicTo(40, 5.4, 47, 3.8, 50, 3.4)
      ..close();
    final opening = Path()
      ..moveTo(50, 12.8)
      ..cubicTo(57.8, 12.8, 62.6, 18.0, 62.6, 24.6)
      ..cubicTo(62.6, 32, 61.4, 38, 59.4, 44)
      ..cubicTo(58.8, 54, 61.6, 70, 64.6, 96)
      ..lineTo(35.4, 96)
      ..cubicTo(38.4, 70, 41.2, 54, 40.6, 44)
      ..cubicTo(38.6, 38, 37.4, 32, 37.4, 24.6)
      ..cubicTo(37.4, 18.0, 42.2, 12.8, 50, 12.8)
      ..close();
    final cloth = Path.combine(PathOperation.difference, outer, opening);
    _castShadow(canvas, _facePath, cloth, const Offset(0.3, 1.0), alpha: 0.32, blur: 1.2);
    canvas.drawPath(cloth, _roundShade(c, cloth.getBounds(), light: 0.0, dark: -0.12));

    canvas.save();
    canvas.clipPath(cloth);
    if (red) {
      // نقشة الشماغ: شبكة حمراء ومربعات عند التقاطع
      final line = Paint()
        ..color = const Color(0xFFB8232E).withValues(alpha: 0.55)
        ..strokeWidth = 0.5;
      final dot = Paint()..color = const Color(0xFFB01F2A).withValues(alpha: 0.9);
      const step = 2.5;
      for (var v = 0.0; v < 92; v += step) {
        canvas.drawLine(Offset(20, v), Offset(80, v), line);
      }
      for (var v = 20.0; v < 80; v += step) {
        canvas.drawLine(Offset(v, 0), Offset(v, 92), line);
      }
      for (var y = 0.0; y < 92; y += step * 2) {
        for (var x = 20.0; x < 80; x += step * 2) {
          canvas.drawRect(Rect.fromLTWH(x - 0.6, y - 0.6, 1.2, 1.2), dot);
        }
      }
    }
    // طيات وظلال
    final fold = Colors.black.withValues(alpha: 0.16);
    final hi = Colors.white.withValues(alpha: 0.25);
    for (final side in const [-1.0, 1.0]) {
      _stroke(canvas, Path()..moveTo(50 + side * 16, 26)..cubicTo(50 + side * 18, 42, 50 + side * 24, 54, 50 + side * 25, 86), fold, 1.2);
      _stroke(canvas, Path()..moveTo(50 + side * 17.6, 30)..cubicTo(50 + side * 20, 44, 50 + side * 26.6, 56, 50 + side * 27.4, 86), hi, 1.0);
      _stroke(canvas, Path()..moveTo(50 + side * 12.6, 44)..cubicTo(50 + side * 13, 58, 50 + side * 15, 72, 50 + side * 16.6, 88), fold, 0.9);
      _stroke(canvas, Path()..moveTo(50 + side * 19, 50)..cubicTo(50 + side * 20, 62, 50 + side * 20.6, 74, 50 + side * 20.4, 88), fold.withValues(alpha: 0.1), 0.8);
    }
    // ظل داخلي حول الوجه
    canvas.drawPath(
        opening,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0));
    // ثنية القمة فوق الجبهة
    _stroke(canvas, Path()..moveTo(50, 3.8)..quadraticBezierTo(49.4, 8.4, 50, 12.8), fold, 0.8);
    _stroke(canvas, Path()..moveTo(46, 6.6)..quadraticBezierTo(44.6, 10, 45.4, 13.4), fold.withValues(alpha: 0.1), 0.6);
    _stroke(canvas, Path()..moveTo(54, 6.6)..quadraticBezierTo(55.4, 10, 54.6, 13.4), fold.withValues(alpha: 0.1), 0.6);
    canvas.restore();
    _rim(canvas, outer, alpha: 0.5);

    // العقال: حبلين أسود
    void cord(Rect r, double width, double start, double sweep, double alpha) {
      canvas.drawArc(
          r,
          start,
          sweep,
          false,
          Paint()
            ..color = const Color(0xFF141416).withValues(alpha: alpha)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = width);
    }

    for (final (cy, w) in const [(8.6, 31.0), (10.9, 32.8)]) {
      final r = Rect.fromCenter(center: Offset(50, cy), width: w, height: 5.0);
      cord(r, 1.1, math.pi * 1.08, math.pi * 0.84, 0.75); // الخلف
      cord(r, 1.9, -0.08, math.pi + 0.16, 1); // الأمام
      canvas.drawArc(
          r.deflate(0.6),
          math.pi * 0.25,
          math.pi * 0.35,
          false,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.32)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.4);
    }
  }

  // ═══════════════ الكتاب واللابتوب ═══════════════
  void _book(Canvas canvas) {
    const coverColors = [
      Color(0xFF7E2F26), Color(0xFF26486E), Color(0xFF2F5E3B), Color(0xFF55396E), Color(0xFF8A5A22), Color(0xFF2B2B33),
    ];
    final cover = coverColors[(seed + avatar.outfit) % coverColors.length];
    final b = _breath * 0.4;

    // السواعد
    for (final side in const [-1.0, 1.0]) {
      _forearm(canvas, Offset(50 + side * 22.4, 79 + b * 0.5), Offset(50 + side * 15.8, 93.2 + b));
    }

    // كتلة الصفحات (تبين من فوق)
    final pages = Path()
      ..moveTo(50, 85.4 + b)
      ..quadraticBezierTo(42, 82.6 + b, 34.6, 84 + b)
      ..lineTo(34.6, 85.6 + b)
      ..lineTo(65.4, 85.6 + b)
      ..lineTo(65.4, 84 + b)
      ..quadraticBezierTo(58, 82.6 + b, 50, 85.4 + b)
      ..close();
    canvas.drawPath(pages, _vertical(const Color(0xFFFFF7E6), const Color(0xFFE3D6BC), pages.getBounds()));

    // قلب الصفحة: صفحة ترتفع وتعبر
    final cycle = (time + _offset * 2.3) % 7.0;
    if (cycle < 0.8) {
      final p = cycle / 0.8;
      final tipX = 64 - p * 28;
      final lift = math.sin(p * math.pi) * 7;
      final page = Path()
        ..moveTo(50, 85.4 + b)
        ..quadraticBezierTo((50 + tipX) / 2, 83 - lift + b, tipX, 84.2 - lift * 0.6 + b)
        ..lineTo(tipX, 85.6 + b)
        ..lineTo(50, 85.6 + b)
        ..close();
      canvas.drawPath(page, Paint()..color = const Color(0xFFFFF9EC));
    }

    // الغلافين (ظهر الكتاب ناحيتنا)
    for (final side in const [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(50, 86 + b)
        ..lineTo(50 + side * 15.8, 84.4 + b)
        ..lineTo(50 + side * 15.4, 105.4)
        ..lineTo(50, 107.2)
        ..close();
      final base = side < 0 ? _shade(cover, 0.04) : _shade(cover, -0.04);
      canvas.drawPath(p, _vertical(_shade(base, 0.05), _shade(base, -0.06), p.getBounds()));
      // إطار مذهّب
      final inset = Path()
        ..moveTo(50 + side * 2, 87.4 + b)
        ..lineTo(50 + side * 13.8, 86.2 + b)
        ..lineTo(50 + side * 13.5, 103.6)
        ..lineTo(50 + side * 2, 105)
        ..close();
      _stroke(canvas, inset, const Color(0xFFD4AE62).withValues(alpha: 0.55), 0.35);
    }
    // كعب الكتاب في النص
    canvas.drawPath(
        Path()
          ..moveTo(48.8, 86.2 + b)
          ..lineTo(51.2, 86.2 + b)
          ..lineTo(51.2, 107)
          ..lineTo(48.8, 107)
          ..close(),
        _roundShade(_shade(cover, -0.08), const Rect.fromLTWH(48.8, 86, 2.4, 21)));
    _stroke(canvas, Path()..moveTo(49.4, 87 + b)..lineTo(49.4, 106.4), Colors.white.withValues(alpha: 0.18), 0.3);
    // ظل الكتاب على الطاولة
    canvas.drawOval(const Rect.fromLTWH(33, 105.6, 34, 3.2),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));

    // الكفوف ماسكة طرف الغلاف
    for (final side in const [-1.0, 1.0]) {
      _grip(canvas, 50 + side * 15.6, 89.6 + b, side);
    }
  }

  /// يد ماسكة طرف الكتاب: ظهر الكف برا الغلاف، والأصابع ملفوفة على الغلاف.
  void _grip(Canvas canvas, double edgeX, double top, double side) {
    final r = Rect.fromLTRB(edgeX - 4, top - 1, edgeX + 5, top + 10);
    final paint = _roundShade(_skin, r, light: 0.05, dark: -0.08);
    // ظهر الكف (برا الكتاب)
    final back = Path()
      ..moveTo(edgeX, top - 0.4)
      ..cubicTo(edgeX + side * 3.4, top - 0.6, edgeX + side * 4.6, top + 3, edgeX + side * 4.2, top + 6.4)
      ..cubicTo(edgeX + side * 3.8, top + 8.6, edgeX + side * 1.8, top + 9.4, edgeX, top + 9.0)
      ..close();
    canvas.drawPath(back, paint);
    // الأصابع على الغلاف
    for (var k = 0; k < 4; k++) {
      final y = top + 0.9 + k * 2.15;
      final len = 3.1 - (k == 3 ? 0.6 : 0) - (k == 0 ? 0.3 : 0);
      final f = RRect.fromLTRBR(
        side < 0 ? edgeX - 0.4 : edgeX - len,
        y,
        side < 0 ? edgeX + len : edgeX + 0.4,
        y + 1.95,
        const Radius.circular(1),
      );
      canvas.drawRRect(f, paint);
      // ظل بين الأصابع + ظفر
      _stroke(canvas, Path()..moveTo(edgeX - side * 0.2, y + 1.95)..lineTo(edgeX - side * (len - 0.6), y + 1.95),
          _skinShadow.withValues(alpha: 0.5), 0.3);
      canvas.drawRRect(
          RRect.fromLTRBR(
            side < 0 ? edgeX + len - 1.1 : edgeX - len + 0.3,
            y + 0.4,
            side < 0 ? edgeX + len - 0.3 : edgeX - len + 1.1,
            y + 1.5,
            const Radius.circular(0.4),
          ),
          Paint()..color = _skinLight.withValues(alpha: 0.7));
    }
    // ظل الأصابع على الغلاف
    canvas.drawRect(Rect.fromLTRB(math.min(edgeX, edgeX - side * 3.4), top + 9.4, math.max(edgeX, edgeX - side * 3.4), top + 10.2),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.5));
  }

  void _laptopProp(Canvas canvas) {
    final b = _breath * 0.3;
    // السواعد نازلة ورا الشاشة
    for (final side in const [-1.0, 1.0]) {
      _forearm(canvas, Offset(50 + side * 22.4, 79 + b), Offset(50 + side * 14, 96));
    }
    // ضوء الشاشة على الوجه
    canvas.drawOval(
        const Rect.fromLTWH(34, 18, 32, 30),
        Paint()
          ..color = const Color(0xFF8FB7FF).withValues(alpha: 0.10 + 0.02 * math.sin(time * 1.3 + seed))
          ..blendMode = BlendMode.plus
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    final lid = Path()
      ..moveTo(31.4, 82.6)
      ..lineTo(68.6, 82.6)
      ..quadraticBezierTo(70, 82.6, 70, 84)
      ..lineTo(71, 105.4)
      ..lineTo(29, 105.4)
      ..lineTo(30, 84)
      ..quadraticBezierTo(30, 82.6, 31.4, 82.6)
      ..close();
    const metal = Color(0xFFA9AEB6);
    canvas.drawPath(lid, _roundShade(metal, lid.getBounds(), light: 0.10, dark: -0.12));
    canvas.save();
    canvas.clipPath(lid);
    canvas.drawRect(
        lid.getBounds(),
        Paint()
          ..shader = ui.Gradient.linear(const Offset(30, 82), const Offset(70, 106), [
            Colors.white.withValues(alpha: 0.22),
            Colors.transparent,
            Colors.white.withValues(alpha: 0.06),
            Colors.transparent,
          ], const [0, 0.35, 0.55, 0.8]));
    canvas.restore();
    // شعار عام
    canvas.drawCircle(const Offset(50, 93.4), 2.2,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6));
    // ضوء الشاشة يطلع من الحواف
    _stroke(canvas, Path()..moveTo(31.4, 82.8)..lineTo(68.6, 82.8), const Color(0xFFCFE0FF).withValues(alpha: 0.7), 0.5);
    // القاعدة
    canvas.drawRRect(RRect.fromLTRBR(27.6, 105.2, 72.4, 107.4, const Radius.circular(1)),
        _vertical(const Color(0xFF9DA2AA), const Color(0xFF6E737B), const Rect.fromLTWH(27, 105, 46, 3)));
    canvas.drawOval(const Rect.fromLTWH(27, 106.4, 46, 3),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));
  }

  @override
  bool shouldRepaint(CharacterPainter old) =>
      old.avatar != avatar ||
      old.pose != pose ||
      old.mood != mood ||
      old.time != time ||
      old.seed != seed ||
      old.clipBottom != clipBottom;
}

/// ويدجت تعرض الشخصية، ولو [animate] تتحرك (رمش، تنفس، مشي...).
class Character extends StatefulWidget {
  const Character({
    super.key,
    required this.avatar,
    this.width = 100,
    this.pose = CharacterPose.standing,
    this.mood = CharacterMood.calm,
    this.animate = true,
    this.seed = 0,
  });

  final Avatar avatar;
  final double width;
  final CharacterPose pose;
  final CharacterMood mood;
  final bool animate;
  final int seed;

  @override
  State<Character> createState() => _CharacterState();
}

class _CharacterState extends State<Character> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(days: 1));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.forward();
  }

  @override
  void didUpdateWidget(Character old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) _c.forward();
    if (!widget.animate) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.width * CharacterPainter.aspect,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          painter: CharacterPainter(
            avatar: widget.avatar,
            pose: widget.pose,
            mood: widget.mood,
            time: _c.lastElapsedDuration == null
                ? 0
                : _c.lastElapsedDuration!.inMicroseconds / 1e6,
            seed: widget.seed,
          ),
        ),
      ),
    );
  }
}
