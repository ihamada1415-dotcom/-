import 'dart:math' as math;
import 'dart:ui' as ui;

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
    final top = bottom - 56 * s;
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
