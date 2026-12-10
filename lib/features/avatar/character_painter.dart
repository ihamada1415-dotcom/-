import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'avatar_model.dart';

enum CharacterPose { sitting, standing, walking, cheering }

enum CharacterMood { calm, focused, happy, sad }

/// يرسم الشخصية بالفيكتور على إحداثيات 100×150، وتتكبر بأي حجم بدون ما تتبكسل.
///
/// [time] بالثواني: يحرّك الرمش والتنفس والمشي وقلب الصفحات.
class CharacterPainter extends CustomPainter {
  CharacterPainter({
    required this.avatar,
    this.pose = CharacterPose.standing,
    this.mood = CharacterMood.calm,
    this.time = 0,
    this.seed = 0,
  });

  final Avatar avatar;
  final CharacterPose pose;
  final CharacterMood mood;
  final double time;

  /// يخلي كل شخصية ترمش وتقلب الصفحة بوقت مختلف.
  final int seed;

  static const aspect = 150 / 100;

  /// ألوان الحجاب (تنستخدم بدل ألوان الشعر).
  static const hijabTones = <Color>[
    Color(0xFF2E2A33), Color(0xFF7A5C4F), Color(0xFFB07A55), Color(0xFFD8C3A5),
    Color(0xFF8E4B57), Color(0xFF3F5A86), Color(0xFF6E8A6A), Color(0xFFB9A6D0),
  ];

  // ── ألوان مساعدة ──
  static Color _shade(Color c, double amount) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  Color get _skin => avatar.skinColor;
  Color get _skinDark => _shade(_skin, -0.10);
  Color get _hair => avatar.hairColorValue;
  Outfit get _outfit => avatar.outfitValue;
  Color get _cloth => _outfit.color;

  double get _offset => seed * 1.37;
  bool get _blinking {
    final t = (time + _offset) % 4.6;
    return t < 0.13;
  }

