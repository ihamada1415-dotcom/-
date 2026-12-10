import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'scene_layout.dart';

/// ألوان المكتبة الليلية.
class LibraryPalette {
  static const wallTop = Color(0xFF231B22);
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

/// الخلفية الثابتة: الجدار، الشباك، الرفوف، الأرضية، السجادة.
/// تنرسم مرة وحدة (RepaintBoundary) عشان الأداء.
class LibraryBackdropPainter extends CustomPainter {
  const LibraryBackdropPainter();

  static const _bookColors = [
    Color(0xFF8C3B2E), Color(0xFF2E5C8C), Color(0xFF3F7A4A), Color(0xFFC79A3A),
    Color(0xFF6B4A8C), Color(0xFFB5583A), Color(0xFF2F6E6E), Color(0xFFD9CBA3),
    Color(0xFF4A3B6B), Color(0xFF9E3D4F), Color(0xFF5C7A3A),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    const wallH = SceneLayout.wallHeight;

    // ── الجدار ──
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, wallH),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [LibraryPalette.wallTop, LibraryPalette.wallBottom],
        ).createShader(Rect.fromLTWH(0, 0, w, wallH)),
    );

    _window(canvas, Rect.fromLTWH(w / 2 - 58, 34, 116, 196));
    _shelf(canvas, const Rect.fromLTWH(12, 26, 120, 236), 1);
    _shelf(canvas, Rect.fromLTWH(w - 132, 26, 120, 236), 2);

    // ── الخشب السفلي للجدار (wainscot) ──
    final wains = Rect.fromLTWH(0, wallH - 58, w, 58);
    canvas.drawRect(
      wains,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [LibraryPalette.wood, LibraryPalette.woodDeep],
        ).createShader(wains),
    );
    canvas.drawRect(Rect.fromLTWH(0, wallH - 60, w, 4), Paint()..color = LibraryPalette.woodLight);
    for (var i = 0; i < 6; i++) {
      final pw = (w - 28) / 6;
      final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(14 + i * pw + 4, wallH - 48, pw - 8, 36), const Radius.circular(3));
      canvas.drawRRect(r, Paint()..color = Colors.black.withValues(alpha: 0.16));
      canvas.drawRRect(
          r.shift(const Offset(0, 1)),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.04)
            ..style = PaintingStyle.stroke);
    }

    // ── الأرضية ──
    final floor = Rect.fromLTWH(0, wallH, w, size.height - wallH);
    canvas.drawRect(
      floor,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [LibraryPalette.floorFar, LibraryPalette.floorNear],
        ).createShader(floor),
    );
    // ألواح الخشب: المسافة تكبر كل ما قربت (منظور)
    final seam = Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..strokeWidth = 1.2;
    var y = wallH + 10;
    var gap = 12.0;
    var row = 0;
    while (y < size.height) {
      canvas.drawLine(Offset(0, y), Offset(w, y), seam);
      final step = 70 + gap * 3;
      for (var x = (row.isEven ? 0.0 : step / 2); x < w; x += step) {
        canvas.drawLine(Offset(x, y - gap), Offset(x, y), seam);
      }
      gap *= 1.16;
      y += gap;
      row++;
    }
    // ظل الجدار على الأرض
    canvas.drawRect(
      Rect.fromLTWH(0, wallH, w, 40),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.35), Colors.transparent],
        ).createShader(Rect.fromLTWH(0, wallH, w, 40)),
    );

    _rug(canvas, size);
    _plant(canvas, Offset(w - 30, wallH + 18), 1.0);
    _plant(canvas, Offset(28, wallH + 14), 0.85);
  }

  void _window(Canvas canvas, Rect r) {
    final arch = Path()
      ..moveTo(r.left, r.bottom)
      ..lineTo(r.left, r.top + r.width / 2)
      ..arcToPoint(Offset(r.right, r.top + r.width / 2),
          radius: Radius.circular(r.width / 2))
      ..lineTo(r.right, r.bottom)
      ..close();
    // إطار
    canvas.drawPath(
        arch.shift(const Offset(0, 0)),
        Paint()
          ..color = LibraryPalette.woodDeep
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14);
    canvas.drawPath(
        arch,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [LibraryPalette.skyTop, LibraryPalette.skyBottom],
          ).createShader(r));

    canvas.save();
    canvas.clipPath(arch);
    // القمر
    final moon = Offset(r.left + r.width * 0.68, r.top + 52);
    canvas.drawCircle(
        moon,
        44,
        Paint()
          ..shader = RadialGradient(colors: [
            const Color(0xFFFFF4D6).withValues(alpha: 0.35),
            const Color(0xFFFFF4D6).withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(center: moon, radius: 44)));
    canvas.drawCircle(moon, 15, Paint()..color = const Color(0xFFFFF3D8));
    canvas.drawCircle(moon + const Offset(-4, -3), 3, Paint()..color = const Color(0xFFEADCB8));
    canvas.drawCircle(moon + const Offset(5, 4), 2.2, Paint()..color = const Color(0xFFEADCB8));
    // أسطح بعيدة
    final city = Path()..moveTo(r.left, r.bottom);
    final rnd = math.Random(11);
    var x = r.left;
    while (x < r.right) {
      final bw = 10.0 + rnd.nextInt(14);
      final bh = 18.0 + rnd.nextInt(34);
      city
        ..lineTo(x, r.bottom - bh)
        ..lineTo(x + bw, r.bottom - bh);
      x += bw;
    }
    city
      ..lineTo(r.right, r.bottom)
      ..close();
    canvas.drawPath(city, Paint()..color = const Color(0xFF162038));
    // شبابيك البيوت البعيدة
    for (var i = 0; i < 14; i++) {
      canvas.drawRect(
          Rect.fromLTWH(r.left + 6 + rnd.nextDouble() * (r.width - 12),
              r.bottom - 6 - rnd.nextDouble() * 26, 2.4, 3),
          Paint()..color = LibraryPalette.lamp.withValues(alpha: 0.55 + rnd.nextDouble() * 0.4));
    }
    canvas.restore();

    // تقسيمات الشباك
    final bar = Paint()
      ..color = LibraryPalette.woodDeep
      ..strokeWidth = 5;
    canvas.drawLine(Offset(r.center.dx, r.top + 4), Offset(r.center.dx, r.bottom), bar);
    canvas.drawLine(Offset(r.left, r.top + r.height * 0.58), Offset(r.right, r.top + r.height * 0.58), bar);
    // عتبة
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(r.left - 14, r.bottom - 2, r.width + 28, 10),
            const Radius.circular(3)),
        Paint()..color = LibraryPalette.woodLight);
    // ستاير
    for (final left in [true, false]) {
      final cx = left ? r.left - 4 : r.right + 4;
      final dir = left ? -1.0 : 1.0;
      final curtain = Path()
        ..moveTo(cx - 8 * dir, r.top - 10)
        ..lineTo(cx + 22 * dir, r.top - 10)
        ..quadraticBezierTo(cx + 12 * dir, r.center.dy, cx + 26 * dir, r.bottom + 14)
        ..lineTo(cx - 4 * dir, r.bottom + 14)
        ..quadraticBezierTo(cx + 2 * dir, r.center.dy, cx - 8 * dir, r.top - 10)
        ..close();
      canvas.drawPath(
          curtain,
          Paint()
            ..shader = LinearGradient(
              colors: left
                  ? const [Color(0xFF5E2430), Color(0xFF8A3644)]
                  : const [Color(0xFF8A3644), Color(0xFF5E2430)],
            ).createShader(curtain.getBounds()));
    }
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(r.left - 30, r.top - 14, r.width + 60, 5),
            const Radius.circular(3)),
        Paint()..color = LibraryPalette.brass);
  }

  void _shelf(Canvas canvas, Rect r, int seed) {
    final rnd = math.Random(seed * 31);
    // جسم الرف
    final body = RRect.fromRectAndRadius(r, const Radius.circular(4));
    canvas.drawRRect(body, Paint()..color = LibraryPalette.woodDeep);
    final inner = r.deflate(7);
    canvas.drawRect(
        inner,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1A110C), Color(0xFF2A1A12)],
          ).createShader(inner));
    // تاج الرف
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(r.left - 4, r.top - 6, r.width + 8, 9),
            const Radius.circular(2)),
        Paint()..color = LibraryPalette.woodWarm);

    const levels = 4;
    final levelH = inner.height / levels;
    for (var l = 0; l < levels; l++) {
      final base = inner.top + (l + 1) * levelH;
      var x = inner.left + 2;
      while (x < inner.right - 6) {
        if (rnd.nextInt(11) == 0) {
          x += 8 + rnd.nextInt(10); // فراغ
          continue;
        }
        final bw = 6.0 + rnd.nextInt(6);
        if (x + bw > inner.right - 1) break;
        final bh = levelH * (0.62 + rnd.nextDouble() * 0.28);
        final color = _bookColors[rnd.nextInt(_bookColors.length)];
        final lean = rnd.nextInt(14) == 0;
        canvas.save();
        if (lean) {
          canvas.translate(x + bw, base - 5);
          canvas.rotate(0.22);
          canvas.translate(-(x + bw), -(base - 5));
        }
        final book = RRect.fromRectAndRadius(
            Rect.fromLTWH(x, base - 5 - bh, bw, bh), const Radius.circular(1.2));
        canvas.drawRRect(
            book,
            Paint()
              ..shader = LinearGradient(colors: [
                Color.lerp(color, Colors.white, 0.12)!,
                color,
                Color.lerp(color, Colors.black, 0.28)!,
              ], stops: const [0, 0.4, 1])
                  .createShader(book.outerRect));
        // خطوط ذهبية على الكعب
        final band = Paint()..color = LibraryPalette.brass.withValues(alpha: 0.55);
        canvas.drawRect(Rect.fromLTWH(x + 1, base - 5 - bh + 4, bw - 2, 1.2), band);
        canvas.drawRect(Rect.fromLTWH(x + 1, base - 12, bw - 2, 1.2), band);
        canvas.restore();
        x += bw + (lean ? 5 : 0.8);
      }
      // لوح الرف
      final board = Rect.fromLTWH(inner.left - 2, base - 5, inner.width + 4, 6);
      canvas.drawRect(board, Paint()..color = LibraryPalette.wood);
      canvas.drawRect(Rect.fromLTWH(board.left, board.top, board.width, 1.4),
          Paint()..color = LibraryPalette.woodLight.withValues(alpha: 0.8));
    }
    // ظل جانبي داخلي للعمق
    canvas.drawRect(
        inner,
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.black.withValues(alpha: 0.35),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.35),
          ], stops: const [0, 0.12, 0.88, 1])
              .createShader(inner));
  }

  void _rug(Canvas canvas, Size size) {
    const top = SceneLayout.wallHeight + 160;
    final bottom = size.height - 6;
    final rug = Path()
      ..moveTo(40, top)
      ..lineTo(size.width - 40, top)
      ..lineTo(size.width - 8, bottom)
      ..lineTo(8, bottom)
      ..close();
    canvas.drawPath(
        rug,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF4A1F27), Color(0xFF6E2A33)],
          ).createShader(Rect.fromLTWH(0, top, size.width, bottom - top)));
    final border = Path()
      ..moveTo(52, top + 8)
      ..lineTo(size.width - 52, top + 8)
      ..lineTo(size.width - 24, bottom - 10)
      ..lineTo(24, bottom - 10)
      ..close();
    canvas.drawPath(
        border,
        Paint()
          ..color = const Color(0xFFD9A75A).withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawPath(
        border.shift(const Offset(0, 5)),
        Paint()
          ..color = const Color(0xFF2E6E6A).withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  void _plant(Canvas canvas, Offset base, double s) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(s);
    final leaf = Paint()..color = const Color(0xFF3F6B45);
    final leafLight = Paint()..color = const Color(0xFF5C8C5A);
    for (var i = 0; i < 9; i++) {
      final a = -math.pi / 2 + (i - 4) * 0.32;
      canvas.save();
      canvas.translate(0, -18);
      canvas.rotate(a + math.pi / 2);
      final p = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(9, -22, 0, -44 - (i % 3) * 6)
        ..quadraticBezierTo(-9, -22, 0, 0)
        ..close();
      canvas.drawPath(p, i.isEven ? leaf : leafLight);
      canvas.restore();
    }
    final pot = Path()
      ..moveTo(-16, -22)
      ..lineTo(16, -22)
      ..lineTo(12, 6)
      ..lineTo(-12, 6)
      ..close();
    canvas.drawPath(
        pot,
        Paint()
          ..shader = const LinearGradient(colors: [Color(0xFFB86A45), Color(0xFF8A4A2E)])
              .createShader(const Rect.fromLTWH(-16, -22, 32, 28)));
    canvas.drawRRect(RRect.fromLTRBR(-18, -26, 18, -19, const Radius.circular(2)),
        Paint()..color = const Color(0xFFC97B52));
    canvas.restore();
  }

  @override
  bool shouldRepaint(LibraryBackdropPainter old) => false;
}

