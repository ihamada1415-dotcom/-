import 'dart:math' as math;
import 'dart:ui' as ui;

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

/// الخلفية الثابتة: مكتبة كلاسيكية بخشب داكن، رفوف كتب مجلّدة، شباك مقوّس،
/// سلّم، أرضية خشب مصقولة، وسجادة فارسية. تنرسم مرة وحدة (RepaintBoundary).
class LibraryBackdropPainter extends CustomPainter {
  const LibraryBackdropPainter();

  /// مكان الشباك (يستخدمه رسام النجوم).
  static const window = Rect.fromLTWH(140, 46, 110, 214);

  static const _leathers = [
    Color(0xFF5C1F1C), Color(0xFF1F3B2D), Color(0xFF1E2A44), Color(0xFF8A6038), Color(0xFF6E3B1E),
    Color(0xFF221A17), Color(0xFFB9A272), Color(0xFF4A1622), Color(0xFF4B4A2A), Color(0xFF7A2A22),
    Color(0xFF2C3E3A), Color(0xFF5A4630),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    const wallH = SceneLayout.wallHeight;

    // ── الجدار: ألواح جوز داكن ──
    final wall = Rect.fromLTWH(0, 0, w, wallH);
    canvas.drawRect(wall, _vGrad(wall, [const Color(0xFF1E120C), const Color(0xFF2B1A11), const Color(0xFF22140D)]));

    _window(canvas, window);
    _bookcase(canvas, Rect.fromLTWH(0, 16, 128, wallH - 62), 11);
    _bookcase(canvas, Rect.fromLTWH(w - 128, 16, 128, wallH - 62), 23);
    for (final x in [128.0, w - 140]) {
      _pilaster(canvas, Rect.fromLTWH(x, 16, 12, wallH - 62));
    }
    _ladder(canvas, w);

    // كرنيش السقف
    final crown = Rect.fromLTWH(0, 0, w, 16);
    canvas.drawRect(crown, _vGrad(crown, [const Color(0xFF120A06), const Color(0xFF4A2A18), const Color(0xFF2A160C)]));
    for (var x = 2.0; x < w; x += 6) {
      canvas.drawRect(Rect.fromLTWH(x, 9, 3, 4), Paint()..color = const Color(0xFF5C3620));
    }
    canvas.drawLine(const Offset(0, 15.5), Offset(w, 15.5), Paint()..color = const Color(0xFFB07A4A).withValues(alpha: 0.35));

    // ── خزائن تحت (wainscot) ──
    final wains = Rect.fromLTWH(0, wallH - 46, w, 46);
    canvas.drawRect(wains, _vGrad(wains, [const Color(0xFF3A2114), const Color(0xFF1E0F08)]));
    final ledge = Rect.fromLTWH(0, wallH - 50, w, 6);
    canvas.drawRect(ledge, _vGrad(ledge, [const Color(0xFF8C5A36), const Color(0xFF3E2214)]));
    const n = 7;
    final pw = (w - 16) / n;
    for (var i = 0; i < n; i++) {
      final r = Rect.fromLTWH(8 + i * pw + 4, wallH - 38, pw - 8, 30);
      canvas.drawRect(r, _vGrad(r, [const Color(0xFF2A160C), const Color(0xFF452614)]));
      final inner = r.deflate(4);
      canvas.drawRect(inner, _vGrad(inner, [const Color(0xFF4A2A18), const Color(0xFF33190D)]));
      canvas.drawLine(r.topLeft, r.topRight, Paint()..color = Colors.black.withValues(alpha: 0.6));
      canvas.drawLine(r.bottomLeft, r.bottomRight, Paint()..color = const Color(0xFFB07A4A).withValues(alpha: 0.3));
    }

    // ── الأرضية: ألواح مصقولة بمنظور ──
    final floor = Rect.fromLTWH(0, wallH, w, size.height - wallH);
    canvas.drawRect(floor, _vGrad(floor, [const Color(0xFF1C0F09), const Color(0xFF3C2214), const Color(0xFF4E2D1A)], const [0, 0.5, 1]));
    canvas.save();
    canvas.clipRect(floor);
    final vp = Offset(w / 2, wallH - 260);
    final seam = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..strokeWidth = 0.8;
    for (var k = -16; k <= 16; k++) {
      final xb = w / 2 + k * 30.0;
      final dir = Offset(xb, size.height) - vp;
      final t0 = (wallH - vp.dy) / dir.dy;
      canvas.drawLine(vp + dir * t0, Offset(xb, size.height), seam);
    }
    final rnd = math.Random(5);
    var y = wallH + 6.0;
    var gap = 7.0;
    while (y < size.height) {
      // فواصل عرضية متفرقة
      for (var k = -16; k <= 16; k++) {
        if (rnd.nextDouble() > 0.35) continue;
        final xb = w / 2 + k * 30.0;
        final dir = Offset(xb, size.height) - vp;
        final ta = (y - vp.dy) / dir.dy, tb = ((y) - vp.dy) / dir.dy;
        final xa = (vp + dir * ta).dx;
        final xc = (vp + Offset(w / 2 + (k + 1) * 30.0 - vp.dx, size.height - vp.dy) * tb).dx;
        canvas.drawLine(Offset(xa, y), Offset(xc, y), seam);
      }
      gap *= 1.18;
      y += gap;
    }
    // انعكاس الشباك على الأرضية
    canvas.drawOval(Rect.fromCenter(center: Offset(w / 2, wallH + 30), width: 130, height: 50),
        Paint()
          ..color = const Color(0xFF9DB6E8).withValues(alpha: 0.10)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    canvas.restore();
    // ظل الجدار على الأرض
    final sh = Rect.fromLTWH(0, wallH, w, 30);
    canvas.drawRect(sh, _vGrad(sh, [Colors.black.withValues(alpha: 0.5), Colors.transparent]));

    _rug(canvas, size);
    _globe(canvas, const Offset(24, wallH + 6));
    _plant(canvas, Offset(w - 22, wallH + 10));

    // ضباب دافي خفيف (عمق)
    final haze = Rect.fromLTWH(0, 0, w, wallH + 60);
    canvas.drawRect(haze, _vGrad(haze, [const Color(0xFF000000).withValues(alpha: 0.25), Colors.transparent, const Color(0xFFFFB86B).withValues(alpha: 0.03)]));
  }

  void _pilaster(Canvas canvas, Rect r) {
    canvas.drawRect(r, _hGrad(r, [const Color(0xFF5A341E), const Color(0xFF3A2013), const Color(0xFF1E0F08)]));
    final flute = Paint()..color = Colors.black.withValues(alpha: 0.35)..strokeWidth = 1;
    for (final x in [r.left + 3.5, r.center.dx, r.right - 3.5]) {
      canvas.drawLine(Offset(x, r.top + 16), Offset(x, r.bottom - 12), flute);
    }
    final cap = Rect.fromLTWH(r.left - 2, r.top, r.width + 4, 8);
    canvas.drawRect(cap, _vGrad(cap, [const Color(0xFF9A6A40), const Color(0xFF4A2A18)]));
    // شمعدان جداري نحاس
    final c = Offset(r.center.dx, r.top + 92);
    canvas.drawCircle(c, 26,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(colors: [const Color(0xFFFFB45A).withValues(alpha: 0.30), Colors.transparent])
              .createShader(Rect.fromCircle(center: c, radius: 26)));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c + const Offset(0, 6), width: 6, height: 10), const Radius.circular(2)),
        Paint()..color = const Color(0xFFB8893F));
    final shade = Path()
      ..moveTo(c.dx - 3, c.dy - 8)
      ..lineTo(c.dx + 3, c.dy - 8)
      ..lineTo(c.dx + 6, c.dy + 1)
      ..lineTo(c.dx - 6, c.dy + 1)
      ..close();
    canvas.drawPath(shade, _vGrad(shade.getBounds(), [const Color(0xFFFFE2B0), const Color(0xFFE8A85A)]));
  }

  void _bookcase(Canvas canvas, Rect r, int seed) {
    final rnd = math.Random(seed);
    // الظهر
    canvas.drawRect(r, Paint()..color = const Color(0xFF120905));
    const shelfCount = 6;
    final shelfH = r.height / shelfCount;
    final bays = [Rect.fromLTRB(r.left + 5, r.top, r.center.dx - 2, r.bottom), Rect.fromLTRB(r.center.dx + 2, r.top, r.right - 5, r.bottom)];
    for (var sIdx = 0; sIdx < shelfCount; sIdx++) {
      final floorY = r.top + (sIdx + 1) * shelfH - 4;
      for (final bay in bays) {
        var x = bay.left + 1;
        while (x < bay.right - 3) {
          final roll = rnd.nextDouble();
          if (roll < 0.05) {
            // كومة كتب نايمة
            var yy = floorY;
            final sw = 16 + rnd.nextDouble() * 6;
            if (x + sw > bay.right) break;
            for (var k = 0; k < 3 + rnd.nextInt(3); k++) {
              final h = 2.6 + rnd.nextDouble() * 1.6;
              final c = _leathers[rnd.nextInt(_leathers.length)];
              final br = Rect.fromLTWH(x + rnd.nextDouble() * 2, yy - h, sw - rnd.nextDouble() * 3, h);
              canvas.drawRect(br, _vGrad(br, [Color.lerp(c, Colors.white, 0.12)!, Color.lerp(c, Colors.black, 0.35)!]));
              yy -= h;
            }
            x += sw + 1;
            continue;
          }
          if (roll < 0.09) {
            x += 3 + rnd.nextDouble() * 4; // فراغ
            continue;
          }
          final bw = 2.6 + rnd.nextDouble() * 3.4;
          if (x + bw > bay.right - 1) break;
          final bh = shelfH * (0.58 + rnd.nextDouble() * 0.3);
          final c = _leathers[rnd.nextInt(_leathers.length)];
          final lean = roll > 0.97;
          canvas.save();
          if (lean) {
            canvas.translate(x, floorY);
            canvas.rotate(0.22);
            canvas.translate(-x, -floorY);
          }
          final br = Rect.fromLTWH(x, floorY - bh, bw, bh);
          canvas.drawRect(br, _hGrad(br, [Color.lerp(c, Colors.black, 0.35)!, Color.lerp(c, Colors.white, 0.10)!, c, Color.lerp(c, Colors.black, 0.45)!], const [0, 0.3, 0.6, 1]));
          if (rnd.nextDouble() < 0.7) {
            final gold = Paint()..color = const Color(0xFFC9A25C).withValues(alpha: 0.55)..strokeWidth = 0.45;
            canvas.drawLine(Offset(br.left, br.top + 3), Offset(br.right, br.top + 3), gold);
            canvas.drawLine(Offset(br.left, br.bottom - 3), Offset(br.right, br.bottom - 3), gold);
            if (bw > 4 && rnd.nextBool()) {
              canvas.drawRect(Rect.fromLTWH(br.left + 0.8, br.top + bh * 0.3, bw - 1.6, 4), Paint()..color = const Color(0xFFC9A25C).withValues(alpha: 0.35));
            }
          }
          canvas.restore();
          x += bw + (rnd.nextDouble() < 0.2 ? 0.6 : 0.15) + (lean ? 3 : 0);
        }
      }
      // ظل الرف اللي فوق
      final top = floorY - shelfH + 4;
      final shade = Rect.fromLTRB(r.left, top, r.right, top + shelfH * 0.45);
      canvas.drawRect(shade, _vGrad(shade, [Colors.black.withValues(alpha: 0.7), Colors.transparent]));
      // لوح الرف
      final board = Rect.fromLTRB(r.left, floorY, r.right, floorY + 4);
      canvas.drawRect(board, _vGrad(board, [const Color(0xFF8C5A36), const Color(0xFF3E2214)]));
    }
    // إطار الخزانة
    final frame = Paint()..shader = ui.Gradient.linear(r.topLeft, r.topRight, [const Color(0xFF5A341E), const Color(0xFF2A160C)]);
    canvas.drawRect(Rect.fromLTWH(r.left, r.top, 5, r.height), frame);
    canvas.drawRect(Rect.fromLTWH(r.right - 5, r.top, 5, r.height), frame);
    canvas.drawRect(Rect.fromLTWH(r.center.dx - 2, r.top, 4, r.height), frame);
    // الضوء يخف كل ما طلعنا فوق
    canvas.drawRect(r, _vGrad(r, [Colors.black.withValues(alpha: 0.45), Colors.transparent, Colors.black.withValues(alpha: 0.12)], const [0, 0.55, 1]));
  }

  void _window(Canvas canvas, Rect r) {
    final arch = Path()
      ..moveTo(r.left, r.bottom)
      ..lineTo(r.left, r.top + r.width / 2)
      ..arcToPoint(Offset(r.right, r.top + r.width / 2), radius: Radius.circular(r.width / 2))
      ..lineTo(r.right, r.bottom)
      ..close();
    // إطار عميق
    final outer = arch.shift(Offset.zero);
    canvas.drawPath(
        Path()
          ..addRect(r.inflate(8))
          ..fillType = PathFillType.evenOdd,
        Paint()..color = Colors.transparent);
    canvas.save();
    canvas.clipPath(outer);
    // السما
    canvas.drawRect(r, _vGrad(r, [const Color(0xFF070B18), const Color(0xFF14213F), const Color(0xFF2A3A62)], const [0, 0.6, 1]));
    // القمر
    final moon = Offset(r.left + r.width * 0.68, r.top + 58);
    canvas.drawCircle(moon, 46,
        Paint()..shader = RadialGradient(colors: [const Color(0xFFBFD0FF).withValues(alpha: 0.25), Colors.transparent]).createShader(Rect.fromCircle(center: moon, radius: 46)));
    canvas.drawCircle(moon, 11, Paint()..shader = RadialGradient(center: const Alignment(-0.3, -0.3), colors: [const Color(0xFFFFFBEF), const Color(0xFFD9D6C6)]).createShader(Rect.fromCircle(center: moon, radius: 11)));
    for (final (o, rr) in [(const Offset(-3, -2), 2.2), (const Offset(3, 3), 1.6), (const Offset(-1, 5), 1.1)]) {
      canvas.drawCircle(moon + o, rr, Paint()..color = const Color(0xFFB9B5A4).withValues(alpha: 0.5));
    }
    // غيوم خفيفة
    canvas.drawOval(Rect.fromLTWH(r.left - 10, r.top + 92, 90, 14), Paint()..color = const Color(0xFF3A4A72).withValues(alpha: 0.35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    // مدينة بعيدة
    final rnd = math.Random(3);
    var x = r.left;
    while (x < r.right) {
      final bw = 8 + rnd.nextDouble() * 14;
      final bh = 30 + rnd.nextDouble() * 60;
      final b = Rect.fromLTWH(x, r.bottom - bh, bw, bh);
      canvas.drawRect(b, _vGrad(b, [const Color(0xFF101830), const Color(0xFF0A0F20)]));
      for (var wy = b.top + 4; wy < b.bottom - 4; wy += 5) {
        for (var wx = b.left + 2; wx < b.right - 2; wx += 4) {
          if (rnd.nextDouble() < 0.18) {
            canvas.drawRect(Rect.fromLTWH(wx, wy, 1.4, 1.8), Paint()..color = const Color(0xFFFFD58A).withValues(alpha: 0.5 + rnd.nextDouble() * 0.4));
          }
        }
      }
      x += bw + 1;
    }
    // ضباب المدينة
    final fog = Rect.fromLTWH(r.left, r.bottom - 70, r.width, 70);
    canvas.drawRect(fog, _vGrad(fog, [Colors.transparent, const Color(0xFF3A4E80).withValues(alpha: 0.35)]));
    // انعكاس الزجاج
    canvas.drawPath(
        Path()
          ..moveTo(r.left + 10, r.top + 120)
          ..lineTo(r.left + 40, r.top + 60)
          ..lineTo(r.left + 52, r.top + 60)
          ..lineTo(r.left + 22, r.top + 120)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: 0.05));
    canvas.restore();

    // الخشب حول الشباك + القضبان
    final mull = Paint()
      ..color = const Color(0xFF241309)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    canvas.drawLine(Offset(r.center.dx, r.top), Offset(r.center.dx, r.bottom), mull);
    for (var k = 1; k <= 3; k++) {
      final yy = r.top + r.width / 2 + k * (r.height - r.width / 2) / 4;
      canvas.drawLine(Offset(r.left, yy), Offset(r.right, yy), mull..strokeWidth = 1.6);
    }
    canvas.drawArc(Rect.fromCenter(center: Offset(r.center.dx, r.top + r.width / 2), width: r.width * 0.55, height: r.width * 0.55), math.pi, math.pi, false, mull);
    canvas.drawPath(outer, Paint()..color = const Color(0xFF3A2013)..style = PaintingStyle.stroke..strokeWidth = 7);
    canvas.drawPath(outer, Paint()..color = const Color(0xFF8C5A36).withValues(alpha: 0.5)..style = PaintingStyle.stroke..strokeWidth = 1);
    // العتبة
    final sill = Rect.fromLTWH(r.left - 10, r.bottom, r.width + 20, 7);
    canvas.drawRect(sill, _vGrad(sill, [const Color(0xFF9A6A40), const Color(0xFF3A2013)]));

    // ستاير مخمل
    for (final side in [-1.0, 1.0]) {
      final edgeX = side < 0 ? r.left - 2 : r.right + 2;
      final outerX = side < 0 ? r.left - 26 : r.right + 26;
      final c = Path()
        ..moveTo(outerX, r.top - 22)
        ..lineTo(edgeX + side * -4, r.top - 22)
        ..quadraticBezierTo(edgeX + side * 6, r.top + 110, edgeX - side * 2, r.top + 150)
        ..quadraticBezierTo(edgeX - side * 4, r.top + 190, edgeX + side * 2, r.bottom + 30)
        ..lineTo(outerX, r.bottom + 30)
        ..close();
      final b = c.getBounds();
      final folds = <Color>[];
      for (var k = 0; k < 7; k++) {
        folds.add(k.isEven ? const Color(0xFF4A1218) : const Color(0xFF2A070B));
      }
      canvas.drawPath(c, Paint()..shader = ui.Gradient.linear(b.centerLeft, b.centerRight, folds, [for (var k = 0; k < 7; k++) k / 6]));
      // الرباط
      final tie = Offset((edgeX + outerX) / 2 + side * 3, r.top + 150);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: tie, width: 24, height: 5), const Radius.circular(2.5)), Paint()..color = const Color(0xFFB8893F));
    }
    // البيت فوق الستاير
    final val = Rect.fromLTWH(r.left - 30, r.top - 28, r.width + 60, 12);
    canvas.drawRRect(RRect.fromRectAndRadius(val, const Radius.circular(3)), _vGrad(val, [const Color(0xFFB8893F), const Color(0xFF6A4A1E)]));
  }

  void _ladder(Canvas canvas, double w) {
    final rail = Paint()..color = const Color(0xFFC79A4E)..strokeWidth = 1.6;
    canvas.drawLine(Offset(w - 128, 30), Offset(w, 30), rail);
    final top = Offset(w - 52, 30), bottom = Offset(w - 30, SceneLayout.wallHeight + 4);
    final side = Paint()
      ..shader = ui.Gradient.linear(top, bottom, [const Color(0xFF7A4A2A), const Color(0xFF4A2A16)])
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(top, bottom, side);
    canvas.drawLine(top + const Offset(20, 0), bottom + const Offset(20, 0), side);
    for (var k = 1; k < 12; k++) {
      final t = k / 12;
      final p = Offset.lerp(top, bottom, t)!;
      canvas.drawLine(p, p + const Offset(20, 0), Paint()..color = const Color(0xFF6A3E22)..strokeWidth = 1.8);
    }
    canvas.drawCircle(top + const Offset(0, -1), 2.2, Paint()..color = const Color(0xFFC79A4E));
    canvas.drawCircle(top + const Offset(20, -1), 2.2, Paint()..color = const Color(0xFFC79A4E));
    // ظل السلّم على الكتب
    canvas.drawLine(top + const Offset(4, 0), bottom + const Offset(6, -6),
        Paint()..color = Colors.black.withValues(alpha: 0.25)..strokeWidth = 5..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
  }

  void _rug(Canvas canvas, Size size) {
    const top = SceneLayout.wallHeight + 78;
    final w = size.width;
    final rug = Path()
      ..moveTo(60, top)
      ..lineTo(w - 60, top)
      ..lineTo(w + 30, size.height + 20)
      ..lineTo(-30, size.height + 20)
      ..close();
    canvas.drawPath(rug.shift(const Offset(0, 3)), Paint()..color = Colors.black.withValues(alpha: 0.4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawPath(rug, _vGrad(rug.getBounds(), [const Color(0xFF3A1616), const Color(0xFF55201E)]));
    canvas.save();
    canvas.clipPath(rug);
    // حدود متداخلة
    Path inset(double d) {
      final t = d / (size.height + 20 - top);
      return Path()
        ..moveTo(60 + d * 1.6, top + d * 0.7)
        ..lineTo(w - 60 - d * 1.6, top + d * 0.7)
        ..lineTo(w + 30 - d * 1.6 - t, size.height + 20)
        ..lineTo(-30 + d * 1.6, size.height + 20)
        ..close();
    }

    canvas.drawPath(inset(6), Paint()..color = const Color(0xFF1C2238)..style = PaintingStyle.stroke..strokeWidth = 7);
    canvas.drawPath(inset(6), Paint()..color = const Color(0xFFC9A25C).withValues(alpha: 0.35)..style = PaintingStyle.stroke..strokeWidth = 0.8);
    canvas.drawPath(inset(14), Paint()..color = const Color(0xFFC9A25C).withValues(alpha: 0.3)..style = PaintingStyle.stroke..strokeWidth = 0.8);
    // نقشة: معيّنات صغيرة في الإطار
    for (var x = 70.0; x < w - 60; x += 9) {
      final c = Offset(x, top + 4.2);
      canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - 2)
            ..lineTo(c.dx + 2.4, c.dy)
            ..lineTo(c.dx, c.dy + 2)
            ..lineTo(c.dx - 2.4, c.dy)
            ..close(),
          Paint()..color = const Color(0xFFB88A4A).withValues(alpha: 0.28));
    }
    // ميدالية بالنص
    final mc = Offset(w / 2, top + 130);
    for (var k = 0; k < 4; k++) {
      final rw = 150.0 - k * 34, rh = 70.0 - k * 16;
      canvas.drawPath(
          Path()
            ..moveTo(mc.dx, mc.dy - rh)
            ..lineTo(mc.dx + rw, mc.dy)
            ..lineTo(mc.dx, mc.dy + rh)
            ..lineTo(mc.dx - rw, mc.dy)
            ..close(),
          Paint()
            ..color = [const Color(0xFF1C2238), const Color(0xFF8A2A24), const Color(0xFFB88A4A), const Color(0xFF1C2238)][k].withValues(alpha: 0.2)
            ..style = k == 2 ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = 1);
    }
    // نسيج
    final rnd = math.Random(9);
    for (var i = 0; i < 260; i++) {
      final p = Offset(rnd.nextDouble() * w, top + rnd.nextDouble() * (size.height - top));
      canvas.drawCircle(p, 0.6, Paint()..color = (i.isEven ? Colors.black : const Color(0xFFE0B080)).withValues(alpha: 0.06));
    }
    canvas.restore();
    // هدب
    for (var x = 62.0; x < w - 60; x += 2.2) {
      canvas.drawLine(Offset(x, top), Offset(x, top - 3), Paint()..color = const Color(0xFFD9C8A0).withValues(alpha: 0.5)..strokeWidth = 0.6);
    }
  }

  void _globe(Canvas canvas, Offset base) {
    // حامل خشب
    final legs = Paint()..color = const Color(0xFF4A2A16)..strokeWidth = 2.2..strokeCap = StrokeCap.round;
    canvas.drawLine(base + const Offset(-10, 0), base + const Offset(0, -18), legs);
    canvas.drawLine(base + const Offset(10, 0), base + const Offset(0, -18), legs);
    canvas.drawLine(base + const Offset(0, 0), base + const Offset(0, -18), legs);
    final c = base + const Offset(0, -34);
    canvas.drawCircle(c, 15, Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.4), colors: [const Color(0xFFD9C48E), const Color(0xFF9A7A44), const Color(0xFF4A3418)]).createShader(Rect.fromCircle(center: c, radius: 15)));
    // قارات تقريبية
    for (final (o, rw, rh) in [(const Offset(-5, -4), 8.0, 6.0), (const Offset(4, 3), 6.0, 8.0), (const Offset(-2, 7), 4.0, 3.0)]) {
      canvas.drawOval(Rect.fromCenter(center: c + o, width: rw, height: rh), Paint()..color = const Color(0xFF6A5A2A).withValues(alpha: 0.6));
    }
    canvas.drawArc(Rect.fromCircle(center: c, radius: 17), -2.4, 4.4, false, Paint()..color = const Color(0xFFC79A4E)..style = PaintingStyle.stroke..strokeWidth = 1.4);
  }

  void _plant(Canvas canvas, Offset base) {
    final pot = Path()
      ..moveTo(base.dx - 11, base.dy - 20)
      ..lineTo(base.dx + 11, base.dy - 20)
      ..lineTo(base.dx + 8, base.dy)
      ..lineTo(base.dx - 8, base.dy)
      ..close();
    canvas.drawPath(pot, _hGrad(pot.getBounds(), [const Color(0xFFD9B06A), const Color(0xFF9A7432), const Color(0xFF4A3414)]));
    canvas.drawRect(Rect.fromLTWH(base.dx - 12, base.dy - 22, 24, 3), Paint()..color = const Color(0xFFB8893F));
    final rnd = math.Random(4);
    for (var i = 0; i < 14; i++) {
      final a = -math.pi / 2 + (rnd.nextDouble() - 0.5) * 1.9;
      final len = 26 + rnd.nextDouble() * 30;
      final start = base + Offset((rnd.nextDouble() - 0.5) * 6, -22);
      final tip = start + Offset(math.cos(a), math.sin(a)) * len;
      canvas.drawLine(start, tip, Paint()..color = const Color(0xFF2E3A1E)..strokeWidth = 0.8);
      final leafC = Offset.lerp(start, tip, 0.85)!;
      canvas.save();
      canvas.translate(leafC.dx, leafC.dy);
      canvas.rotate(a + math.pi / 2);
      final leaf = Path()
        ..moveTo(0, -9)
        ..quadraticBezierTo(7, -2, 0, 8)
        ..quadraticBezierTo(-7, -2, 0, -9)
        ..close();
      final g = i.isEven ? const Color(0xFF3E5E2C) : const Color(0xFF2C4620);
      canvas.drawPath(leaf, _hGrad(leaf.getBounds(), [Color.lerp(g, Colors.white, 0.12)!, g, Color.lerp(g, Colors.black, 0.4)!]));
      canvas.drawLine(const Offset(0, -8), const Offset(0, 7), Paint()..color = Colors.black.withValues(alpha: 0.25)..strokeWidth = 0.5);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(LibraryBackdropPainter old) => false;
}

List<double>? _even(List<Color> colors, List<double>? stops) =>
    stops ?? (colors.length == 2 ? null : [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)]);

