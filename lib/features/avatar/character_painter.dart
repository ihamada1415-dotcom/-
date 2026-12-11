import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'avatar_model.dart';
import 'character_atlas.dart';

enum CharacterPose { sitting, standing, walking, cheering }

enum CharacterMood { calm, focused, happy, sad }

/// اتجاه المشي: لجنب، جاي ناحية الكاميرا (يطلع من قدام)، أو رايح عنها (يدخل).
enum WalkDir { side, toward, away }

/// وش تسوي الشخصية وهي جالسة.
enum _Activity { writing, chinRest, heldBook, laptop }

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
    this.sit,
    this.fullBody = false,
    this.facingLeft = false,
    this.forceVector = false,
    this.portrait = false,
    this.walkDir = WalkDir.side,
  }) : super(repaint: CharacterAtlas.instance);

  final WalkDir walkDir;

  /// صورة شخصية (الراس والكتوف) تملى العرض. بس مع صور الـ 3D.
  final bool portrait;

  /// برا المشهد (المحرر، النتيجة): الجسم كامل داخل الصندوق.
  final bool fullBody;

  /// يمشي ناحية اليسار (الصور مرسومة ماشية يمين).
  final bool facingLeft;

  /// يتجاهل صور الـ 3D ويرسم بالفيكتور.
  final bool forceVector;

  final Avatar avatar;
  final CharacterPose pose;
  final CharacterMood mood;
  final double time;

  /// يخلي كل شخصية ترمش وتقلب الصفحة بوقت مختلف، ويحدد هل تقرأ كتاب أو تشتغل على لابتوب.
  final int seed;

  /// بوحدات الرسام: الجسم ما ينرسم تحت هذا الخط (طرف الطاولة البعيد).
  /// الكتاب واللابتوب واليدين يتعدونه لأنهم على الطاولة.
  final double? clipBottom;

  /// 0 = واقف، 1 = جالس، وبينهم أثناء الجلوس والقيام. الافتراضي من [pose].
  final double? sit;

  /// كم ينزل الجسم لما يجلس (بوحدات الرسام).
  static const seatedDrop = 22.0;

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
  Color get _skinShadow => _mix(_shade(_skin, -0.15), const Color(0xFF9A3A38), 0.2);
  Color get _skinLight => _mix(_skin, const Color(0xFFFFEBD6), 0.2);
  Color get _hair => avatar.hairColorValue;
  Outfit get _outfit => avatar.outfitValue;

  /// التيشيرت يبيّن الذراع، إلا مع الحجاب (أكمام طويلة).
  bool get _bareArms => _outfit.kind == OutfitKind.tee && _style != HairStyle.hijab;
  Color get _cloth => _outfit.color;
  HairStyle get _style => avatar.hairStyle;
  bool get _seated => pose == CharacterPose.sitting;
  double get _sitAmount => sit ?? (_seated ? 1.0 : 0.0);
  _Activity get _activity => _Activity.values[seed % _Activity.values.length];
  bool get _laptop => _seated && _activity == _Activity.laptop;
  bool get _softFeatures => !avatar.isBoy;
  bool get _beard => avatar.hasBeard;

  double get _offset => seed * 1.37;
  bool get _blinking => (time + _offset + 2.0) % 4.6 < 0.13;
  double get _breath => math.sin((time + _offset) * 1.9) * 0.45;

  /// كل شوي يرفع عيونه كأنه يفكّر.
  bool get _glancing => _seated && (time + _offset * 3.1) % 11.0 < 1.6;

  /// نزول وميلان الراس حسب الشغل.
  ({double drop, double tilt}) get _headPose {
    if (!_seated) return (drop: 0.0, tilt: 0.0);
    final sway = math.sin((time + _offset) * 0.6) * 0.018;
    final up = _glancing ? 1.0 : 0.0;
    return switch (_activity) {
      _Activity.writing => (drop: 2.8 * (1 - up * 0.7), tilt: 0.05 + sway),
      _Activity.chinRest => (drop: 1.0, tilt: -0.09 + sway * 0.5),
      _Activity.heldBook => (drop: 1.8 * (1 - up * 0.6), tilt: sway),
      _Activity.laptop => (drop: 0.4, tilt: sway),
    };
  }
  double get _walk => math.sin(time * 9.0);

  // ═══════════════ الشخصية الثلاثية الأبعاد (صور Blender) ═══════════════

  /// وش الإطار المناسب الحين.
  String get _frame3d {
    final t = time + _offset;
    switch (pose) {
      case CharacterPose.sitting:
        switch (_activity) {
          case _Activity.writing:
            if (_glancing) return 'writeG';
            return (t * 2.3).floor() % 3 == 0 ? 'write1' : 'write0';
          case _Activity.heldBook:
            if (_glancing) return 'readG';
            return (t / 3.2).floor() % 2 == 0 ? 'read0' : 'read1';
          case _Activity.laptop:
            if (_glancing) return 'laptopG';
            return (t * 5).floor() % 2 == 0 ? 'laptop0' : 'laptop1';
          case _Activity.chinRest:
            return (t / 4.5).floor() % 2 == 0 ? 'chin0' : 'chin1';
        }
      case CharacterPose.standing:
        return _sitAmount > 0.3 ? 'rise' : 'stand';
      case CharacterPose.walking:
        final k = (time * 9 / (2 * math.pi) * 6).floor() % 6;
        return switch (walkDir) {
          WalkDir.side => 'walkS$k',
          WalkDir.toward => 'walkF$k',
          WalkDir.away => 'walkB$k',
        };
      case CharacterPose.cheering:
        return 'cheer${(time * 3.2).floor() % 2}';
    }
  }

  void _paint3d(Canvas canvas, Size size) {
    final atlas = CharacterAtlas.instance;
    final frame = _frame3d;
    canvas.save();
    if (portrait) {
      // الراس والكتوف: من u=18 لـ 82 يملى العرض
      final s = size.width / 64;
      canvas.scale(s, s);
      canvas.translate(-18, 1);
    } else {
      canvas.scale(size.width / 100, size.height / 150);
    }
    if (portrait) {
      // ولا شي
    } else if (fullBody && pose != CharacterPose.sitting) {
      // من فوق الراس (~0) لتحت الجزمة (~196) داخل الصندوق
      const k = 150 / 198;
      canvas.translate(50 * (1 - k), 1);
      canvas.scale(k, k);
    } else {
      // الصور فيها ارتفاع الوقفة الحقيقي، فنلغي رفعة المشهد (standLift)
      if (!atlas.frameHasTable(frame) && clipBottom != null) {
        canvas.clipRect(Rect.fromLTRB(-80, -120, 180, clipBottom!));
      }
      canvas.translate(0, 150 * 0.13 * (1 - _sitAmount));
    }
    atlas.paint(
      canvas,
      avatar,
      frame: frame,
      blink: _blinking && walkDir != WalkDir.away,
      coverColor: _style.isFixedCover ? null : _coverColor,
      flip: facingLeft && pose == CharacterPose.walking && walkDir == WalkDir.side,
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!forceVector && CharacterAtlas.instance.ready) {
      _paint3d(canvas, size);
      return;
    }
    canvas.save();
    canvas.scale(size.width / 100, size.height / 150);

    final bob = pose == CharacterPose.walking ? -_walk.abs() * 1.8 : 0.0;
    canvas.translate(0, bob);
    final drop = seatedDrop * _sitAmount;

    // الجسم والراس (يتقصون عند طرف الطاولة)
    canvas.save();
    final cut = clipBottom ?? (_seated ? tableLine : null);
    if (cut != null) canvas.clipRect(Rect.fromLTRB(-60, -60, 160, cut - bob));
    if (_sitAmount < 0.05) _legs(canvas);
    canvas.translate(0, drop);
    _backLayer(canvas);
    _neck(canvas);
    canvas.save();
    canvas.translate(0, _seated ? _breath * 0.5 : 0);
    _torso(canvas);
    if (pose == CharacterPose.standing || pose == CharacterPose.walking) _armsDown(canvas);
    if (_seated) _upperArmsSeated(canvas);
    canvas.restore();

    final hp = _headPose;
    canvas.save();
    canvas.translate(50, 44);
    canvas.rotate(hp.tilt);
    canvas.translate(-50, -44 + hp.drop);
    _ears(canvas);
    _head(canvas);
    if (_beard) _facialHair(canvas);
    _frontCover(canvas);
    canvas.restore();
    if (pose == CharacterPose.cheering) _armsUp(canvas);
    canvas.restore();

    // الشغل اللي على الطاولة
    if (_seated) {
      switch (_activity) {
        case _Activity.writing:
          _writing(canvas);
        case _Activity.chinRest:
          _chinRest(canvas);
        case _Activity.heldBook:
          _book(canvas);
        case _Activity.laptop:
          _laptopProp(canvas);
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
    canvas.drawPath(path, _roundShade(_cloth, b, light: 0.08, dark: -0.16));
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
    if (_bareArms) {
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

  /// العضد للجالس (بإحداثيات الواقف؛ الكوع ينتهي على الطاولة).
  void _upperArmsSeated(Canvas canvas) {
    for (final side in const [-1.0, 1.0]) {
      final shoulder = Offset(50 + side * 19.4, 55.6);
      final raised = _activity == _Activity.chinRest && side < 0;
      final elbow = raised ? const Offset(36.5, 86.5) : Offset(50 + side * 24.6, 85.5);
      final r = Rect.fromPoints(shoulder, elbow).inflate(6);
      final wide = _outfit.kind == OutfitKind.abaya ? 1.18 : 1.0;
      if (_bareArms) {
        canvas.drawPath(_limb(shoulder, elbow, 9.4, 8.2), _roundShade(_skin, r, light: 0.04, dark: -0.08));
        final sleeve = _limb(shoulder, Offset.lerp(shoulder, elbow, 0.5)!, 10.4, 9.6);
        canvas.drawPath(sleeve, _roundShade(_sleeve, r));
        _rim(canvas, sleeve, alpha: 0.28);
      } else {
        final u = _limb(shoulder, elbow, 9.6 * wide, 8.6 * wide);
        canvas.drawPath(u, _roundShade(_sleeve, r));
        _rim(canvas, u, alpha: 0.28);
      }
    }
  }

  /// الساعد من الكوع لليد (فوق الطاولة).
  void _forearm(Canvas canvas, Offset elbow, Offset wrist) {
    final r = Rect.fromPoints(elbow, wrist).inflate(5);
    if (_bareArms) {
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
            ..color = const Color(0xFFE0605C).withValues(alpha: mood == CharacterMood.happy ? 0.34 : 0.22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4));
    }
    // لمعة الجبهة
    canvas.drawOval(const Rect.fromLTWH(42, 11.5, 10, 5),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6));
    canvas.restore();

    _face(canvas);
    _rim(canvas, face, dx: -0.6, dy: 0.9, alpha: 0.12);
  }

  // ═══════════════ ملامح الوجه ═══════════════
  double get _gazeY => !_seated || _glancing ? (_glancing ? -0.35 : 0.0) : (_laptop ? 0.25 : 0.6);

  void _face(Canvas canvas) {
    final sad = mood == CharacterMood.sad;
    final happy = mood == CharacterMood.happy;

    // الحواجب
    final browColor = _style.isCovering
        ? _mix(const Color(0xFF2B1D16), _skin, 0.15)
        : _mix(_shade(_hair, -0.08), _skin, 0.06);
    for (final side in const [-1.0, 1.0]) {
      final innerLift = sad ? -1.5 : (mood == CharacterMood.focused ? 0.45 : 0.0);
      final thick = _softFeatures ? 1.0 : 1.45;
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
      _eye(canvas, 50 + side * 6.0, 25.4, side, happy: happy, sad: sad);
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

    final outerX = x + side * 3.5, innerX = x - side * 3.2;
    final outerY = y + 0.1 + droop, innerY = y + 0.3;
    final upper = Path()
      ..moveTo(innerX, innerY)
      ..cubicTo(x - side * 1.6, y - 2.9, x + side * 1.5, y - 3.0 + droop * 0.5, outerX, outerY);
    final eye = Path.from(upper)
      ..cubicTo(x + side * 1.5, y + 2.1, x - side * 1.5, y + 2.1, innerX, innerY)
      ..close();

    // بياض العين
    canvas.drawPath(eye, Paint()..color = const Color(0xFFF2ECE6));
    canvas.save();
    canvas.clipPath(eye);
    final iris = _irisTones[(avatar.skin + avatar.hairColor + avatar.hair) % _irisTones.length];
    final ic = Offset(x - side * 0.15, y + 0.1 + _gazeY);
    canvas.drawCircle(
        ic,
        2.25,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, 0.4),
            colors: [_shade(iris, 0.16), iris, _shade(iris, -0.10)],
            stops: const [0, 0.6, 1],
          ).createShader(Rect.fromCircle(center: ic, radius: 2.25)));
    _stroke(canvas, Path()..addOval(Rect.fromCircle(center: ic, radius: 2.15)), const Color(0xFF140C08).withValues(alpha: 0.55), 0.3);
    canvas.drawCircle(ic, 0.95, Paint()..color = const Color(0xFF0E0908));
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
    if (_gazeY > 0.4) {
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
    final lidLine = _gazeY > 0.4
        ? (Path()
          ..moveTo(innerX, innerY)
          ..cubicTo(x - side * 1.6, y - 0.6, x + side * 1.4, y - 0.6, outerX, outerY))
        : upper;
    _stroke(canvas, lidLine, lashColor, _softFeatures ? 1.2 : 0.95);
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
    final lip = _mix(_skin, const Color(0xFFB2404C), _softFeatures ? 0.55 : 0.4);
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
          ..moveTo(36.0, 26)
          ..cubicTo(34.0, 14, 39.4, 4.6, 50.4, 4.4)
          ..cubicTo(61.4, 4.2, 66.6, 13.0, 64.0, 26)
          ..cubicTo(63.4, 22.4, 62.6, 19.4, 61.2, 17.4)
          ..cubicTo(56.8, 17.6, 51.0, 16.6, 46.2, 15.2)
          ..cubicTo(43.4, 17.2, 40.6, 18.4, 38.6, 19.0)
          ..cubicTo(37.4, 21.0, 36.8, 23.4, 36.0, 26)
          ..close();
        _castShadow(canvas, _facePath, p, const Offset(0.4, 1.4));
        canvas.drawPath(p, _hairPaint(p.getBounds()));
        // الجوانب قصيرة (تدريج)
        canvas.save();
        canvas.clipPath(p);
        for (final side in const [-1.0, 1.0]) {
          final r = Rect.fromLTRB(side < 0 ? 34 : 58, 12, side < 0 ? 42 : 66, 27);
          canvas.drawRect(
              r,
              Paint()
                ..shader = ui.Gradient.linear(Offset(side < 0 ? 35 : 65, 0), Offset(side < 0 ? 41.5 : 58.5, 0),
                    [_mix(_hair, _skin, 0.4), _hair.withValues(alpha: 0)]));
        }
        canvas.restore();
        // خصل مرفوعة لفوق ويمين
        for (var k = 0; k < 6; k++) {
          final hx = 39.5 + k * 4.4;
          final hy = 18.0 - math.sin(k / 5 * math.pi) * 2.6;
          final tip = Offset(hx + 7.5 + k * 0.4, 5.6 + k * 0.5 + (k == 0 ? 2 : 0));
          final clump = Path()
            ..moveTo(hx - 2.6, hy)
            ..quadraticBezierTo(hx - 1.0, hy - 7.0, tip.dx, tip.dy)
            ..quadraticBezierTo(hx + 3.6, hy - 4.0, hx + 2.6, hy)
            ..close();
          canvas.drawPath(clump, Paint()..shader = ui.Gradient.linear(Offset(hx, hy), tip, [_shade(_hair, -0.05), _shade(_hair, 0.13)]));
          _stroke(canvas, Path()..moveTo(hx + 2.4, hy - 0.4)..quadraticBezierTo(hx + 3.0, hy - 4.2, tip.dx - 0.6, tip.dy + 0.4),
              _shade(_hair, -0.15).withValues(alpha: 0.7), 0.45);
        }
        _strands(canvas, p, [
          for (var i = 0; i < 6; i++)
            Path()
              ..moveTo(41 + i * 3.6, 7 + i * 0.3)
              ..quadraticBezierTo(46 + i * 3.0, 6.5, 54 + i * 2.2, 9 + i * 0.6),
        ], sheen: const Rect.fromLTWH(44, 6, 14, 4.4));
        for (final side in const [-1.0, 1.0]) {
          canvas.drawPath(
              Path()
                ..moveTo(50 + side * 13.9, 21)
                ..lineTo(50 + side * 12.6, 21)
                ..lineTo(50 + side * 12.9, 28.4)
                ..lineTo(50 + side * 13.7, 27.4)
                ..close(),
              Paint()..color = _mix(_hair, _skin, 0.25));
        }
        _rim(canvas, p, dx: 0.3, dy: 0.7, alpha: 0.22);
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
        // غرّة جانبية
        final bang = Path()
          ..moveTo(48.6, 11.2)
          ..cubicTo(55.4, 12.0, 60.8, 15.6, 62.4, 23.0)
          ..quadraticBezierTo(58.4, 17.8, 52.0, 16.8)
          ..quadraticBezierTo(49.8, 14.8, 48.6, 11.2)
          ..close();
        _castShadow(canvas, _facePath, bang, const Offset(0.2, 1.0), alpha: 0.25);
        canvas.drawPath(bang, Paint()..shader = ui.Gradient.linear(const Offset(49, 11), const Offset(62, 22), [_shade(_hair, 0.1), _shade(_hair, -0.06)]));
        _stroke(canvas, Path()..moveTo(50, 12.4)..quadraticBezierTo(57, 14, 61.2, 20.6), _shade(_hair, -0.14).withValues(alpha: 0.6), 0.4);
        for (var k = 0; k < 3; k++) {
          _stroke(canvas, Path()..moveTo(34.2, 16.0 + k * 9)..quadraticBezierTo(32.2, 19.0 + k * 9, 32.6, 22.4 + k * 9), _hair.withValues(alpha: 0.5), 0.3);
          _stroke(canvas, Path()..moveTo(65.8, 18.0 + k * 9)..quadraticBezierTo(67.8, 21.0 + k * 9, 67.4, 24.4 + k * 9), _hair.withValues(alpha: 0.5), 0.3);
        }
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
        _ghutra(canvas);
    }
  }

  void _cap(Canvas canvas) {
    final c = _coverColor;
    // شعر قصير يطلع من الجوانب
    for (final side in const [-1.0, 1.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(50 + side * 14.0, 17)
            ..quadraticBezierTo(50 + side * 14.8, 23, 50 + side * 13.4, 28.2)
            ..lineTo(50 + side * 12.4, 21)
            ..close(),
          Paint()..color = _shade(_hair, -0.02));
    }
    final crown = Path()
      ..moveTo(34.4, 19.0)
      ..cubicTo(34.0, 9.2, 41.0, 3.4, 50, 3.4)
      ..cubicTo(59.0, 3.4, 66.0, 9.2, 65.6, 19.0)
      ..close();
    canvas.drawPath(crown, _roundShade(c, crown.getBounds(), light: 0.12, dark: -0.15));
    canvas.save();
    canvas.clipPath(crown);
    canvas.drawOval(Rect.fromCenter(center: const Offset(46.5, 10.5), width: 18, height: 13),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    final seam = _shade(c, -0.17);
    _stroke(canvas, Path()..moveTo(50, 3.6)..lineTo(50, 19), seam, 0.5);
    _stroke(canvas, Path()..moveTo(48.4, 3.8)..cubicTo(41, 6, 37.6, 12, 37.4, 19), seam, 0.45);
    _stroke(canvas, Path()..moveTo(51.6, 3.8)..cubicTo(59, 6, 62.4, 12, 62.6, 19), seam, 0.45);
    for (final o in const [Offset(42.4, 9.0), Offset(57.6, 9.0)]) {
      canvas.drawCircle(o, 0.55, Paint()..color = _shade(c, -0.24));
    }
    canvas.restore();
    canvas.drawCircle(const Offset(50, 3.6), 1.1, Paint()..color = _shade(c, -0.12));
    // المظلة (منحنية لتحت)
    final brim = Path()
      ..moveTo(33.2, 17.8)
      ..quadraticBezierTo(50, 14.8, 66.8, 17.8)
      ..cubicTo(69.0, 18.6, 68.8, 22.2, 66.0, 23.0)
      ..quadraticBezierTo(50, 23.8, 34.0, 23.0)
      ..cubicTo(31.2, 22.2, 31.0, 18.6, 33.2, 17.8)
      ..close();
    _castShadow(canvas, _facePath, brim, const Offset(0, 2.4), alpha: 0.55, blur: 1.6);
    canvas.drawPath(brim, _vertical(_shade(c, 0.05), _shade(c, -0.12), brim.getBounds()));
    for (final k in const [1.3, 2.6]) {
      _stroke(canvas, Path()..moveTo(34.6, 18.2 + k)..quadraticBezierTo(50, 15.4 + k * 1.15, 65.4, 18.2 + k), _shade(c, -0.2).withValues(alpha: 0.6), 0.3);
    }
    _stroke(canvas, Path()..moveTo(34.4, 22.8)..quadraticBezierTo(50, 23.8, 65.6, 22.8), const Color(0xFF1A1A1A).withValues(alpha: 0.6), 0.8);
    _stroke(canvas, Path()..moveTo(34.4, 18.2)..quadraticBezierTo(50, 15.4, 65.6, 18.2), Colors.white.withValues(alpha: 0.25), 0.45);
    _rim(canvas, crown, alpha: 0.5);
  }

  void _hijab(Canvas canvas) {
    final c = _coverColor;
    final outer = Path()
      ..moveTo(50, 4.6)
      ..cubicTo(60.6, 4.6, 66.8, 11.6, 66.8, 21.0)
      ..cubicTo(66.8, 30.0, 65.8, 37.6, 63.4, 43.6)
      ..cubicTo(67.6, 46.0, 72.6, 49.4, 74.6, 55.0)
      ..cubicTo(76.2, 60.0, 75.8, 70.0, 73.6, 79.0)
      ..quadraticBezierTo(62.0, 86.0, 50.0, 85.0)
      ..quadraticBezierTo(37.0, 84.0, 26.6, 78.0)
      ..cubicTo(24.2, 69.0, 24.0, 60.0, 25.6, 55.0)
      ..cubicTo(27.6, 49.4, 32.4, 46.0, 36.6, 43.6)
      ..cubicTo(34.2, 37.6, 33.2, 30.0, 33.2, 21.0)
      ..cubicTo(33.2, 11.6, 39.4, 4.6, 50, 4.6)
      ..close();
    final opening = Path()
      ..moveTo(50, 12.0)
      ..cubicTo(57.4, 12.0, 62.0, 17.2, 62.0, 24.0)
      ..cubicTo(62.0, 31.0, 60.4, 36.4, 57.4, 39.8)
      ..cubicTo(55.2, 42.0, 52.6, 43.0, 50, 43.0)
      ..cubicTo(47.4, 43.0, 44.8, 42.0, 42.6, 39.8)
      ..cubicTo(39.6, 36.4, 38.0, 31.0, 38.0, 24.0)
      ..cubicTo(38.0, 17.2, 42.6, 12.0, 50, 12.0)
      ..close();
    final cloth = Path.combine(PathOperation.difference, outer, opening);
    _castShadow(canvas, _facePath, cloth, const Offset(0.3, 0.9), alpha: 0.4, blur: 1.2);
    canvas.drawPath(cloth, _roundShade(c, cloth.getBounds(), light: 0.10, dark: -0.14));
    canvas.save();
    canvas.clipPath(cloth);
    canvas.drawOval(const Rect.fromLTWH(38, 5, 14, 9),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4));
    final fold = _shade(c, -0.2).withValues(alpha: 0.7);
    final hi = _shade(c, 0.14).withValues(alpha: 0.6);
    // الطرف الملفوف من تحت الذقن للكتف
    for (var k = 0; k < 4; k++) {
      _stroke(canvas, Path()..moveTo(60 - k * 1.5, 42 + k * 2.8)..quadraticBezierTo(50.0 - k, 50 + k * 4.0, 30 + k * 0.8, 56 + k * 5), fold, 0.9);
      _stroke(canvas, Path()..moveTo(61 - k * 1.5, 43.4 + k * 2.8)..quadraticBezierTo(51.0 - k, 51.4 + k * 4, 31 + k * 0.8, 57.4 + k * 5), hi, 0.7);
    }
    _stroke(canvas, Path()..moveTo(35.4, 20)..quadraticBezierTo(34.8, 32, 37.6, 42), fold, 0.8);
    _stroke(canvas, Path()..moveTo(64.6, 20)..quadraticBezierTo(65.2, 32, 62.4, 42), fold, 0.8);
    _stroke(canvas, Path()..moveTo(66, 46)..quadraticBezierTo(71, 60, 70, 78), fold, 1.0);
    canvas.restore();
    // طرحة داخلية عند الجبهة
    final band = Path()
      ..moveTo(38.4, 18.4)
      ..cubicTo(40.4, 13.6, 44.6, 12.0, 50, 12.0)
      ..cubicTo(55.4, 12.0, 59.6, 13.6, 61.6, 18.4)
      ..cubicTo(59.2, 15.6, 55.2, 14.2, 50, 14.2)
      ..cubicTo(44.8, 14.2, 40.8, 15.6, 38.4, 18.4)
      ..close();
    canvas.drawPath(band, Paint()..color = _mix(c, const Color(0xFFF1E8DA), 0.5));
    // دبوس
    canvas.drawCircle(const Offset(59.6, 42.2), 0.7, Paint()..color = _mix(c, const Color(0xFFE9DFD0), 0.55));
    canvas.drawCircle(const Offset(59.4, 42.0), 0.25, Paint()..color = Colors.white.withValues(alpha: 0.7));
    _rim(canvas, outer, alpha: 0.42);
  }

  void _ghutra(Canvas canvas) {
    final c = _coverColor;
    final outer = Path()
      ..moveTo(50, 3.0)
      ..cubicTo(56.5, 3.2, 62.6, 5.0, 65.6, 9.2)
      ..cubicTo(67.6, 12.4, 68.0, 17.0, 67.8, 22.6)
      ..cubicTo(67.6, 30, 68.0, 37, 69.4, 43)
      ..cubicTo(73.4, 47, 76.2, 52, 76.8, 58)
      ..lineTo(77.4, 81)
      ..lineTo(60.8, 83.4)
      ..lineTo(39.2, 83.4)
      ..lineTo(22.6, 81)
      ..lineTo(23.2, 58)
      ..cubicTo(23.8, 52, 26.6, 47, 30.6, 43)
      ..cubicTo(32.0, 37, 32.4, 30, 32.2, 22.6)
      ..cubicTo(32.0, 17.0, 32.4, 12.4, 34.4, 9.2)
      ..cubicTo(37.4, 5.0, 43.5, 3.2, 50, 3.0)
      ..close();
    final opening = Path()
      ..moveTo(50, 14.8)
      ..quadraticBezierTo(55.5, 13.4, 60.6, 16.0)
      ..cubicTo(62.2, 19.5, 62.6, 24, 62.4, 28.5)
      ..cubicTo(62.2, 34, 61.0, 38.6, 59.0, 43.0)
      ..cubicTo(58.6, 56, 60.6, 72, 61.8, 96)
      ..lineTo(38.2, 96)
      ..cubicTo(39.4, 72, 41.4, 56, 41.0, 43.0)
      ..cubicTo(39.0, 38.6, 37.8, 34, 37.6, 28.5)
      ..cubicTo(37.4, 24, 37.8, 19.5, 39.4, 16.0)
      ..quadraticBezierTo(44.5, 13.4, 50, 14.8)
      ..close();
    final cloth = Path.combine(PathOperation.difference, outer, opening);
    _castShadow(canvas, _facePath, cloth, const Offset(0.3, 1.0), alpha: 0.38, blur: 1.2);
    canvas.drawPath(cloth, _roundShade(c, cloth.getBounds(), light: 0.0, dark: -0.14));

    canvas.save();
    canvas.clipPath(cloth);
    // ظل تحت العقال
    canvas.drawRect(Rect.fromLTRB(30, 9, 70, 17),
        Paint()..shader = ui.Gradient.linear(const Offset(0, 10), const Offset(0, 17), [Colors.black.withValues(alpha: 0.2), Colors.transparent]));
    // القمة منشور: الجهة اليمين أغمق
    canvas.drawPath(
        Path()
          ..moveTo(50, 3)
          ..lineTo(70, 8)
          ..lineTo(70, 40)
          ..lineTo(61, 17)
          ..lineTo(50, 14.8)
          ..close(),
        Paint()..color = Colors.black.withValues(alpha: 0.07));
    final fold = Colors.black.withValues(alpha: 0.2);
    final hi = Colors.white.withValues(alpha: 0.7);
    for (final side in const [-1.0, 1.0]) {
      _stroke(canvas, Path()..moveTo(50 + side * 14, 18)..cubicTo(50 + side * 16.6, 30, 50 + side * 19, 42, 50 + side * 21, 52)..lineTo(50 + side * 22, 81), fold, 1.0);
      _stroke(canvas, Path()..moveTo(50 + side * 16.2, 22)..cubicTo(50 + side * 18, 34, 50 + side * 21, 46, 50 + side * 23.6, 54)..lineTo(50 + side * 24.6, 81), hi, 0.8);
      _stroke(canvas, Path()..moveTo(50 + side * 11.2, 46)..cubicTo(50 + side * 11.6, 58, 50 + side * 13, 70, 50 + side * 13.4, 82), fold, 0.8);
    }
    // حافة القماش عند الوجه (سماكة)
    canvas.drawPath(
        opening,
        Paint()
          ..color = _shade(c, -0.1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8);
    canvas.drawPath(
        opening,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.4));
    // خط القمة
    _stroke(canvas, Path()..moveTo(49.6, 3.4)..quadraticBezierTo(49.2, 9, 49.6, 14.6), Colors.white.withValues(alpha: 0.55), 0.6);
    _stroke(canvas, Path()..moveTo(50.4, 3.6)..quadraticBezierTo(50.2, 9, 50.4, 14.6), fold, 0.5);
    canvas.restore();
    _rim(canvas, outer, alpha: 0.45);

    // العقال: حبلين، الخلف ما يطلع برا الراس
    const rings = [Rect.fromLTWH(32.7, 7.2, 34.6, 6.0), Rect.fromLTWH(32.3, 9.4, 35.4, 6.0)];
    canvas.save();
    canvas.clipPath(outer);
    for (final r in rings) {
      canvas.drawArc(r, math.pi, math.pi, false,
          Paint()
            ..color = const Color(0xFF101012)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
    canvas.restore();
    for (final r in rings) {
      canvas.drawArc(r.shift(const Offset(0, 1.3)), 0.1, math.pi - 0.2, false,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.3)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8));
    }
    for (final r in rings) {
      canvas.drawArc(r, -0.06, math.pi + 0.12, false,
          Paint()
            ..color = const Color(0xFF151517)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2.2);
      for (var a = 0.15; a < math.pi - 0.1; a += 0.15) {
        final p = Offset(r.center.dx + math.cos(a) * r.width / 2, r.center.dy + math.sin(a) * r.height / 2);
        canvas.drawLine(p + const Offset(-0.5, -0.6), p + const Offset(0.4, 0.3),
            Paint()
              ..color = Colors.white.withValues(alpha: 0.22)
              ..strokeWidth = 0.35);
      }
    }
  }

  /// لحية مرتبة وشنب (أو ظل لحية خفيف).
  void _facialHair(Canvas canvas) {
    final full = _style.isFixedCover || (avatar.skin + avatar.hairColor).isEven;
    final base = _shade(_hair, _style.isCovering ? -0.02 : 0);
    final beard = Path()
      ..moveTo(36.7, 24.0)
      ..cubicTo(36.8, 30.0, 38.0, 35.0, 41.0, 38.8)
      ..cubicTo(43.8, 42.2, 46.8, 43.6, 50, 43.6)
      ..cubicTo(53.2, 43.6, 56.2, 42.2, 59.0, 38.8)
      ..cubicTo(62.0, 35.0, 63.2, 30.0, 63.3, 24.0)
      ..lineTo(61.8, 25.6)
      ..cubicTo(61.6, 30.4, 60.2, 34.2, 57.0, 37.0)
      ..cubicTo(55.4, 38.0, 54.2, 37.6, 53.4, 38.0)
      ..quadraticBezierTo(50, 39.4, 46.6, 38.0)
      ..cubicTo(45.8, 37.6, 44.6, 38.0, 43.0, 37.0)
      ..cubicTo(39.8, 34.2, 38.4, 30.4, 38.2, 25.6)
      ..close();
    final alpha = full ? 1.0 : 0.3;
    canvas.drawPath(
        beard,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, 25), const Offset(0, 44), [
            base.withValues(alpha: alpha * 0.5),
            base.withValues(alpha: alpha),
          ]));
    if (!full) return;
    final rnd = math.Random(avatar.skin * 7 + avatar.hairColor);
    canvas.save();
    canvas.clipPath(beard);
    for (var i = 0; i < 80; i++) {
      final p = Offset(37 + rnd.nextDouble() * 26, 26 + rnd.nextDouble() * 18);
      _stroke(canvas, Path()..moveTo(p.dx, p.dy)..lineTo(p.dx + (p.dx - 50) * 0.03, p.dy + 0.9),
          (i.isEven ? _shade(base, 0.14) : _shade(base, -0.1)).withValues(alpha: 0.6), 0.25);
    }
    canvas.restore();
    final mo = Path()
      ..moveTo(45.4, 36.0)
      ..cubicTo(46.4, 34.0, 48.6, 33.5, 50, 34.1)
      ..cubicTo(51.4, 33.5, 53.6, 34.0, 54.6, 36.0)
      ..cubicTo(53.2, 35.2, 51.4, 35.4, 50, 35.6)
      ..cubicTo(48.6, 35.4, 46.8, 35.2, 45.4, 36.0)
      ..close();
    canvas.drawPath(mo, Paint()..color = base);
    _stroke(canvas, Path()..moveTo(46.6, 34.8)..quadraticBezierTo(48.4, 34.0, 49.6, 34.4), _shade(base, 0.15).withValues(alpha: 0.6), 0.3);
  }

  // ═══════════════ الشغل على الطاولة (إحداثيات مطلقة) ═══════════════
  static const _elbowY = 107.0;

  /// نقطة على شي مسطّح على الطاولة: [u] من -1 لـ 1 بالعرض، [v] من 0 (بعيد) لـ 1 (قريب).
  static Offset _onDesk(double cx, double u, double v, {double half = 15.2, double flare = 2.6}) =>
      Offset(cx + u * (half + v * flare), 107.6 + v * 13.6);

  Path _deskQuad(double cx, double u0, double u1, double v0, double v1, {double half = 15.2}) {
    final a = _onDesk(cx, u0, v0, half: half), b = _onDesk(cx, u1, v0, half: half);
    final c = _onDesk(cx, u1, v1, half: half), d = _onDesk(cx, u0, v1, half: half);
    return Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..lineTo(d.dx, d.dy)
      ..close();
  }

  /// كتاب أو دفتر مفتوح ومسطّح على الطاولة.
  void _openPages(Canvas canvas, double cx, Color cover, {required bool ruled}) {
    final shadow = _deskQuad(cx, -1.06, 1.06, -0.02, 1.08);
    canvas.drawPath(shadow.shift(const Offset(0.6, 1.0)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.4)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));
    canvas.drawPath(_deskQuad(cx, -1.05, 1.05, -0.03, 1.06), Paint()..color = cover);
    for (final side in const [-1.0, 1.0]) {
      final page = _deskQuad(cx, side < 0 ? -1 : 0, side < 0 ? 0 : 1, 0, 1);
      canvas.drawPath(page, Paint()..color = side < 0 ? const Color(0xFFFBF5E8) : const Color(0xFFF4EDDD));
      for (var v = 0.14; v < 0.92; v += 0.105) {
        final a = _onDesk(cx, side < 0 ? -0.92 : 0.1, v), b = _onDesk(cx, side < 0 ? -0.08 : 0.92, v);
        canvas.drawLine(a, b,
            Paint()
              ..color = (ruled ? const Color(0xFF8FB0D8) : const Color(0xFF9C927E)).withValues(alpha: ruled ? 0.55 : 0.6)
              ..strokeWidth = ruled ? 0.22 : 0.42);
      }
    }
    if (ruled) {
      canvas.drawLine(_onDesk(cx, 0.16, 0), _onDesk(cx, 0.16, 1), Paint()..color = const Color(0xFFE07A7A).withValues(alpha: 0.6)..strokeWidth = 0.25);
    }
    // ثنية النص
    final g0 = _onDesk(cx, 0, 0), g1 = _onDesk(cx, 0, 1);
    canvas.drawLine(g0, g1,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.25)
          ..strokeWidth = 1.2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6));
  }

  Color get _propColor {
    const colors = [Color(0xFF7E2F26), Color(0xFF26486E), Color(0xFF2F5E3B), Color(0xFF55396E), Color(0xFF8A5A22), Color(0xFF2B2B33)];
    return colors[(seed + avatar.outfit) % colors.length];
  }

  /// يكتب بالقلم في دفتر، ويده الثانية ماسكة الصفحة.
  void _writing(Canvas canvas) {
    const cx = 51.0;
    final t = time + _offset;
    _openPages(canvas, cx, _propColor, ruled: true);

    // السطور المكتوبة تزيد مع الوقت
    final progress = (t % 36.0) / 36.0 * 7;
    final ink = Paint()
      ..color = const Color(0xFF243466).withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.3;
    Offset tip = _onDesk(cx, 0.2, 0.14);
    for (var li = 0; li <= progress.floor() && li < 7; li++) {
      final v = 0.14 + li * 0.105;
      final end = li < progress.floor() ? 1.0 : progress - li;
      final path = Path();
      for (var k = 0; k <= 24; k++) {
        final f = k / 24;
        if (f > end) break;
        final u = 0.22 + f * 0.68;
        final pt = _onDesk(cx, u, v) + Offset(0, -0.55 + math.sin(f * 40 + li) * 0.32);
        k == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        tip = pt;
      }
      canvas.drawPath(path, ink);
    }
    if (!_glancing) tip += Offset(math.sin(t * 14) * 0.25, math.cos(t * 11) * 0.2);

    // اليد اليسار ماسكة الصفحة
    final lw = const Offset(37.0, 114.0);
    _forearm(canvas, const Offset(25.4, _elbowY), lw);
    _hand(canvas, lw, -math.pi / 2 + 0.3);

    // اليد اليمين تكتب
    final wrist = tip + const Offset(5.0, 3.8);
    _forearm(canvas, const Offset(74.6, _elbowY), wrist);
    // القلم
    final penEnd = tip + const Offset(5.8, -7.8);
    _stroke(canvas, Path()..moveTo(tip.dx, tip.dy)..lineTo(penEnd.dx, penEnd.dy), const Color(0xFF1D2747), 1.0);
    _stroke(canvas, Path()..moveTo(tip.dx + 0.3, tip.dy - 0.4)..lineTo(penEnd.dx + 0.2, penEnd.dy), Colors.white.withValues(alpha: 0.35), 0.25);
    canvas.drawCircle(tip, 0.35, Paint()..color = const Color(0xFFC0C4CC));
    // أصابع ماسكة القلم
    final paint = _roundShade(_skin, Rect.fromCircle(center: tip, radius: 6), light: 0.05, dark: -0.08);
    canvas.drawPath(_limb(tip + const Offset(0.9, -0.6), tip + const Offset(4.4, 1.6), 1.9, 4.6), paint);
    canvas.drawOval(Rect.fromCenter(center: tip + const Offset(4.6, 2.2), width: 5.6, height: 4.4), paint);
    canvas.drawPath(_limb(tip + const Offset(1.4, 0.5), tip + const Offset(3.6, 3.4), 1.5, 1.9), paint);
    _stroke(canvas, Path()..moveTo(tip.dx + 3.0, tip.dy + 0.8)..quadraticBezierTo(tip.dx + 4.6, tip.dy + 1.4, tip.dx + 6.2, tip.dy + 1.0),
        _skinShadow.withValues(alpha: 0.55), 0.35);
  }

  /// يقرأ كتاب مسطّح وخده على يده.
  void _chinRest(Canvas canvas) {
    const cx = 53.0;
    final t = time + _offset;
    _openPages(canvas, cx, _propColor, ruled: false);
    // قلب الصفحة
    final cycle = (t * 1.0 + _offset * 2.3) % 9.0;
    if (cycle < 0.9) {
      final p = cycle / 0.9;
      final lift = math.sin(p * math.pi) * 9;
      final tipU = 1 - p * 2;
      final a = _onDesk(cx, 0, 0), b = _onDesk(cx, 0, 1);
      final c = _onDesk(cx, tipU, 1) + Offset(0, -lift), d = _onDesk(cx, tipU, 0) + Offset(0, -lift);
      canvas.drawPath(
          Path()
            ..moveTo(a.dx, a.dy)
            ..quadraticBezierTo((a.dx + d.dx) / 2, d.dy - 2, d.dx, d.dy)
            ..lineTo(c.dx, c.dy)
            ..quadraticBezierTo((b.dx + c.dx) / 2, c.dy - 2, b.dx, b.dy)
            ..close(),
          Paint()..color = const Color(0xFFFFFAEE));
    }
    // اليد اليمين على الصفحة
    const rw = Offset(65.0, 115.6);
    _forearm(canvas, const Offset(74.6, _elbowY), rw);
    _hand(canvas, rw, math.pi / 2 - 0.35, mirror: -1);

    // اليد اليسار تحت الخد
    const elbow = Offset(36.5, 108.5);
    const wrist = Offset(43.6, 73.0);
    _forearm(canvas, elbow, wrist);
    final fist = Path()..addOval(Rect.fromCenter(center: const Offset(45.0, 67.6), width: 7.2, height: 6.4));
    canvas.save();
    canvas.translate(45, 67.6);
    canvas.rotate(0.35);
    canvas.translate(-45, -67.6);
    canvas.drawPath(fist, _roundShade(_skin, fist.getBounds(), light: 0.06, dark: -0.08));
    for (var k = 0; k < 3; k++) {
      _stroke(canvas, Path()..moveTo(46.6, 65.0 + k * 1.6)..quadraticBezierTo(48.4, 65.4 + k * 1.6, 48.2, 66.6 + k * 1.6), _skinShadow.withValues(alpha: 0.6), 0.35);
    }
    canvas.restore();
  }

  /// كتاب مرفوع، والكوعين على الطاولة.
  void _book(Canvas canvas) {
    final cover = _propColor;
    final b = _breath * 0.4;
    canvas.save();
    canvas.translate(0, 10);

    for (final side in const [-1.0, 1.0]) {
      _forearm(canvas, Offset(50 + side * 24.6, _elbowY - 10), Offset(50 + side * 15.8, 93.2 + b));
    }

    final pages = Path()
      ..moveTo(50, 85.4 + b)
      ..quadraticBezierTo(42, 82.6 + b, 34.6, 84 + b)
      ..lineTo(34.6, 85.6 + b)
      ..lineTo(65.4, 85.6 + b)
      ..lineTo(65.4, 84 + b)
      ..quadraticBezierTo(58, 82.6 + b, 50, 85.4 + b)
      ..close();
    canvas.drawPath(pages, _vertical(const Color(0xFFFFF7E6), const Color(0xFFE3D6BC), pages.getBounds()));

    final cycle = (time + _offset * 2.3) % 7.0;
    if (cycle < 0.8) {
      final p = cycle / 0.8;
      final tipX = 64 - p * 28;
      final lift = math.sin(p * math.pi) * 7;
      canvas.drawPath(
          Path()
            ..moveTo(50, 85.4 + b)
            ..quadraticBezierTo((50 + tipX) / 2, 83 - lift + b, tipX, 84.2 - lift * 0.6 + b)
            ..lineTo(tipX, 85.6 + b)
            ..lineTo(50, 85.6 + b)
            ..close(),
          Paint()..color = const Color(0xFFFFF9EC));
    }

    for (final side in const [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(50, 86 + b)
        ..lineTo(50 + side * 15.8, 84.4 + b)
        ..lineTo(50 + side * 15.4, 105.4)
        ..lineTo(50, 107.2)
        ..close();
      final base = side < 0 ? _shade(cover, 0.04) : _shade(cover, -0.04);
      canvas.drawPath(p, _vertical(_shade(base, 0.05), _shade(base, -0.06), p.getBounds()));
      final inset = Path()
        ..moveTo(50 + side * 2, 87.4 + b)
        ..lineTo(50 + side * 13.8, 86.2 + b)
        ..lineTo(50 + side * 13.5, 103.6)
        ..lineTo(50 + side * 2, 105)
        ..close();
      _stroke(canvas, inset, const Color(0xFFD4AE62).withValues(alpha: 0.55), 0.35);
    }
    canvas.drawPath(
        Path()
          ..moveTo(48.8, 86.2 + b)
          ..lineTo(51.2, 86.2 + b)
          ..lineTo(51.2, 107)
          ..lineTo(48.8, 107)
          ..close(),
        _roundShade(_shade(cover, -0.08), const Rect.fromLTWH(48.8, 86, 2.4, 21)));
    canvas.drawOval(const Rect.fromLTWH(33, 105.6, 34, 3.2),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));
    for (final side in const [-1.0, 1.0]) {
      _grip(canvas, 50 + side * 15.6, 89.6 + b, side);
    }
    canvas.restore();
  }

  /// يد ماسكة طرف الكتاب: ظهر الكف برا الغلاف، والأصابع ملفوفة على الغلاف.
  void _grip(Canvas canvas, double edgeX, double top, double side) {
    final r = Rect.fromLTRB(edgeX - 4, top - 1, edgeX + 5, top + 10);
    final paint = _roundShade(_skin, r, light: 0.05, dark: -0.08);
    final back = Path()
      ..moveTo(edgeX, top - 0.4)
      ..cubicTo(edgeX + side * 3.4, top - 0.6, edgeX + side * 4.6, top + 3, edgeX + side * 4.2, top + 6.4)
      ..cubicTo(edgeX + side * 3.8, top + 8.6, edgeX + side * 1.8, top + 9.4, edgeX, top + 9.0)
      ..close();
    canvas.drawPath(back, paint);
    for (var k = 0; k < 4; k++) {
      final y = top + 0.9 + k * 2.15;
      final len = 3.1 - (k == 3 ? 0.6 : 0) - (k == 0 ? 0.3 : 0);
      canvas.drawRRect(
          RRect.fromLTRBR(side < 0 ? edgeX - 0.4 : edgeX - len, y, side < 0 ? edgeX + len : edgeX + 0.4, y + 1.95, const Radius.circular(1)),
          paint);
      _stroke(canvas, Path()..moveTo(edgeX - side * 0.2, y + 1.95)..lineTo(edgeX - side * (len - 0.6), y + 1.95), _skinShadow.withValues(alpha: 0.5), 0.3);
    }
  }

  /// يكتب على لابتوب (الكفوف ورا الشاشة).
  void _laptopProp(Canvas canvas) {
    final t = time + _offset;
    canvas.save();
    canvas.translate(0, 10.4);
    for (final side in const [-1.0, 1.0]) {
      final jitter = math.sin(t * 17 + side * 2) * 0.35;
      _forearm(canvas, Offset(50 + side * 24.6, _elbowY - 10.4), Offset(50 + side * 12.6 + jitter, 101.5));
    }
    // ضوء الشاشة على الوجه
    canvas.drawOval(
        const Rect.fromLTWH(34, 29, 32, 30),
        Paint()
          ..color = const Color(0xFF8FB7FF).withValues(alpha: 0.12 + 0.02 * math.sin(time * 1.3 + seed))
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
    canvas.drawCircle(const Offset(50, 93.4), 2.2,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6));
    _stroke(canvas, Path()..moveTo(31.4, 82.8)..lineTo(68.6, 82.8), const Color(0xFFCFE0FF).withValues(alpha: 0.7), 0.5);
    canvas.drawRRect(RRect.fromLTRBR(27.6, 105.2, 72.4, 107.4, const Radius.circular(1)),
        _vertical(const Color(0xFF9DA2AA), const Color(0xFF6E737B), const Rect.fromLTWH(27, 105, 46, 3)));
    canvas.drawOval(const Rect.fromLTWH(27, 106.4, 46, 3),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(CharacterPainter old) =>
      old.avatar != avatar ||
      old.pose != pose ||
      old.mood != mood ||
      old.time != time ||
      old.seed != seed ||
      old.clipBottom != clipBottom ||
      old.sit != sit ||
      old.fullBody != fullBody ||
      old.portrait != portrait ||
      old.facingLeft != facingLeft ||
      old.walkDir != walkDir;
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
            fullBody: true,
          ),
        ),
      ),
    );
  }
}


/// صورة الراس والكتوف. مع صور الـ 3D ترسمها مباشرة، وبدونها تكبّر الرسم الفيكتور.
class CharacterPortrait extends StatelessWidget {
  const CharacterPortrait({super.key, required this.avatar, this.zoom = 2.0, this.alignY = -0.9});
  final Avatar avatar;

  /// للفيكتور: كم نكبّر الشخصية الكاملة عشان يبان الراس.
  final double zoom;
  final double alignY;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: CharacterAtlas.instance,
        builder: (_, _) => LayoutBuilder(builder: (_, c) {
          if (CharacterAtlas.instance.ready) {
            return CustomPaint(
              size: Size(c.maxWidth, c.maxHeight),
              painter: CharacterPainter(avatar: avatar, mood: CharacterMood.happy, portrait: true),
            );
          }
          return OverflowBox(
            maxWidth: c.maxWidth * zoom,
            maxHeight: c.maxWidth * zoom * 1.5,
            alignment: Alignment(0, alignY),
            child: Character(avatar: avatar, width: c.maxWidth * zoom, mood: CharacterMood.happy, animate: false),
          );
        }),
      );
}