/// الكراسي ورا الشخصيات (لصف واحد).
class ChairsPainter extends CustomPainter {
  const ChairsPainter(this.row);
  final int row;

  @override
  void paint(Canvas canvas, Size size) {
    final s = SceneLayout.scaleOf(row);
    final top = SceneLayout.tableTop(row);
    for (var i = 0; i < SceneLayout.seatsPerRow; i++) {
      final cx = SceneLayout.seatX(row * SceneLayout.seatsPerRow + i);
      final w = 40 * s;
      final h = 52 * s;
      final back = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - w / 2, top - h, w, h),
        topLeft: Radius.circular(10 * s),
        topRight: Radius.circular(10 * s),
      );
      canvas.drawRRect(
          back,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [LibraryPalette.woodLight, LibraryPalette.wood],
            ).createShader(back.outerRect));
      // فتحات الظهر
      final cut = Paint()..color = LibraryPalette.woodDeep.withValues(alpha: 0.85);
      for (var k = -1; k <= 1; k++) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset(cx + k * 9 * s, top - h * 0.45), width: 4 * s, height: h * 0.5),
                Radius.circular(2 * s)),
            cut);
      }
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(cx - w / 2 + 3 * s, top - h + 2 * s, w - 6 * s, 3 * s),
              Radius.circular(2 * s)),
          Paint()..color = Colors.white.withValues(alpha: 0.15));
    }
  }

  @override
  bool shouldRepaint(ChairsPainter old) => old.row != row;
}

