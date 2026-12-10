import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../avatar/avatar_model.dart';
import '../avatar/pixel_avatar_painter.dart';
import '../rooms/room_models.dart';
import 'scene_layout.dart';

enum _Phase { entering, sitting, standingUp, cheering, walkingOut, gone }

class _Occupant {
  _Occupant(this.seat, this.phase, this.phaseStart);

  Seat seat;
  _Phase phase;
  int phaseStart; // ms على ساعة المشهد
  bool burned = false;

  String get key => '${seat.index}_${seat.sessionId}';
}

/// المكتبة: طاولتين طويلة، كل طاولة 6 كراسي. الشخصيات تدخل من اليمين،
/// تمشي ورا الطاولة لين كرسيها وتجلس تقرأ. اللي يحرق الروم يقوم ويطلع وفوقه 🔥.
class LibraryScene extends StatefulWidget {
  const LibraryScene({super.key, required this.seats, this.myUid});

  final List<Seat> seats;
  final String? myUid;

  @override
  State<LibraryScene> createState() => _LibrarySceneState();
}

class _LibrarySceneState extends State<LibraryScene> with SingleTickerProviderStateMixin {
  static const _frameMs = 1000 ~/ 12; // أنيميشن بكسل ~12 إطار بالثانية
  static const _walkSpeed = 110.0; // بكسل بالثانية
  static const _standUpMs = 450;
  static const _cheerMs = 1600;