Paint _hGrad(Rect r, List<Color> colors, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.linear(r.centerLeft, r.centerRight, colors, _even(colors, stops));

Paint _vGrad(Rect r, List<Color> colors, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, colors, _even(colors, stops));

const _mahoganyLight = Color(0xFF8E4F2E);
const _mahogany = Color(0xFF5E2F1B);
const _mahoganyDeep = Color(0xFF2E140B);
const _leather = Color(0xFF6E2026);
const _leatherDeep = Color(0xFF3A0E13);
const _deskLeather = Color(0xFF2C4A37);
const _gold = Color(0xFFD1A85C);

/// كراسي جلد عنابي بأزرار وإطار خشب ومسامير نحاس (لصف واحد)، ورا الشخصيات.
class ChairsPainter extends CustomPainter {
  const ChairsPainter(this.row);
  final int row;

  @override
  void paint(Canvas canvas, Size size) {
    final s = SceneLayout.scaleOf(row);
    final bottom = SceneLayout.tableTop(row) + 2;
    for (var i = 0; i < SceneLayout.seatsPerRow; i++) {
      final cx = SceneLayout.seatX(row * SceneLayout.seatsPerRow + i);
      _chair(canvas, cx, bottom, s);
    }
  }

  void _chair(Canvas canvas, double cx, double bottom, double s) {
    final w = 47 * s;
    final top = bottom - 42 * s;
    final l = cx - w / 2, r = cx + w / 2;

    // ظل الكرسي على الجدار/الأرض ورا
    canvas.drawRRect(
        RRect.fromLTRBR(l - 2 * s, top + 4 * s, r + 2 * s, bottom, Radius.circular(10 * s)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * s));

    // الإطار الخشب بظهر جملي
    final frame = Path()
      ..moveTo(l, bottom)
      ..lineTo(l, top + 12 * s)
      ..cubicTo(l, top + 4 * s, l + 6 * s, top + 1 * s, cx - 12 * s, top + 2.5 * s)
      ..quadraticBezierTo(cx, top - 3 * s, cx + 12 * s, top + 2.5 * s)
      ..cubicTo(r - 6 * s, top + 1 * s, r, top + 4 * s, r, top + 12 * s)
      ..lineTo(r, bottom)
      ..close();
    final fb = frame.getBounds();
    canvas.drawPath(frame, _hGrad(fb, [_mahoganyLight, _mahogany, _mahogany, _mahoganyDeep], [0, 0.3, 0.7, 1]));
    canvas.drawPath(
        Path()
          ..moveTo(l + 1.5 * s, top + 11 * s)
          ..cubicTo(l + 1.5 * s, top + 5 * s, l + 7 * s, top + 2.4 * s, cx - 12 * s, top + 3.8 * s)
          ..quadraticBezierTo(cx, top - 1.6 * s, cx + 12 * s, top + 3.8 * s),
        Paint()
          ..color = const Color(0xFFE8B98A).withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9 * s);

    // الجلد
    final inset = 4.2 * s;
    final panel = Path()
      ..moveTo(l + inset, bottom)
      ..lineTo(l + inset, top + 13 * s)
      ..cubicTo(l + inset, top + 8 * s, l + 8 * s, top + 6 * s, cx - 11 * s, top + 7 * s)
      ..quadraticBezierTo(cx, top + 2.4 * s, cx + 11 * s, top + 7 * s)
      ..cubicTo(r - 8 * s, top + 6 * s, r - inset, top + 8 * s, r - inset, top + 13 * s)
      ..lineTo(r - inset, bottom)
      ..close();
    final pb = panel.getBounds();
    canvas.drawPath(panel, _hGrad(pb, [const Color(0xFF8A2E33), _leather, _leather, _leatherDeep], [0, 0.35, 0.65, 1]));
    canvas.save();
    canvas.clipPath(panel);
    // أزرار التنجيد بشكل معيّن
    final dx = 9.0 * s, dy = 8.0 * s;
    final buttons = <Offset>[];
    for (var k = 0; k < 7; k++) {
      final y = top + 11 * s + k * dy;
      final shift = k.isEven ? 0.0 : dx / 2;
      for (var x = cx - 2 * dx + shift; x <= cx + 2 * dx + 0.1; x += dx) {
        buttons.add(Offset(x, y));
      }
    }
    final crease = Paint()
      ..color = _leatherDeep.withValues(alpha: 0.75)
      ..strokeWidth = 0.7 * s
      ..style = PaintingStyle.stroke;
    final sheen = Paint()
      ..color = const Color(0xFFE0898A).withValues(alpha: 0.22)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.6 * s);
    for (final b in buttons) {
      // الجلد منفوخ بين الأزرار
      canvas.drawOval(Rect.fromCenter(center: b + Offset(-1.4 * s, -dy / 2 + 0.6 * s), width: 5 * s, height: 3 * s), sheen);
      canvas.drawLine(b, b + Offset(dx / 2, dy), crease);
      canvas.drawLine(b, b + Offset(-dx / 2, dy), crease);
    }
    for (final b in buttons) {
      canvas.drawCircle(b, 1.1 * s, Paint()..color = _leatherDeep);
      canvas.drawCircle(b - Offset(0.3 * s, 0.3 * s), 0.45 * s, Paint()..color = const Color(0xFFB7585C).withValues(alpha: 0.8));
    }
    // يغمق تحت عند الطاولة
    canvas.drawRect(pb, _vGrad(pb, [Colors.transparent, Colors.transparent, Colors.black.withValues(alpha: 0.45)], const [0, 0.55, 1]));
    canvas.restore();

    // مسامير نحاس على حافة الجلد
    final metrics = panel.computeMetrics().first;
    final brass = Paint()..color = const Color(0xFFC9A05A);
    final shine = Paint()..color = const Color(0xFFFFF0C8).withValues(alpha: 0.85);
    for (var d = 0.0; d < metrics.length; d += 2.6 * s) {
      final t = metrics.getTangentForOffset(d);
      if (t == null || t.position.dy > bottom - 1) continue;
      canvas.drawCircle(t.position, 0.75 * s, brass);
      canvas.drawCircle(t.position - Offset(0.25 * s, 0.25 * s), 0.28 * s, shine);
    }
  }

  @override
  bool shouldRepaint(ChairsPainter old) => old.row != row;
}

