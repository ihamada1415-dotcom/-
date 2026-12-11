import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'scene_layout.dart';

/// ألوان المكتبة الليلية.
class LibraryPalette {
  static const wallTop = Color(0xFF1E120C);
  static const wallBottom = Color(0xFF35262A);
  static const woodDeep = Color(0xFF2E1D15);
  static const wood = Color(0xFF5A3A27);
  static const woodWarm = Color(0xFF7A4E31);
  static const woodLight = Color(0xFF9C6A43);
  static const floorFar = Color(0xFF34231A);
  static const floorNear = Color(0xFF5B3C29);
  static const lamp = Color(0xFFFFC978);
  static const lampCore = Color(0xFFFFF1D0);
  static const skyTop = Color(0xFF0E1730);
  static const skyBottom = Color(0xFF2A3F6E);
  static const brass = Color(0xFFC99A4B);
}

/// طبقات المشهد المرسومة ثلاثي الأبعاد في Blender (tools/blender/library_scene.py).
/// الترتيب: الغرفة ← لكل صف: الكراسي ← الطاولة ← الشخصيات ← اللمبات والكتب.
class LibraryArt {
  static const background = 'assets/library/bg.jpg';
  static String chairs(int row) => 'assets/library/chairs_$row.png';
  static String table(int row) => 'assets/library/table_$row.png';
  static String props(int row) => 'assets/library/props_$row.png';

  static const backgrounds = ['assets/library/bg_sunset.jpg', 'assets/library/bg_rain.jpg'];

  static List<String> get all => [
        background,
        ...backgrounds,
        for (var r = 0; r < SceneLayout.rows; r++) ...[chairs(r), table(r), props(r)],
      ];

  /// يحمّل الصور مسبقاً عشان ما يومض المشهد أول ما يفتح.
  static Future<void> precache(BuildContext context) =>
      Future.wait([for (final p in all) precacheImage(AssetImage(p), context)]);

  /// طبقة تغطي المشهد كامل.
  static Widget layer(String asset) => Positioned.fill(
        child: IgnorePointer(
          child: Image.asset(
            asset,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            excludeFromSemantics: true,
          ),
        ),
      );
}

/// ضو لمبات المكتب الدافي على الشخصيات (فوقهم، بإضافة لون خفيفة).
class LampGlowPainter extends CustomPainter {
  const LampGlowPainter(this.row, {this.glow = 1});
  final int row;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final s = SceneLayout.scaleOf(row);
    final y = SceneLayout.lampY(row);
    for (final x in SceneLayout.lampXs(row)) {
      final c = Offset(x, y + 4 * s);
      final r = Rect.fromCenter(center: c, width: 150 * s, height: 80 * s);
      canvas.drawOval(
          r,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = RadialGradient(colors: [
              const Color(0xFFFFB45A).withValues(alpha: 0.11 * glow),
              const Color(0xFFFFB45A).withValues(alpha: 0),
            ]).createShader(r));
    }
  }

  @override
  bool shouldRepaint(LampGlowPainter old) => old.row != row || old.glow != glow;
}

class AmbientPainter extends CustomPainter {
  AmbientPainter(this.time);
  final double time;