  late final Ticker _ticker;
  int _now = 0;
  final _occupants = <String, _Occupant>{};
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _sync(widget.seats);
    _ticker = createTicker((elapsed) {
      final ms = elapsed.inMilliseconds;
      if (ms ~/ _frameMs != _now ~/ _frameMs) {
        setState(() {
          _now = ms;
          _advance();
        });
      } else {
        _now = ms;
      }
    })..start();
  }

  @override
  void didUpdateWidget(LibraryScene old) {
    super.didUpdateWidget(old);
    _sync(widget.seats);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _sync(List<Seat> seats) {
    final present = <String>{};
    for (final s in seats) {
      final key = '${s.index}_${s.sessionId}';
      present.add(key);
      final occ = _occupants[key];
      if (occ == null) {
        // أول ما تفتح المكتبة، الموجودين يكونون جالسين أصلًا.
        final phase = !_initialized || s.state != SeatState.sitting
            ? _Phase.sitting
            : _Phase.entering;
        final o = _occupants[key] = _Occupant(s, phase, _now);
        if (s.state != SeatState.sitting) _beginExit(o, s.state);
        continue;
      }
      occ.seat = s;
      if (s.state != SeatState.sitting && _isSeated(occ)) _beginExit(occ, s.state);
    }
    for (final occ in _occupants.values) {
      // انحذف الكرسي بدون ما نشوف "leaving" (مثلًا انقطع نته) → يقوم برضو.
      if (!present.contains(occ.key) && _isSeated(occ)) _beginExit(occ, SeatState.leaving);
    }
    _initialized = true;
  }

  bool _isSeated(_Occupant o) => o.phase == _Phase.entering || o.phase == _Phase.sitting;

  void _beginExit(_Occupant o, SeatState state) {
    o.burned = state == SeatState.leaving;
    o.phase = state == SeatState.celebrating ? _Phase.cheering : _Phase.standingUp;
    o.phaseStart = _now;
  }

  int _walkMs(double distance) => (distance / _walkSpeed * 1000).round();

  void _advance() {
    for (final o in _occupants.values) {
      final t = _now - o.phaseStart;
      final seatX = SceneLayout.seatX(o.seat.index);
      switch (o.phase) {
        case _Phase.entering:
          if (t >= _walkMs(SceneLayout.entryX - seatX)) {
            o.phase = _Phase.sitting;
            o.phaseStart = _now;
          }
        case _Phase.standingUp:
          if (t >= _standUpMs) {
            o.phase = _Phase.walkingOut;
            o.phaseStart = _now;
          }
        case _Phase.cheering:
          if (t >= _cheerMs) {
            o.phase = _Phase.walkingOut;
            o.phaseStart = _now;
          }
        case _Phase.walkingOut:
          if (t >= _walkMs(SceneLayout.entryX - seatX)) o.phase = _Phase.gone;
        case _Phase.sitting:
        case _Phase.gone:
          break;
      }
    }
    _occupants.removeWhere((_, o) => o.phase == _Phase.gone);
  }

  ({double x, double top, AvatarPose pose, bool pageFlip}) _render(_Occupant o) {
    final i = o.seat.index;
    final seatX = SceneLayout.seatX(i);
    final sitTop = SceneLayout.sitTop(i);
    final standTop = sitTop - SceneLayout.standLift;
    final t = _now - o.phaseStart;
    final walkPose = (_now ~/ 160).isEven ? AvatarPose.walkA : AvatarPose.walkB;
    final walkBob = (_now ~/ 160).isEven ? 0.0 : -2.0;

    switch (o.phase) {
      case _Phase.entering:
        final p = (t / _walkMs(SceneLayout.entryX - seatX)).clamp(0.0, 1.0);
        return (
          x: SceneLayout.entryX + (seatX - SceneLayout.entryX) * p,
          top: standTop + walkBob,
          pose: walkPose,
          pageFlip: false
        );
      case _Phase.sitting:
        // كل شخصية تقلب الصفحة بوقت مختلف
        final flip = ((_now + i * 937) % 5000) < 350;
        return (x: seatX, top: sitTop, pose: AvatarPose.sittingReading, pageFlip: flip);
      case _Phase.standingUp:
        final p = (t / _standUpMs).clamp(0.0, 1.0);
        return (
          x: seatX,
          top: sitTop - SceneLayout.standLift * p,
          pose: AvatarPose.standing,
          pageFlip: false
        );
      case _Phase.cheering:
        final jump = (sin(t / 1000 * pi * 4)).abs() * 10;
        return (
          x: seatX,
          top: standTop - jump,
          pose: (t ~/ 250).isEven ? AvatarPose.cheering : AvatarPose.standing,
          pageFlip: false
        );
      case _Phase.walkingOut:
      case _Phase.gone:
        final p = (t / _walkMs(SceneLayout.entryX - seatX)).clamp(0.0, 1.0);
        return (
          x: seatX + (SceneLayout.entryX - seatX) * p,
          top: standTop + walkBob,
          pose: walkPose,
          pageFlip: false
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      const Positioned.fill(child: CustomPaint(painter: _BackgroundPainter())),
    ];
    final tags = <Widget>[];

    for (var row = 0; row < SceneLayout.rows; row++) {
      for (final o in _occupants.values.where((o) => SceneLayout.rowOf(o.seat.index) == row)) {
        final r = _render(o);
        final w = PixelAvatarPainter.gridW * SceneLayout.px;
        children.add(Positioned(
          left: r.x - w / 2,
          top: r.top,
          child: PixelAvatar(
            avatar: o.seat.avatar,
            pixelSize: SceneLayout.px,
            pose: r.pose,
            pageFlip: r.pageFlip,
          ),
        ));
        tags.add(_tagFor(o, r.x, r.top));
      }
      children.add(Positioned(
        left: 0,
        top: SceneLayout.tableTop(row),
        width: SceneLayout.width,
        height: SceneLayout.tableHeight,
        child: const CustomPaint(painter: _TablePainter()),
      ));
    }

    return SizedBox(
      width: SceneLayout.width,
      height: SceneLayout.height,
      child: ClipRect(child: Stack(children: [...children, ...tags])),
    );
  }

  Widget _tagFor(_Occupant o, double x, double top) {
    final isMe = o.seat.uid == widget.myUid;
    final String text;
    final Color bg;
    if (o.phase == _Phase.standingUp || (o.phase == _Phase.walkingOut && o.burned)) {
      text = '🔥 ${o.seat.name}';
      bg = AppColors.fire;
    } else if (o.phase == _Phase.cheering || o.phase == _Phase.walkingOut) {
      text = '⭐ ${o.seat.name}';
      bg = AppColors.success;
    } else {
      text = isMe ? 'أنت' : o.seat.name;
      bg = isMe ? AppColors.lamp : Colors.black.withValues(alpha: 0.55);
    }
    return Positioned(
      left: x - 45,
      width: 90,
      top: top - 15,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(2)),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: isMe && bg == AppColors.lamp ? AppColors.woodDark : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _BackgroundPainter extends CustomPainter {
  const _BackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = false;
    void rect(double l, double t, double w, double h, Color c) {
      p.color = c;
      canvas.drawRect(Rect.fromLTWH(l, t, w, h), p);
    }

    const wallH = SceneLayout.wallHeight;
    // الجدار
    rect(0, 0, size.width, wallH, AppColors.wall);
    for (double y = 0; y < wallH; y += 24) {
      rect(0, y, size.width, 2, AppColors.wallDark);
    }
    rect(0, wallH - 10, size.width, 10, AppColors.woodDark);

    // رفوف الكتب
    final rnd = Random(7);
    const bookColors = [
      Color(0xFF8C3B2E), Color(0xFF2E5C8C), Color(0xFF3F7A4A), Color(0xFFC79A3A),
      Color(0xFF6B4A8C), Color(0xFFB5583A), Color(0xFF2F6E6E), Color(0xFFE0D2A8),
    ];
    for (final shelf in const [(14.0, 128.0), (150.0, 128.0)]) {
      final (sx, sw) = shelf;
      rect(sx, 20, sw, wallH - 34, AppColors.woodDark);
      rect(sx + 4, 24, sw - 8, wallH - 42, AppColors.wood);
      for (var level = 0; level < 3; level++) {
        final baseY = 24.0 + (level + 1) * ((wallH - 42) / 3);
        rect(sx + 4, baseY - 4, sw - 8, 4, AppColors.woodDark);
        var x = sx + 7;
        while (x < sx + sw - 12) {
          final bw = 5.0 + rnd.nextInt(4);
          final bh = 20.0 + rnd.nextInt(10);
          if (rnd.nextInt(9) == 0) {
            x += bw; // فراغ
            continue;
          }
          rect(x, baseY - 4 - bh, bw, bh, bookColors[rnd.nextInt(bookColors.length)]);
          rect(x, baseY - 4 - bh + 4, bw, 2, Colors.black.withValues(alpha: 0.18));
          x += bw + 1;
        }
      }
    }

    // الباب (يمين)
    rect(292, 54, 56, wallH - 64, AppColors.woodDark);
    rect(298, 60, 44, wallH - 70, AppColors.woodLight);
    rect(302, 66, 16, 40, AppColors.wood);
    rect(322, 66, 16, 40, AppColors.wood);
    rect(332, 112, 5, 5, AppColors.lamp);

    // لمبات معلقة
    for (final lx in const [78.0, 214.0]) {
      rect(lx, 0, 2, 12, AppColors.woodDark);
      rect(lx - 7, 12, 16, 6, AppColors.woodDark);
      p.color = AppColors.lamp.withValues(alpha: 0.10);
      canvas.drawCircle(Offset(lx + 1, 22), 34, p);
      rect(lx - 3, 18, 8, 4, AppColors.lamp);
    }

    // الأرضية
    rect(0, wallH, size.width, size.height - wallH, AppColors.floor);
    for (double y = wallH + 20; y < size.height; y += 22) {
      rect(0, y, size.width, 2, AppColors.floorDark);
      final offset = ((y ~/ 22) % 2) * 45.0;
      for (double x = offset; x < size.width; x += 90) {
        rect(x, y - 20, 2, 20, AppColors.floorDark);
      }
    }

    // ظهر الكراسي (ورا الشخصيات)
    for (var i = 0; i < SceneLayout.seatCount; i++) {
      final cx = SceneLayout.seatX(i);
      final top = SceneLayout.tableTop(SceneLayout.rowOf(i)) - 36;
      rect(cx - 17, top, 34, 36, AppColors.woodDark);
      rect(cx - 13, top + 4, 26, 32, AppColors.woodLight);
      rect(cx - 13, top + 12, 26, 3, AppColors.wood);
    }
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) => false;
}

class _TablePainter extends CustomPainter {
  const _TablePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = false;
    void rect(double l, double t, double w, double h, Color c) {
      p.color = c;
      canvas.drawRect(Rect.fromLTWH(l, t, w, h), p);
    }

    const l = SceneLayout.tableLeft;
    const w = SceneLayout.tableRight - SceneLayout.tableLeft;
    rect(l, 0, w, 8, AppColors.woodLight);
    rect(l, 8, w, 18, AppColors.wood);
    rect(l, 26, w, 3, AppColors.woodDark);
    for (final lx in const [l + 6, l + w - 16]) {
      rect(lx, 29, 10, size.height - 29, AppColors.woodDark);
    }
    // لمبات المكتب الخضراء على الأطراف
    for (final lx in const [l + 4.0, l + w - 20]) {
      rect(lx + 6, -10, 3, 10, const Color(0xFFC9A54A));
      rect(lx, -16, 16, 7, const Color(0xFF2F7A4C));
      rect(lx + 2, -9, 12, 1, AppColors.lamp);
    }
  }

  @override
  bool shouldRepaint(_TablePainter old) => false;
}

/// معاينة ثابتة للمكتبة في الاختبارات أو الشاشات الأخرى.
@visibleForTesting
List<Seat> demoSeats() => List.generate(
      5,
      (i) => Seat(
        index: i * 2,
        uid: 'u$i',
        name: ['سارة', 'محمد', 'ريم', 'عبدالله', 'نورة'][i],
        avatar: Avatar(skin: i, hair: i + 1, hairColor: i, outfit: i),
        sessionId: 's$i',
        endsAt: DateTime.now().add(const Duration(minutes: 25)),
      ),
    );