/// طاولة قراءة ماهوجني لصف واحد: سطح مصقول، جلد أخضر قدام كل كرسي، حافة
/// ومريلة بحشوات، وأرجل مخروطة. ينرسم قبل الشخصيات.
class TablePainter extends CustomPainter {
  const TablePainter(this.row, {this.lampGlow = 1});
  final int row;
  final double lampGlow;

  @override
  void paint(Canvas canvas, Size size) {
    final s = SceneLayout.scaleOf(row);
    final top = SceneLayout.tableTop(row);
    final l = SceneLayout.tableLeft(row);
    final r = SceneLayout.tableRight(row);
    final depth = SceneLayout.tableDepth(row);
    final flare = SceneLayout.tableFlare(row);
    final near = top + depth;
    final edge = 4 * s;
    final apronH = 16 * s;
    final apronTop = near + edge;
    final apronBottom = apronTop + apronH;
    final floor = apronBottom + 38 * s;

    // ظل على الأرض
    canvas.drawOval(
      Rect.fromLTRB(l - 10 * s, floor - 16 * s, r + 10 * s, floor + 8 * s),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.4)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * s),
    );

    // الأرجل الخلفية (أغمق وأقصر)
    for (final x in [l + 16 * s, r - 16 * s]) {
      _leg(canvas, x, apronBottom - 6 * s, floor - 10 * s, s * 0.8, dark: true);
    }
    // الأرجل الأمامية
    for (final x in [l - flare + 12 * s, (l + r) / 2, r + flare - 12 * s]) {
      _leg(canvas, x, apronBottom, floor, s);
    }

    // المريلة (الواجهة)
    final apron = Rect.fromLTRB(l - flare + 2 * s, apronTop, r + flare - 2 * s, apronBottom);
    canvas.drawRect(apron, _vGrad(apron, [const Color(0xFF4A2414), _mahoganyDeep]));
    // حشوات قدام كل كرسي
    for (var i = 0; i < SceneLayout.seatsPerRow; i++) {
      final cx = SceneLayout.seatX(row * SceneLayout.seatsPerRow + i);
      final pr = Rect.fromCenter(center: Offset(cx, apron.center.dy - 0.5 * s), width: 40 * s, height: apronH - 6 * s);
      canvas.drawRect(pr, _vGrad(pr, [const Color(0xFF3A1A0E), const Color(0xFF552A17)]));
      canvas.drawLine(pr.topLeft, pr.topRight, Paint()..color = Colors.black.withValues(alpha: 0.5)..strokeWidth = 0.8 * s);
      canvas.drawLine(pr.bottomLeft, pr.bottomRight, Paint()..color = const Color(0xFFB0714A).withValues(alpha: 0.45)..strokeWidth = 0.7 * s);
      // مقبض درج نحاس
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: pr.center, width: 7 * s, height: 1.6 * s), Radius.circular(0.8 * s)),
          Paint()..color = const Color(0xFFC9A05A));
      canvas.drawLine(pr.center + Offset(-3 * s, -0.3 * s), pr.center + Offset(3 * s, -0.3 * s),
          Paint()..color = const Color(0xFFFFF0C8).withValues(alpha: 0.7)..strokeWidth = 0.4 * s);
    }
    // حلية تحت المريلة
    canvas.drawRect(Rect.fromLTRB(apron.left - 1 * s, apronBottom - 2 * s, apron.right + 1 * s, apronBottom),
        Paint()..color = const Color(0xFF6E3820));
    canvas.drawLine(Offset(apron.left, apronBottom - 2 * s), Offset(apron.right, apronBottom - 2 * s),
        Paint()..color = const Color(0xFFC98A5C).withValues(alpha: 0.5)..strokeWidth = 0.6 * s);

    // سماكة الحافة القريبة
    final lip = Rect.fromLTRB(l - flare, near, r + flare, apronTop);
    canvas.drawRRect(RRect.fromRectAndCorners(lip, bottomLeft: Radius.circular(2 * s), bottomRight: Radius.circular(2 * s)),
        _vGrad(lip, [const Color(0xFF9A5A36), const Color(0xFF5A2C18)]));

    // السطح
    final surface = Path()
      ..moveTo(l, top)
      ..lineTo(r, top)
      ..lineTo(r + flare, near)
      ..lineTo(l - flare, near)
      ..close();
    final sb = surface.getBounds();
    canvas.drawPath(surface, _vGrad(sb, [const Color(0xFF4A2414), const Color(0xFF7A3F23), const Color(0xFF8C4B2B)], const [0, 0.6, 1]));
    canvas.save();
    canvas.clipPath(surface);
    // عروق الخشب
    final rnd = math.Random(row * 31 + 7);
    for (var k = 0; k < 26; k++) {
      final y = top + rnd.nextDouble() * depth;
      final amp = 0.3 + rnd.nextDouble() * 0.8;
      final p = Path()..moveTo(l - flare, y);
      for (var x = l - flare; x <= r + flare; x += 12) {
        p.lineTo(x, y + math.sin(x * 0.04 + k) * amp);
      }
      canvas.drawPath(
          p,
          Paint()
            ..color = (k.isEven ? Colors.black : const Color(0xFFE0A070)).withValues(alpha: 0.05 + rnd.nextDouble() * 0.07)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.4 + rnd.nextDouble() * 0.6);
    }
    // انعكاس الشباك على الخشب المصقول
    canvas.drawOval(Rect.fromCenter(center: Offset(SceneLayout.width / 2, top + depth * 0.3), width: 120 * s, height: depth * 0.5),
        Paint()
          ..color = const Color(0xFFBFD3FF).withValues(alpha: 0.07)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * s));
    // جلد الكتابة الأخضر قدام كل كرسي
    for (var i = 0; i < SceneLayout.seatsPerRow; i++) {
      final cx = SceneLayout.seatX(row * SceneLayout.seatsPerRow + i);
      final y0 = top + 2.6 * s, y1 = near - 3 * s;
      final w0 = 40 * s, w1 = 43 * s;
      final pad = Path()
        ..moveTo(cx - w0 / 2, y0)
        ..lineTo(cx + w0 / 2, y0)
        ..lineTo(cx + w1 / 2, y1)
        ..lineTo(cx - w1 / 2, y1)
        ..close();
      canvas.drawPath(pad, _vGrad(pad.getBounds(), [const Color(0xFF223A2C), _deskLeather, const Color(0xFF35573F)]));
      final tool = Path()
        ..moveTo(cx - w0 / 2 + 2 * s, y0 + 1.4 * s)
        ..lineTo(cx + w0 / 2 - 2 * s, y0 + 1.4 * s)
        ..lineTo(cx + w1 / 2 - 2 * s, y1 - 1.4 * s)
        ..lineTo(cx - w1 / 2 + 2 * s, y1 - 1.4 * s)
        ..close();
      canvas.drawPath(tool, Paint()..color = _gold.withValues(alpha: 0.45)..style = PaintingStyle.stroke..strokeWidth = 0.45 * s);
    }
    // بقع ضوء اللمبات
    for (final x in SceneLayout.lampXs(row)) {
      final rect = Rect.fromCenter(center: Offset(x, top + depth * 0.55), width: 110 * s, height: depth * 2.2);
      canvas.drawOval(
        rect,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(colors: [
            const Color(0xFFFFC978).withValues(alpha: 0.32 * lampGlow),
            const Color(0xFFFFC978).withValues(alpha: 0),
          ]).createShader(rect),
      );
    }
    // ظل الشخصيات والكراسي على الطرف البعيد
    canvas.drawRect(Rect.fromLTRB(l - flare, top, r + flare, top + depth * 0.45),
        _vGrad(Rect.fromLTRB(0, top, 1, top + depth * 0.45), [Colors.black.withValues(alpha: 0.35), Colors.transparent]));
    canvas.restore();
    // لمعة الحافة القريبة
    canvas.drawLine(Offset(l - flare + 2, near), Offset(r + flare - 2, near),
        Paint()
          ..color = const Color(0xFFFFD9A8).withValues(alpha: 0.55)
          ..strokeWidth = 0.9 * s);
    canvas.drawLine(Offset(l + 2, top + 0.3), Offset(r - 2, top + 0.3),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.4)
          ..strokeWidth = 0.8 * s);
  }

  void _leg(Canvas canvas, double x, double y0, double y1, double s, {bool dark = false}) {
    final h = y1 - y0;
    final w = 7.5 * s;
    final p = Path()
      ..moveTo(x - w * 0.6, y0)
      ..lineTo(x + w * 0.6, y0)
      ..cubicTo(x + w * 0.5, y0 + h * 0.15, x + w * 0.85, y0 + h * 0.3, x + w * 0.7, y0 + h * 0.45)
      ..cubicTo(x + w * 0.4, y0 + h * 0.6, x + w * 0.35, y0 + h * 0.85, x + w * 0.42, y1 - 2 * s)
      ..lineTo(x + w * 0.55, y1)
      ..lineTo(x - w * 0.55, y1)
      ..lineTo(x - w * 0.42, y1 - 2 * s)
      ..cubicTo(x - w * 0.35, y0 + h * 0.85, x - w * 0.4, y0 + h * 0.6, x - w * 0.7, y0 + h * 0.45)
      ..cubicTo(x - w * 0.85, y0 + h * 0.3, x - w * 0.5, y0 + h * 0.15, x - w * 0.6, y0)
      ..close();
    final b = p.getBounds();
    canvas.drawPath(
        p,
        dark
            ? _hGrad(b, [const Color(0xFF3A1A0E), const Color(0xFF1E0C06)])
            : _hGrad(b, [_mahoganyLight, _mahogany, _mahoganyDeep], const [0, 0.4, 1]));
    // حلقات الخراطة
    for (final t in const [0.12, 0.47]) {
      canvas.drawLine(Offset(x - w * 0.55, y0 + h * t), Offset(x + w * 0.55, y0 + h * t),
          Paint()..color = Colors.black.withValues(alpha: 0.35)..strokeWidth = 0.6 * s);
    }
  }

  @override
  bool shouldRepaint(TablePainter old) => old.row != row || old.lampGlow != lampGlow;
}