  static final _dust = List.generate(28, (i) {
    final r = math.Random(i * 97 + 3);
    return (x: r.nextDouble(), y: r.nextDouble(), speed: 0.4 + r.nextDouble(), size: 0.6 + r.nextDouble() * 1.4, phase: r.nextDouble() * 10);
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;

    // توهج خفيف يتنفس حول اللمبات المعلقة (اللمبة نفسها بالرندر)
    for (final p in SceneLayout.pendants) {
      final flicker = 0.92 + 0.08 * math.sin(time * 7.3 + p.dx) * math.sin(time * 3.1);
      final rect = Rect.fromCircle(center: p + const Offset(0, 6), radius: 70);
      canvas.drawCircle(
          rect.center,
          70,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = RadialGradient(colors: [
              LibraryPalette.lamp.withValues(alpha: 0.10 * flicker),
              LibraryPalette.lamp.withValues(alpha: 0),
            ]).createShader(rect));
    }

    // غبار يطفو بالضو
    for (final d in _dust) {
      final t = time * 0.06 * d.speed + d.phase;
      final x = (d.x * w + math.sin(t * 3) * 18) % w;
      final y = 150 + ((d.y + t * 0.25) % 1.0) * (SceneLayout.wallHeight - 60);
      final a = 0.25 + 0.35 * (0.5 + 0.5 * math.sin(t * 5));
      canvas.drawCircle(Offset(x, y), d.size,
          Paint()
            ..blendMode = BlendMode.plus
            ..color = LibraryPalette.lampCore.withValues(alpha: a * 0.45));
    }
  }

  @override
  bool shouldRepaint(AmbientPainter old) => old.time != time;
}

/// تظليل الأطراف (vignette) لعمق سينمائي.
class VignettePainter extends CustomPainter {
  const VignettePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.1),
            radius: 0.95,
            colors: [Colors.transparent, Colors.black.withValues(alpha: 0.45)],
            stops: const [0.6, 1],
          ).createShader(r));
  }

  @override
  bool shouldRepaint(VignettePainter old) => false;
}


/// الشباك بالمشهد (من layout.json).
const sceneWindow = Rect.fromLTRB(139.38, 133.49, 248.98, 339.06);

/// ليلة مطر: خيوط مطر على الشباك، وبرق كل شوي.
class RainPainter extends CustomPainter {
  const RainPainter(this.t);
  final double t;

  static final _drops = List.generate(70, (i) {
    final r = math.Random(i * 7 + 3);
    return (x: r.nextDouble(), speed: 0.55 + r.nextDouble() * 0.6, len: 8 + r.nextDouble() * 14, phase: r.nextDouble());
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / SceneLayout.width, size.height / SceneLayout.height);
    final w = sceneWindow;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndCorners(w,
        topLeft: Radius.circular(w.width / 2), topRight: Radius.circular(w.width / 2)));
    final p = Paint()
      ..strokeWidth = 0.8
      ..strokeCap = StrokeCap.round;
    for (final d in _drops) {
      final y = w.top + ((t * d.speed + d.phase) % 1.0) * (w.height + 30) - 20;
      final x = w.left + d.x * w.width + (y - w.top) * 0.06;
      p.color = const Color(0xFFB9CCE6).withValues(alpha: 0.18 + 0.2 * d.speed / 1.15);
      canvas.drawLine(Offset(x, y), Offset(x + d.len * 0.06, y + d.len), p);
    }
    canvas.restore();
    // برق: ومضتين سريعة كل ~13 ثانية
    final c = t % 13.0;
    final flash = c < 0.08 ? 1.0 : (c > 0.18 && c < 0.26 ? 0.6 : 0.0);
    if (flash > 0) {
      canvas.drawRect(w, Paint()..color = const Color(0xFFDDE8FF).withValues(alpha: 0.55 * flash));
      canvas.drawRect(Offset.zero & const Size(SceneLayout.width, SceneLayout.height),
          Paint()..color = const Color(0xFFB8C8FF).withValues(alpha: 0.06 * flash)..blendMode = BlendMode.plus);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RainPainter old) => old.t != t;
}

/// الغروب: ضو برتقالي دافي جاي من الشباك على الطاولات والشخصيات.
class SunsetGlowPainter extends CustomPainter {
  const SunsetGlowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / SceneLayout.width, size.height / SceneLayout.height);
    const c = Offset(195, 300);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, SceneLayout.width, SceneLayout.height),
      Paint()
        ..blendMode = BlendMode.softLight
        ..shader = RadialGradient(colors: [
          const Color(0xFFFFA45C).withValues(alpha: 0.55),
          const Color(0xFFFF8A4C).withValues(alpha: 0.18),
          const Color(0x00000000),
        ], stops: const [0, 0.5, 1]).createShader(Rect.fromCircle(center: c, radius: 420)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(SunsetGlowPainter old) => false;
}