  double get _breath => math.sin((time + _offset) * 2.2) * 0.6;
  double get _walk => math.sin(time * 9.0);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 150);

    final seated = pose == CharacterPose.sitting;
    final bob = pose == CharacterPose.walking ? -_walk.abs() * 2.2 : (seated ? _breath : 0.0);
    canvas.translate(0, bob);

    _backLayer(canvas);
    if (!seated) _legs(canvas);
    _torso(canvas);
    if (!seated && pose != CharacterPose.cheering) _armsDown(canvas);
    _neck(canvas);
    _ears(canvas);
    _head(canvas);
    _face(canvas);
    _frontHair(canvas);
    if (seated) _bookAndHands(canvas);
    if (pose == CharacterPose.cheering) _armsUp(canvas);

    canvas.restore();
  }

  // ═══════════════ الخلفية: شعر طويل، حجاب، غترة، كبوس ═══════════════
  void _backLayer(Canvas canvas) {
    final style = avatar.hairStyle;
    if (style == HairStyle.long) {
      final p = Path()
        ..moveTo(18, 38)
        ..cubicTo(12, 66, 14, 92, 20, 106)
        ..quadraticBezierTo(50, 112, 80, 106)
        ..cubicTo(86, 92, 88, 66, 82, 38)
        ..close();
      canvas.drawPath(p, _hairPaint(const Rect.fromLTWH(12, 30, 76, 80)));
    }
    if (style.isCovering) {
      // ظهر القماش ورا الكتوف
      final p = Path()
        ..moveTo(14, 50)
        ..cubicTo(10, 78, 8, 96, 10, 112)
        ..lineTo(90, 112)
        ..cubicTo(92, 96, 90, 78, 86, 50)
        ..close();
      canvas.drawPath(p, Paint()..color = _shade(_coverColor, -0.10));
    }
  }

  // ═══════════════ الرجلين ═══════════════
  void _legs(Canvas canvas) {
    final swing = pose == CharacterPose.walking ? _walk * 0.32 : 0.0;
    final pants = _outfit.long ? _shade(_cloth, -0.08) : const Color(0xFF2E3445);
    final shoe = _outfit.long ? const Color(0xFF3A2A22) : const Color(0xFFF2EEE8);

    void leg(double hipX, double angle) {
      canvas.save();
      canvas.translate(hipX, 116);
      canvas.rotate(angle);
      final r = RRect.fromLTRBR(-6.5, 0, 6.5, 26, const Radius.circular(6));
      canvas.drawRRect(r, Paint()..color = pants);
      // الحذاء
      final s = RRect.fromLTRBR(-8, 22, 9, 31, const Radius.circular(4.5));
      canvas.drawRRect(s, Paint()..color = shoe);
      canvas.drawRect(const Rect.fromLTRB(-8, 29, 9, 31),
          Paint()..color = _shade(shoe, -0.25));
      canvas.restore();
    }

    leg(41, swing);
    leg(59, -swing);

    if (_outfit.long) {
      // الثوب / العباية يغطي الرجلين
      final hem = 140.0 - (pose == CharacterPose.walking ? _walk.abs() * 2 : 0);
      final p = Path()
        ..moveTo(23, 112)
        ..lineTo(77, 112)
        ..quadraticBezierTo(80, 128, 82, hem)
        ..quadraticBezierTo(50, hem + 3, 18, hem)
        ..quadraticBezierTo(20, 128, 23, 112)
        ..close();
      canvas.drawPath(p, _clothPaint(const Rect.fromLTWH(18, 108, 64, 36)));
      if (_outfit.kind == OutfitKind.abaya) {
        canvas.drawLine(const Offset(50, 112), Offset(50, hem + 2),
            Paint()
              ..color = const Color(0xFF6B5B8C).withValues(alpha: 0.5)
              ..strokeWidth = 1.2);
      }
    }
  }

  // ═══════════════ الجسم ═══════════════
  Path get _torsoPath => Path()
    ..moveTo(23, 120)
    ..lineTo(20, 90)
    ..cubicTo(20, 76, 33, 69, 50, 69)
    ..cubicTo(67, 69, 80, 76, 80, 90)
    ..lineTo(77, 120)
    ..close();

  void _torso(Canvas canvas) {
    final path = _torsoPath;
    canvas.drawPath(path, _clothPaint(const Rect.fromLTWH(18, 68, 64, 54)));
    // ظل خفيف على الجوانب
    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(
      const Rect.fromLTWH(18, 68, 64, 54),
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.black.withValues(alpha: 0.18),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.22),
          ],
          stops: const [0, 0.22, 0.72, 1],
        ).createShader(const Rect.fromLTWH(18, 68, 64, 54)),
    );
    _outfitDetails(canvas);
    canvas.restore();
  }

  void _outfitDetails(Canvas canvas) {
    final dark = _shade(_cloth, -0.16);
    switch (_outfit.kind) {
      case OutfitKind.tee:
        canvas.drawOval(const Rect.fromLTWH(41, 66, 18, 10), Paint()..color = dark);
      case OutfitKind.hoodie:
        // الكبوس حول الرقبة + الحبال + الجيب
        final hood = Path()
          ..moveTo(32, 72)
          ..quadraticBezierTo(50, 86, 68, 72)
          ..quadraticBezierTo(50, 78, 32, 72)
          ..close();
        canvas.drawPath(hood, Paint()..color = dark);
        final cord = Paint()
          ..color = _shade(_cloth, 0.28)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(const Offset(46, 79), const Offset(45, 92), cord);
        canvas.drawLine(const Offset(54, 79), const Offset(55, 92), cord);
        canvas.drawRRect(RRect.fromLTRBR(36, 104, 64, 118, const Radius.circular(4)),
            Paint()..color = _shade(_cloth, -0.06));
      case OutfitKind.sweater:
        // ياقة قميص بيضاء
        final collar = Paint()..color = const Color(0xFFF6F3EC);
        canvas.drawPath(
            Path()
              ..moveTo(41, 70)
              ..lineTo(50, 79)
              ..lineTo(44, 82)
              ..close(),
            collar);
        canvas.drawPath(
            Path()
              ..moveTo(59, 70)
              ..lineTo(50, 79)
              ..lineTo(56, 82)
              ..close(),
            collar);
        for (var y = 110.0; y < 120; y += 3) {
          canvas.drawLine(Offset(22, y), Offset(78, y),
              Paint()
                ..color = dark.withValues(alpha: 0.5)
                ..strokeWidth = 1);
        }
      case OutfitKind.thobe:
        final line = Paint()
          ..color = const Color(0xFFC9C3B6)
          ..strokeWidth = 1.2;
        canvas.drawRRect(RRect.fromLTRBR(42, 68, 58, 73, const Radius.circular(2)),
            Paint()..color = const Color(0xFFE9E5DB));
        canvas.drawLine(const Offset(50, 73), const Offset(50, 96), line);
        canvas.drawCircle(const Offset(50, 78), 1.2, Paint()..color = const Color(0xFFB9B2A4));
      case OutfitKind.abaya:
        canvas.drawLine(const Offset(50, 72), const Offset(50, 122),
            Paint()
              ..color = const Color(0xFF6B5B8C).withValues(alpha: 0.55)
              ..strokeWidth = 1.2);
      case OutfitKind.jacket:
        // تيشيرت داخلي + طيات الجاكيت
        canvas.drawPath(
            Path()
              ..moveTo(42, 70)
              ..lineTo(58, 70)
              ..lineTo(56, 122)
              ..lineTo(44, 122)
              ..close(),
            Paint()..color = const Color(0xFFEDE8DF));
        final lapel = Paint()..color = _shade(_cloth, 0.07);
        canvas.drawPath(
            Path()
              ..moveTo(40, 70)
              ..lineTo(47, 96)
              ..lineTo(41, 92)
              ..lineTo(34, 74)
              ..close(),
            lapel);
        canvas.drawPath(
            Path()
              ..moveTo(60, 70)
              ..lineTo(53, 96)
              ..lineTo(59, 92)
              ..lineTo(66, 74)
              ..close(),
            lapel);
    }
  }

  void _armsDown(Canvas canvas) {
    final swing = pose == CharacterPose.walking ? -_walk * 0.28 : 0.0;
    void arm(double shoulderX, double side, double angle) {
      canvas.save();
      canvas.translate(shoulderX, 80);
      canvas.rotate(angle + side * 0.10);
      canvas.drawRRect(RRect.fromLTRBR(-5.5, -2, 5.5, 30, const Radius.circular(5.5)),
          _clothPaint(const Rect.fromLTWH(-6, -2, 12, 32), darker: true));
      canvas.drawCircle(const Offset(0, 31), 4.8, _skinPaint(const Rect.fromLTWH(-5, 26, 10, 10)));
      canvas.restore();
    }

    arm(22, 1, swing);
    arm(78, -1, -swing);
  }

  void _armsUp(Canvas canvas) {
    final wave = math.sin(time * 10) * 0.12;
    void arm(double shoulderX, double angle) {
      canvas.save();
      canvas.translate(shoulderX, 80);
      canvas.rotate(angle);
      canvas.drawRRect(RRect.fromLTRBR(-5.5, -30, 5.5, 2, const Radius.circular(5.5)),
          _clothPaint(const Rect.fromLTWH(-6, -30, 12, 32), darker: true));
      canvas.drawCircle(const Offset(0, -32), 5.2, _skinPaint(const Rect.fromLTWH(-5, -37, 10, 10)));
      canvas.restore();
    }

    arm(22, -0.55 + wave);
    arm(78, 0.55 - wave);
  }

  void _neck(Canvas canvas) {
    if (avatar.hairStyle == HairStyle.hijab) return;
    canvas.drawRRect(RRect.fromLTRBR(43, 60, 57, 74, const Radius.circular(4)),
        Paint()..color = _skinDark);
  }

  void _ears(Canvas canvas) {
    final s = avatar.hairStyle;
    if (s.isCovering || s == HairStyle.long) return;
    for (final x in const [23.0, 77.0]) {
      canvas.drawCircle(Offset(x, 46), 5.6, Paint()..color = _skin);
      canvas.drawCircle(Offset(x, 46), 2.6, Paint()..color = _skinDark.withValues(alpha: 0.6));
    }
  }

  // ═══════════════ الراس والوجه ═══════════════
  void _head(Canvas canvas) {
    const r = Rect.fromLTWH(22, 14, 56, 56);
    canvas.drawOval(r, _skinPaint(r));
  }

  void _face(Canvas canvas) {
    final lookDown = pose == CharacterPose.sitting;
    final eyeY = lookDown ? 49.0 : 46.5;
    final ink = Paint()..color = const Color(0xFF2B211E);

    // الخدود
    for (final x in const [33.0, 67.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 55), width: 11, height: 6),
        Paint()
          ..shader = RadialGradient(colors: [
            const Color(0xFFFF8A80).withValues(alpha: 0.45),
            const Color(0xFFFF8A80).withValues(alpha: 0),
          ]).createShader(Rect.fromCenter(center: Offset(x, 55), width: 11, height: 6)),
      );
    }

    // الحواجب
    final brow = Paint()
      ..color = _shade(avatar.hairStyle.isCovering ? const Color(0xFF3A2A22) : _hair, -0.12)
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    // حواجب مقوسة؛ الحزين طرفها الداخلي مرفوع
    final sad = mood == CharacterMood.sad;
    for (final side in const [-1.0, 1.0]) {
      final outer = Offset(50 + side * 15, sad ? 40.5 : 39);
      final inner = Offset(50 + side * 7, sad ? 36.5 : 38.6);
      final ctrl = Offset(50 + side * 11, sad ? 37.6 : 36.2);
      canvas.drawPath(
          Path()
            ..moveTo(outer.dx, outer.dy)
            ..quadraticBezierTo(ctrl.dx, ctrl.dy, inner.dx, inner.dy),
          brow);
    }

    // العيون
    if (mood == CharacterMood.happy) {
      final arc = Paint()
        ..color = ink.color
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (final x in const [39.0, 61.0]) {
        canvas.drawArc(Rect.fromCenter(center: Offset(x, eyeY + 1), width: 8, height: 7),
            math.pi, math.pi, false, arc);
      }
    } else if (_blinking) {
      final lid = Paint()
        ..color = ink.color
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      for (final x in const [39.0, 61.0]) {
        canvas.drawLine(Offset(x - 3.6, eyeY), Offset(x + 3.6, eyeY), lid);
      }
    } else {
      final h = lookDown ? 6.4 : 9.2;
      for (final x in const [39.0, 61.0]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x, eyeY), width: 7.4, height: h), ink);
        canvas.drawCircle(Offset(x + 1.3, eyeY - h * 0.2), 1.4,
            Paint()..color = Colors.white.withValues(alpha: 0.95));
        if (lookDown) {
          // جفن نازل شوي (يقرأ)
          canvas.drawRect(Rect.fromCenter(center: Offset(x, eyeY - h / 2), width: 8.6, height: 2.6),
              Paint()..color = _skin);
        }
      }
    }

    // الأنف
    canvas.drawArc(const Rect.fromLTWH(48, 50, 4, 3), 0.2, math.pi - 0.4, false,
        Paint()
          ..color = _skinDark
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke);

    // الفم
    final mouth = Paint()
      ..color = const Color(0xFF7A3B34)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    switch (mood) {
      case CharacterMood.happy:
        final p = Path()
          ..moveTo(44, 57)
          ..quadraticBezierTo(50, 66, 56, 57)
          ..close();
        canvas.drawPath(p, Paint()..color = const Color(0xFF7A2E2A));
        canvas.drawOval(const Rect.fromLTWH(47, 60, 6, 3), Paint()..color = const Color(0xFFE8737A));
      case CharacterMood.sad:
        canvas.drawPath(
            Path()
              ..moveTo(45.5, 60)
              ..quadraticBezierTo(50, 56.5, 54.5, 60),
            mouth);
      case CharacterMood.calm:
      case CharacterMood.focused:
        canvas.drawPath(
            Path()
              ..moveTo(46, 58)
              ..quadraticBezierTo(50, 60.5, 54, 58),
            mouth);
    }
  }

  // ═══════════════ الشعر / غطاء الرأس ═══════════════
  Paint _hairPaint(Rect r) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [_shade(_hair, 0.10), _hair, _shade(_hair, -0.08)],
    ).createShader(r);

  Color get _coverColor {
    switch (avatar.hairStyle) {
      case HairStyle.ghutra:
      case HairStyle.shemagh:
        return const Color(0xFFF8F6F1);
      case HairStyle.hijab:
        // ألوان قماش أهدأ من ألوان الشعر
        return hijabTones[avatar.hairColor % hijabTones.length];
      default:
        return _hair;
    }
  }

  void _frontHair(Canvas canvas) {
    final highlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const box = Rect.fromLTWH(14, 4, 72, 64);

    switch (avatar.hairStyle) {
      case HairStyle.short:
        final p = Path()
          ..moveTo(21, 50)
          ..cubicTo(15, 22, 32, 9, 50, 9)
          ..cubicTo(70, 9, 86, 22, 79, 50)
          ..cubicTo(77, 42, 74, 36, 70, 32)
          ..cubicTo(62, 38, 50, 36, 43, 29)
          ..cubicTo(38, 36, 30, 39, 25, 40)
          ..cubicTo(23, 43, 22, 46, 21, 50)
          ..close();
        canvas.drawPath(p, _hairPaint(box));
        canvas.drawArc(const Rect.fromLTWH(28, 13, 30, 22), math.pi * 1.1, 0.7, false, highlight);
      case HairStyle.long:
        final p = Path()
          ..moveTo(20, 68)
          ..cubicTo(12, 24, 32, 9, 50, 9)
          ..cubicTo(68, 9, 88, 24, 80, 68)
          ..cubicTo(78, 56, 76, 44, 71, 35)
          ..cubicTo(63, 33, 55, 30, 50, 24)
          ..cubicTo(44, 31, 35, 34, 29, 37)
          ..cubicTo(24, 46, 22, 56, 20, 68)
          ..close();
        canvas.drawPath(p, _hairPaint(box));
        canvas.drawArc(const Rect.fromLTWH(27, 13, 30, 24), math.pi * 1.1, 0.7, false, highlight);
      case HairStyle.curly:
        final base = Path()
          ..moveTo(22, 46)
          ..cubicTo(18, 20, 34, 10, 50, 10)
          ..cubicTo(66, 10, 82, 20, 78, 46)
          ..cubicTo(70, 34, 60, 32, 50, 32)
          ..cubicTo(40, 32, 30, 34, 22, 46)
          ..close();
        canvas.drawPath(base, _hairPaint(box));
        final curl = _hairPaint(box);
        for (var i = 0; i <= 10; i++) {
          final a = math.pi + i * math.pi / 10;
          final c = Offset(50 + math.cos(a) * 27, 38 + math.sin(a) * 26);
          canvas.drawCircle(c, 7.2, curl);
        }
        for (final c in const [Offset(40, 30), Offset(50, 28), Offset(60, 30)]) {
          canvas.drawCircle(c, 6.4, curl);
        }
        canvas.drawArc(const Rect.fromLTWH(30, 10, 26, 18), math.pi * 1.1, 0.8, false, highlight);
      case HairStyle.bun:
        canvas.drawCircle(const Offset(50, 9), 10.5, _hairPaint(const Rect.fromLTWH(39, -2, 22, 22)));
        canvas.drawArc(const Rect.fromLTWH(43, 1, 12, 10), math.pi * 1.1, 0.9, false, highlight);
        final p = Path()
          ..moveTo(22, 46)
          ..cubicTo(17, 22, 33, 12, 50, 12)
          ..cubicTo(67, 12, 83, 22, 78, 46)
          ..cubicTo(74, 34, 64, 29, 50, 27)
          ..cubicTo(36, 29, 26, 34, 22, 46)
          ..close();
        canvas.drawPath(p, _hairPaint(box));
        canvas.drawRRect(RRect.fromLTRBR(42, 15, 58, 19, const Radius.circular(2)),
            Paint()..color = _shade(_hair, -0.15));
      case HairStyle.cap:
        // شعر خفيف من الجوانب
        canvas.drawPath(
            Path()
              ..moveTo(22, 46)
              ..quadraticBezierTo(21, 36, 26, 32)
              ..lineTo(30, 44)
              ..close(),
            Paint()..color = _shade(const Color(0xFF2A2321), 0.05));
        final crown = Path()
          ..moveTo(21, 36)
          ..cubicTo(20, 14, 35, 7, 50, 7)
          ..cubicTo(65, 7, 80, 14, 79, 36)
          ..close();
        final capColor = _hair;
        canvas.drawPath(
            crown,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_shade(capColor, 0.12), _shade(capColor, -0.06)],
              ).createShader(const Rect.fromLTWH(20, 7, 60, 30)));
        canvas.drawLine(const Offset(50, 8), const Offset(50, 35),
            Paint()
              ..color = _shade(capColor, -0.12)
              ..strokeWidth = 1);
        final brim = Path()
          ..moveTo(19, 36)
          ..quadraticBezierTo(50, 28, 81, 36)
          ..quadraticBezierTo(84, 41, 79, 42)
          ..quadraticBezierTo(50, 36, 21, 42)
          ..quadraticBezierTo(16, 41, 19, 36)
          ..close();
        canvas.drawPath(brim, Paint()..color = _shade(capColor, -0.14));
        canvas.drawCircle(const Offset(50, 8), 2.6, Paint()..color = _shade(capColor, -0.18));
      case HairStyle.hijab:
        final outer = Path()
          ..moveTo(50, 7)
          ..cubicTo(80, 7, 87, 32, 85, 56)
          ..cubicTo(85, 72, 90, 84, 92, 100)
          ..quadraticBezierTo(50, 108, 8, 100)
          ..cubicTo(10, 84, 15, 72, 15, 56)
          ..cubicTo(13, 32, 20, 7, 50, 7)
          ..close();
        final face = Path()..addOval(Rect.fromCenter(center: const Offset(50, 46), width: 44, height: 50));
        final cloth = Path.combine(PathOperation.difference, outer, face);
        canvas.drawPath(cloth, _coverPaint(const Rect.fromLTWH(8, 7, 84, 100)));
        final fold = Paint()
          ..color = Colors.black.withValues(alpha: 0.16)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
        canvas.drawPath(
            Path()
              ..moveTo(30, 76)
              ..quadraticBezierTo(50, 88, 70, 76),
            fold);
        canvas.drawPath(
            Path()
              ..moveTo(24, 88)
              ..quadraticBezierTo(50, 100, 76, 88),
            fold);
        canvas.drawArc(Rect.fromCenter(center: const Offset(50, 46), width: 46, height: 52),
            math.pi * 1.15, 0.7, false, highlight..color = Colors.white.withValues(alpha: 0.18));
      case HairStyle.ghutra:
      case HairStyle.shemagh:
        _ghutra(canvas, red: avatar.hairStyle == HairStyle.shemagh);
    }
  }

  void _ghutra(Canvas canvas, {required bool red}) {
    final outer = Path()
      ..moveTo(50, 9)
      ..cubicTo(78, 9, 86, 28, 85, 50)
      ..cubicTo(86, 70, 89, 88, 90, 108)
      ..lineTo(64, 108)
      ..lineTo(10, 108)
      ..cubicTo(11, 88, 14, 70, 15, 50)
      ..cubicTo(14, 28, 22, 9, 50, 9)
      ..close();
    final opening = Path()
      ..moveTo(26, 44)
      ..cubicTo(27, 26, 73, 26, 74, 44)
      ..cubicTo(75, 60, 72, 70, 66, 76)
      ..lineTo(62, 112)
      ..lineTo(38, 112)
      ..lineTo(34, 76)
      ..cubicTo(28, 70, 25, 60, 26, 44)
      ..close();
    final cloth = Path.combine(PathOperation.difference, outer, opening);
    canvas.drawPath(cloth, _coverPaint(const Rect.fromLTWH(10, 9, 80, 100)));

    if (red) {
      canvas.save();
      canvas.clipPath(cloth);
      final check = Paint()
        ..color = const Color(0xFFC8323A).withValues(alpha: 0.55)
        ..strokeWidth = 1.1;
      for (double i = -40; i < 140; i += 7.5) {
        canvas.drawLine(Offset(i, 0), Offset(i + 60, 120), check);
        canvas.drawLine(Offset(i + 60, 0), Offset(i, 120), check);
      }
      canvas.restore();
    }

    // طيات
    final fold = Paint()
      ..color = Colors.black.withValues(alpha: 0.10)
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
        Path()
          ..moveTo(20, 60)
          ..quadraticBezierTo(22, 84, 20, 104),
        fold);
    canvas.drawPath(
        Path()
          ..moveTo(80, 60)
          ..quadraticBezierTo(78, 84, 80, 104),
        fold);

    // العقال
    final agal = Paint()
      ..color = const Color(0xFF1A1A1D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2;
    final back = Paint()
      ..color = const Color(0xFF1A1A1D).withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    for (final (cy, w) in const [(21.0, 54.0), (25.5, 56.0)]) {
      final r = Rect.fromCenter(center: Offset(50, cy), width: w, height: 13);
      canvas.drawArc(r, math.pi, math.pi, false, back);
      canvas.drawArc(r, 0, math.pi, false, agal);
    }
    canvas.drawArc(Rect.fromCenter(center: const Offset(50, 21), width: 54, height: 13), math.pi * 1.15,
        0.6, false,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
  }

  Paint _coverPaint(Rect r) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [_shade(_coverColor, 0.05), _coverColor, _shade(_coverColor, -0.10)],
    ).createShader(r);

  // ═══════════════ الكتاب واليدين ═══════════════
  void _bookAndHands(Canvas canvas) {
    final coverColors = [
      const Color(0xFF8C3B2E), const Color(0xFF2E5C8C), const Color(0xFF3F7A4A),
      const Color(0xFF6B4A8C), const Color(0xFFB0762E),
    ];
    final cover = coverColors[(seed + avatar.outfit) % coverColors.length];

    // الأكمام نازلة للكتاب
    for (final side in const [-1.0, 1.0]) {
      final x = 50 + side * 27;
      final p = Path()
        ..moveTo(x - 6 * side, 78)
        ..quadraticBezierTo(x + 3 * side, 92, x - 3 * side, 106)
        ..lineTo(x - 13 * side, 104)
        ..quadraticBezierTo(x - 9 * side, 92, x - 14 * side, 80)
        ..close();
      canvas.drawPath(p, _clothPaint(const Rect.fromLTWH(18, 76, 64, 32), darker: true));
    }

    // الغلاف
    final c = Path()
      ..moveTo(50, 96)
      ..lineTo(25, 92)
      ..lineTo(24, 115)
      ..lineTo(50, 118)
      ..lineTo(76, 115)
      ..lineTo(75, 92)
      ..close();
    canvas.drawPath(c, Paint()..color = cover);

    // الصفحات
    const paper = Color(0xFFFBF4E2);
    final left = Path()
      ..moveTo(50, 95)
      ..quadraticBezierTo(38, 91, 27, 93)
      ..lineTo(26.5, 113)
      ..quadraticBezierTo(38, 111, 50, 115)
      ..close();
    final right = Path()
      ..moveTo(50, 95)
      ..quadraticBezierTo(62, 91, 73, 93)
      ..lineTo(73.5, 113)
      ..quadraticBezierTo(62, 111, 50, 115)
      ..close();
    canvas.drawPath(left, Paint()..color = paper);
    canvas.drawPath(right, Paint()..color = _shade(paper, -0.04));
    final text = Paint()
      ..color = const Color(0xFFB8AC92)
      ..strokeWidth = 0.9;
    for (var i = 0; i < 4; i++) {
      final y = 99.0 + i * 3.6;
      canvas.drawLine(Offset(31, y), Offset(46, y + 0.6), text);
      canvas.drawLine(Offset(54, y + 0.6), Offset(69, y), text);
    }
    canvas.drawLine(const Offset(50, 95), const Offset(50, 115),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.18)
          ..strokeWidth = 1);

    // قلب الصفحة: صفحة تنطوي من اليمين لليسار
    final cycle = (time + _offset * 2.3) % 7.0;
    if (cycle < 0.7) {
      final p = cycle / 0.7;
      final edgeX = 73 - p * 46;
      final lift = math.sin(p * math.pi) * 6;
      final page = Path()
        ..moveTo(50, 95)
        ..quadraticBezierTo((50 + edgeX) / 2, 90 - lift, edgeX, 93 - lift)
        ..lineTo(edgeX, 113 - lift)
        ..quadraticBezierTo((50 + edgeX) / 2, 111 - lift, 50, 115)
        ..close();
      canvas.drawPath(page, Paint()..color = _shade(paper, p < 0.5 ? -0.02 : -0.08));
    }

    // اليدين على طرف الكتاب
    for (final x in const [27.0, 73.0]) {
      canvas.drawCircle(Offset(x, 106), 5, _skinPaint(Rect.fromLTWH(x - 5, 101, 10, 10)));
    }
  }

  // ═══════════════ أدوات ═══════════════
  Paint _skinPaint(Rect r) => Paint()
    ..shader = RadialGradient(
      center: const Alignment(-0.35, -0.45),
      radius: 0.95,
      colors: [_shade(_skin, 0.05), _skin, _shade(_skin, -0.07)],
      stops: const [0, 0.55, 1],
    ).createShader(r);

  Paint _clothPaint(Rect r, {bool darker = false}) {
    final base = darker ? _shade(_cloth, -0.05) : _cloth;
    return Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_shade(base, 0.06), base, _shade(base, -0.07)],
      ).createShader(r);
  }

  @override
  bool shouldRepaint(CharacterPainter old) =>
      old.avatar != avatar ||
      old.pose != pose ||
      old.mood != mood ||
      old.time != time ||
      old.seed != seed;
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