/// لمبات المكتب الخضراء (البنكر) وكتب على أطراف الطاولة. تنرسم بعد الشخصيات.
class DeskLampsPainter extends CustomPainter {
  const DeskLampsPainter(this.row, {this.glow = 1});
  final int row;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final s = SceneLayout.scaleOf(row);
    final top = SceneLayout.tableTop(row);
    final depth = SceneLayout.tableDepth(row);
    final base = top + depth * 0.42;

    _bookStack(canvas, SceneLayout.tableLeft(row) + 8 * s, top + depth * 0.62, s, 0);
    _bookStack(canvas, SceneLayout.tableRight(row) - 8 * s, top + depth * 0.62, s, 1);

    for (final x in SceneLayout.lampXs(row)) {
      _lamp(canvas, x, base, s * 0.82);
    }
  }

  void _lamp(Canvas canvas, double x, double base, double s) {
    const brass = Color(0xFFC79A4E);
    const brassDark = Color(0xFF7A5524);
    // ظل القاعدة
    canvas.drawOval(Rect.fromCenter(center: Offset(x, base + 1 * s), width: 18 * s, height: 3.2 * s),
        Paint()..color = Colors.black.withValues(alpha: 0.45)..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.5 * s));
    // القاعدة
    final plinth = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, base - 1.4 * s), width: 14 * s, height: 3.4 * s), Radius.circular(1.6 * s));
    canvas.drawRRect(plinth, _hGrad(plinth.outerRect, [const Color(0xFFF2D49A), brass, brassDark], const [0, 0.35, 1]));
    final dome = Rect.fromCenter(center: Offset(x, base - 3.4 * s), width: 8 * s, height: 3 * s);
    canvas.drawOval(dome, _hGrad(dome, [const Color(0xFFF2D49A), brass, brassDark]));
    // العمود
    final stemTop = base - 19 * s;
    final stem = Rect.fromLTRB(x - 0.8 * s, stemTop, x + 0.8 * s, base - 4 * s);
    canvas.drawRect(stem, _hGrad(stem, [const Color(0xFFF2D49A), brassDark]));
    // حامل الغطا
    canvas.drawArc(Rect.fromCenter(center: Offset(x, stemTop + 1 * s), width: 12 * s, height: 4 * s), 0, math.pi, false,
        Paint()..color = brassDark..style = PaintingStyle.stroke..strokeWidth = 0.7 * s);

    // الغطا الأخضر
    final y = stemTop - 0.5 * s;
    final shade = Path()
      ..moveTo(x - 12 * s, y + 1.5 * s)
      ..cubicTo(x - 11.5 * s, y - 5 * s, x - 6 * s, y - 7.2 * s, x, y - 7.2 * s)
      ..cubicTo(x + 6 * s, y - 7.2 * s, x + 11.5 * s, y - 5 * s, x + 12 * s, y + 1.5 * s)
      ..quadraticBezierTo(x, y + 3.2 * s, x - 12 * s, y + 1.5 * s)
      ..close();
    final sb = shade.getBounds();
    canvas.drawPath(shade, _hGrad(sb, [const Color(0xFF2F8A5E), const Color(0xFF17633F), const Color(0xFF0B3A24)], const [0, 0.4, 1]));
    // لمعة الزجاج
    canvas.drawPath(
        Path()
          ..moveTo(x - 9 * s, y - 2.6 * s)
          ..quadraticBezierTo(x - 5 * s, y - 6.2 * s, x + 2 * s, y - 6.4 * s),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 0.9 * s);
    // الحافة السفلية منوّرة من الداخل
    canvas.drawPath(
        Path()
          ..moveTo(x - 11.6 * s, y + 1.6 * s)
          ..quadraticBezierTo(x, y + 3.3 * s, x + 11.6 * s, y + 1.6 * s),
        Paint()
          ..color = const Color(0xFFFFE6A8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1 * s);
    // السلسلة
    canvas.drawLine(Offset(x + 6 * s, y + 2.4 * s), Offset(x + 6 * s, y + 7 * s), Paint()..color = brass..strokeWidth = 0.35 * s);
    canvas.drawCircle(Offset(x + 6 * s, y + 7.4 * s), 0.7 * s, Paint()..color = brass);

    // توهج دافي (يوصل للشخصيات اللي جنب)
    final g = Rect.fromCircle(center: Offset(x, y + 4 * s), radius: 46 * s);
    canvas.drawCircle(
        g.center,
        g.width / 2,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(colors: [
            const Color(0xFFFFB85C).withValues(alpha: 0.20 * glow),
            const Color(0xFFFFB85C).withValues(alpha: 0.05 * glow),
            const Color(0xFFFFB85C).withValues(alpha: 0),
          ], stops: const [0, 0.45, 1]).createShader(g));
    // مخروط الضوء للطاولة
    final cone = Path()
      ..moveTo(x - 11 * s, y + 2 * s)
      ..lineTo(x + 11 * s, y + 2 * s)
      ..lineTo(x + 22 * s, base + 2 * s)
      ..lineTo(x - 22 * s, base + 2 * s)
      ..close();
    canvas.drawPath(
        cone,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(Offset(x, y), Offset(x, base), [
            const Color(0xFFFFD08A).withValues(alpha: 0.18 * glow),
            const Color(0xFFFFD08A).withValues(alpha: 0.02),
          ]));
  }

  void _bookStack(Canvas canvas, double x, double y, double s, int variant) {
    const colors = [
      [Color(0xFF7E2F26), Color(0xFF26486E), Color(0xFF8A6A2E)],
      [Color(0xFF2F5E3B), Color(0xFF55396E), Color(0xFF7E2F26)],
    ];
    canvas.drawOval(Rect.fromCenter(center: Offset(x, y + 1 * s), width: 22 * s, height: 3 * s),
        Paint()..color = Colors.black.withValues(alpha: 0.4)..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.4 * s));
    var yy = y;
    final widths = [19.0, 16.5, 17.5];
    final heights = [3.6, 3.0, 3.4];
    for (var k = 0; k < 3; k++) {
      final w = widths[k] * s, h = heights[k] * s;
      final dx = (k == 1 ? 1.4 : (k == 2 ? -0.8 : 0)) * s * (variant == 0 ? 1 : -1);
      final r = Rect.fromLTWH(x - w / 2 + dx, yy - h, w, h);
      final c = colors[variant][k];
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(0.8 * s)), _vGrad(r, [Color.lerp(c, Colors.white, 0.12)!, Color.lerp(c, Colors.black, 0.3)!]));
      // الصفحات على الجنب
      final pages = Rect.fromLTRB(r.right - 2 * s, r.top + 0.6 * s, r.right - 0.4 * s, r.bottom - 0.6 * s);
      canvas.drawRect(pages, Paint()..color = const Color(0xFFEFE3C6));
      canvas.drawLine(Offset(r.left + 2 * s, r.center.dy), Offset(r.left + 6 * s, r.center.dy),
          Paint()..color = _gold.withValues(alpha: 0.7)..strokeWidth = 0.5 * s);
      yy -= h;
    }
    if (variant == 1) {
      // كوب قهوة فوق الكتب مع بخار
      final cup = RRect.fromRectAndCorners(Rect.fromLTWH(x - 3.6 * s, yy - 7 * s, 7.2 * s, 7 * s),
          bottomLeft: Radius.circular(2 * s), bottomRight: Radius.circular(2 * s));
      canvas.drawRRect(cup, _hGrad(cup.outerRect, [const Color(0xFFF4EEE4), const Color(0xFFBFB6A8)]));
      canvas.drawArc(Rect.fromLTWH(x + 2.6 * s, yy - 5.6 * s, 3.6 * s, 3.6 * s), -math.pi / 2, math.pi, false,
          Paint()..color = const Color(0xFFD8D0C2)..style = PaintingStyle.stroke..strokeWidth = 0.9 * s);
      canvas.drawOval(Rect.fromLTWH(x - 3.4 * s, yy - 7.6 * s, 6.8 * s, 1.6 * s), Paint()..color = const Color(0xFF3A2214));
    }
  }

  @override
  bool shouldRepaint(DeskLampsPainter old) => old.row != row || old.glow != glow;
}