/// الطاولة (لصف واحد) مع لمبات المكتب.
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
    final t = SceneLayout.tableThickness(row);

    // ضوء اللمبات على سطح الطاولة
    for (final x in [l + (r - l) * 0.25, l + (r - l) * 0.75]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, top + 2), width: 170 * s, height: 26 * s),
        Paint()
          ..shader = RadialGradient(colors: [
            LibraryPalette.lamp.withValues(alpha: 0.30 * lampGlow),
            LibraryPalette.lamp.withValues(alpha: 0),
          ]).createShader(Rect.fromCenter(center: Offset(x, top + 2), width: 170 * s, height: 26 * s)),
      );
    }

    // السطح
    final surface = RRect.fromRectAndRadius(Rect.fromLTRB(l, top, r, top + 9 * s), Radius.circular(4 * s));
    canvas.drawRRect(
        surface,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFB07A4E), LibraryPalette.woodWarm],
          ).createShader(surface.outerRect));
    // الواجهة
    final front = Rect.fromLTRB(l + 2 * s, top + 9 * s, r - 2 * s, top + t);
    canvas.drawRect(
        front,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [LibraryPalette.wood, Color(0xFF3E271B)],
          ).createShader(front));
    // عروق الخشب
    final grain = Paint()
      ..color = Colors.black.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (var k = 0; k < 3; k++) {
      final y = front.top + 5 * s + k * 6 * s;
      canvas.drawLine(Offset(front.left + 10 + k * 30, y), Offset(front.right - 20 - k * 40, y), grain);
    }
    canvas.drawLine(Offset(l + 4, top + 1), Offset(r - 4, top + 1),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.22)
          ..strokeWidth = 1.2);

    // الأرجل
    for (final x in [l + 14 * s, r - 26 * s]) {
      canvas.drawRect(Rect.fromLTWH(x, top + t, 12 * s, 46 * s), Paint()..color = const Color(0xFF3A2418));
    }
    // ظل تحت الطاولة
    canvas.drawOval(
      Rect.fromLTRB(l - 6, top + t + 30 * s, r + 6, top + t + 58 * s),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

  }

  @override
  bool shouldRepaint(TablePainter old) => old.row != row || old.lampGlow != lampGlow;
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
    final win = Rect.fromLTWH(w / 2 - 58, 34, 116, 196);
    for (final s in _stars) {
      final tw = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(time * 1.6 + s.phase));
      final p = Offset(win.left + 8 + s.x * (win.width - 16), win.top + 40 + s.y * win.height * 0.6);
      if ((p - Offset(win.left + win.width * 0.68, win.top + 52)).distance < 22) continue;
      canvas.drawCircle(p, 1.1, Paint()..color = Colors.white.withValues(alpha: tw * 0.9));
    }

    // اللمبات المعلقة
    for (final lx in [w * 0.27, w * 0.73]) {
      final flicker = 0.92 + 0.08 * math.sin(time * 7.3 + lx) * math.sin(time * 3.1);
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
                LibraryPalette.lamp.withValues(alpha: 0.16 * flicker),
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