/// الطبقة المتحركة: لمبات معلقة تتوهج، نجوم ترمش، غبار يطفو بالضوء.
class AmbientPainter extends CustomPainter {
  AmbientPainter(this.time);
  final double time;

  static final _dust = List.generate(28, (i) {
    final r = math.Random(i * 97 + 3);
    return (x: r.nextDouble(), y: r.nextDouble(), speed: 0.4 + r.nextDouble(), size: 0.6 + r.nextDouble() * 1.4, phase: r.nextDouble() * 10);
  });

  static final _stars = List.generate(16, (i) {
    final r = math.Random(i * 13 + 5);
    return (x: r.nextDouble(), y: r.nextDouble() * 0.45, phase: r.nextDouble() * 6);
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;

    // نجوم داخل الشباك
    const win = LibraryBackdropPainter.window;
    for (final s in _stars) {
      final tw = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(time * 1.6 + s.phase));
      final p = Offset(win.left + 8 + s.x * (win.width - 16), win.top + 40 + s.y * win.height * 0.6);
      if ((p - Offset(win.left + win.width * 0.68, win.top + 58)).distance < 24) continue;
      canvas.drawCircle(p, 0.8, Paint()..color = Colors.white.withValues(alpha: tw * 0.9));
    }

    // اللمبات المعلقة
    for (final lx in [w * 0.27, w * 0.73]) {
      final flicker = 0.96 + 0.04 * math.sin(time * 7.3 + lx) * math.sin(time * 3.1);
      const lampY = 92.0;
      canvas.drawLine(Offset(lx, 0), Offset(lx, lampY - 14),
          Paint()
            ..color = const Color(0xFF14100D)
            ..strokeWidth = 1.6);
      // مخروط الضوء
      final cone = Path()
        ..moveTo(lx - 14, lampY)
        ..lineTo(lx + 14, lampY)
        ..lineTo(lx + 120, SceneLayout.wallHeight + 140)
        ..lineTo(lx - 120, SceneLayout.wallHeight + 140)
        ..close();
      canvas.drawPath(
          cone,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                LibraryPalette.lamp.withValues(alpha: 0.10 * flicker),
                LibraryPalette.lamp.withValues(alpha: 0),
              ],
            ).createShader(cone.getBounds()));
      // توهج
      canvas.drawCircle(
          Offset(lx, lampY),
          90,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = RadialGradient(colors: [
              LibraryPalette.lamp.withValues(alpha: 0.28 * flicker),
              LibraryPalette.lamp.withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(center: Offset(lx, lampY), radius: 90)));
      // الغطاء النحاسي
      final shade = Path()
        ..moveTo(lx - 7, lampY - 16)
        ..lineTo(lx + 7, lampY - 16)
        ..lineTo(lx + 18, lampY)
        ..lineTo(lx - 18, lampY)
        ..close();
      canvas.drawPath(
          shade,
          Paint()
            ..shader = const LinearGradient(colors: [Color(0xFF8A6630), LibraryPalette.brass, Color(0xFF7A5726)])
                .createShader(shade.getBounds()));
      canvas.drawOval(Rect.fromCenter(center: Offset(lx, lampY + 1), width: 22, height: 6),
          Paint()..color = LibraryPalette.lampCore.withValues(alpha: flicker));
    }

    // غبار يطفو
    for (final d in _dust) {
      final t = time * 0.06 * d.speed + d.phase;
      final x = (d.x * w + math.sin(t * 3) * 18) % w;
      final y = 100 + ((d.y + t * 0.25) % 1.0) * (SceneLayout.wallHeight + 80);
      final a = 0.25 + 0.35 * (0.5 + 0.5 * math.sin(t * 5));
      canvas.drawCircle(Offset(x, y), d.size,
          Paint()
            ..blendMode = BlendMode.plus
            ..color = LibraryPalette.lampCore.withValues(alpha: a * 0.6));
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
