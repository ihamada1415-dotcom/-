import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../avatar/avatar_model.dart';
import '../avatar/character_painter.dart';
import '../rooms/room_models.dart';
import '../ambience/ambience.dart';
import 'library_backdrop.dart';
import 'scene_layout.dart';

enum _Phase { entering, sittingDown, sitting, standingUp, cheering, walkingOut, gone }

enum SceneEventKind { joined, burned, completed }

/// حدث يصير بالمكتبة (للإشعارات اللي تطلع فوق).
class SceneEvent {
  const SceneEvent(this.kind, this.seat);
  final SceneEventKind kind;
  final Seat seat;
}

class _Occupant {
  _Occupant(this.seat, this.phase, this.phaseStart);

  Seat seat;
  _Phase phase;
  double phaseStart; // ثواني على ساعة المشهد
  bool burned = false;

  String get key => '${seat.index}_${seat.sessionId}';
  int get row => SceneLayout.rowOf(seat.index);
}

class _Particle {
  _Particle(this.origin, this.velocity, this.born, this.life, this.color, this.size, this.kind);
  final Offset origin;
  final Offset velocity;
  final double born;
  final double life;
  final Color color;
  final double size;
  final int kind; // 0 = جمرة، 1 = نجمة
}

/// المكتبة: صفين طاولات بمنظور، الشخصيات تدخل من اليمين وتمشي ورا الطاولة
/// لين كرسيها وتجلس تقرأ. اللي يحرق الروم يقوم وتطلع منه جمرات 🔥 ويمشي برا.
class LibraryScene extends StatefulWidget {
  const LibraryScene({
    super.key,
    required this.seats,
    this.myUid,
    this.onEvent,
    this.ready = true,
    this.place = Place.night,
  });

  /// الوقت والجو (ليل، غروب، مطر).
  final Place place;

  final List<Seat> seats;
  final String? myUid;
  final ValueChanged<SceneEvent>? onEvent;

  /// false while the seats are still loading: nothing is drawn and nobody counts as joining.
  final bool ready;

  @override
  State<LibraryScene> createState() => _LibrarySceneState();
}

class _LibrarySceneState extends State<LibraryScene> with SingleTickerProviderStateMixin {
  static const _walkSpeed = 95.0; // نقطة بالثانية
  static const _sitDur = 0.45;
  static const _standDur = 0.5;
  static const _cheerDur = 1.8;

  late final Ticker _ticker;
  double _now = 0;
  final _occupants = <String, _Occupant>{};
  final _particles = <_Particle>[];
  final _rnd = math.Random();
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    LibraryArt.precache(context);
  }

  @override
  void initState() {
    super.initState();
    _sync(widget.seats);
    _ticker = createTicker((elapsed) {
      setState(() {
        _now = elapsed.inMicroseconds / 1e6;
        _advance();
      });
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

  void _emit(SceneEventKind kind, Seat seat) {
    final cb = widget.onEvent;
    if (cb == null || !_initialized) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => cb(SceneEvent(kind, seat)));
  }

  void _sync(List<Seat> seats) {
    if (!widget.ready) return;
    final present = <String>{};
    for (final s in seats) {
      final key = '${s.index}_${s.sessionId}';
      present.add(key);
      final occ = _occupants[key];
      if (occ == null) {
        // أول ما تفتح المكتبة، الموجودين يكونون جالسين أصلًا.
        final o = _occupants[key] =
            _Occupant(s, _initialized ? _Phase.entering : _Phase.sitting, _now);
        if (_initialized) _emit(SceneEventKind.joined, s);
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

  bool _isSeated(_Occupant o) =>
      o.phase == _Phase.entering || o.phase == _Phase.sittingDown || o.phase == _Phase.sitting;

  void _beginExit(_Occupant o, SeatState state) {
    o.burned = state == SeatState.leaving;
    o.phase = state == SeatState.celebrating ? _Phase.cheering : _Phase.standingUp;
    o.phaseStart = _now;
    _emit(o.burned ? SceneEventKind.burned : SceneEventKind.completed, o.seat);
    _burst(o);
  }

  void _burst(_Occupant o) {
    final x = SceneLayout.seatX(o.seat.index);
    final y = SceneLayout.sitTop(o.seat.index) + SceneLayout.charHeight(o.row) * 0.3;
    final n = o.burned ? 22 : 18;
    for (var i = 0; i < n; i++) {
      final a = o.burned ? -math.pi / 2 + (_rnd.nextDouble() - 0.5) * 1.6 : _rnd.nextDouble() * math.pi * 2;
      final v = o.burned ? 30 + _rnd.nextDouble() * 60 : 60 + _rnd.nextDouble() * 90;
      _particles.add(_Particle(
        Offset(x + (_rnd.nextDouble() - 0.5) * 30, y),
        Offset(math.cos(a) * v, math.sin(a) * v),
        _now + _rnd.nextDouble() * (o.burned ? 0.9 : 0.2),
        1.0 + _rnd.nextDouble() * 0.9,
        o.burned
            ? [const Color(0xFFFF6B3D), const Color(0xFFFFB347), const Color(0xFFFF3D3D)][i % 3]
            : [const Color(0xFFFFD66B), const Color(0xFF8FE3A8), const Color(0xFFFFF3C4)][i % 3],
        1.6 + _rnd.nextDouble() * 2.2,
        o.burned ? 0 : 1,
      ));
    }
  }

  double _walkTime(int seatIndex) => (SceneLayout.entryX - SceneLayout.seatX(seatIndex)) / _walkSpeed;

  void _advance() {
    for (final o in _occupants.values) {
      final t = _now - o.phaseStart;
      void next(_Phase p) {
        o.phase = p;
        o.phaseStart = _now;
      }

      switch (o.phase) {
        case _Phase.entering:
          if (t >= _walkTime(o.seat.index)) next(_Phase.sittingDown);
        case _Phase.sittingDown:
          if (t >= _sitDur) next(_Phase.sitting);
        case _Phase.standingUp:
          if (t >= _standDur) next(_Phase.walkingOut);
        case _Phase.cheering:
          if (t >= _cheerDur) next(_Phase.walkingOut);
        case _Phase.walkingOut:
          if (t >= _walkTime(o.seat.index)) o.phase = _Phase.gone;
        case _Phase.sitting:
        case _Phase.gone:
          break;
      }
    }
    _occupants.removeWhere((_, o) => o.phase == _Phase.gone);
    _particles.removeWhere((p) => _now - p.born > p.life);
  }

  ({double x, double top, CharacterPose pose, CharacterMood mood, double alpha, double sit}) _render(_Occupant o) {
    final i = o.seat.index;
    final row = o.row;
    final seatX = SceneLayout.seatX(i);
    final sitTop = SceneLayout.sitTop(i);
    final standTop = sitTop - SceneLayout.standLift(row);
    final t = _now - o.phaseStart;
    final walkT = _walkTime(i);

    switch (o.phase) {
      case _Phase.entering:
        final p = Curves.easeOutCubic.transform((t / walkT).clamp(0.0, 1.0));
        return (
          x: SceneLayout.entryX + (seatX - SceneLayout.entryX) * p,
          top: standTop,
          pose: CharacterPose.walking,
          mood: CharacterMood.happy,
          alpha: 1,
          sit: 0,
        );
      case _Phase.sittingDown:
        final p = Curves.easeInOutCubic.transform((t / _sitDur).clamp(0.0, 1.0));
        return (
          x: seatX,
          top: standTop + (sitTop - standTop) * p,
          pose: p >= 1 ? CharacterPose.sitting : CharacterPose.standing,
          mood: CharacterMood.calm,
          alpha: 1,
          sit: p,
        );
      case _Phase.sitting:
        return (x: seatX, top: sitTop, pose: CharacterPose.sitting, mood: CharacterMood.focused, alpha: 1, sit: 1);
      case _Phase.standingUp:
        final p = Curves.easeOutBack.transform((t / _standDur).clamp(0.0, 1.0));
        return (
          x: seatX,
          top: sitTop + (standTop - sitTop) * p,
          pose: CharacterPose.standing,
          mood: CharacterMood.sad,
          alpha: 1,
          sit: (1 - p).clamp(0.0, 1.0),
        );
      case _Phase.cheering:
        final hop = (math.sin(t * math.pi * 3.2)).abs() * 10 * SceneLayout.scaleOf(row);
        return (x: seatX, top: standTop - hop, pose: CharacterPose.cheering, mood: CharacterMood.happy, alpha: 1, sit: 0);
      case _Phase.walkingOut:
      case _Phase.gone:
        final raw = (t / walkT).clamp(0.0, 1.0);
        final p = Curves.easeInCubic.transform(raw);
        return (
          x: seatX + (SceneLayout.entryX - seatX) * p,
          top: standTop,
          pose: CharacterPose.walking,
          mood: o.burned ? CharacterMood.sad : CharacterMood.happy,
          alpha: raw > 0.8 ? (1 - raw) / 0.2 : 1,
          sit: 0,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final glow = 0.94 + 0.06 * math.sin(_now * 2.1);
    final children = <Widget>[LibraryArt.layer(widget.place.background)];
    if (widget.place == Place.rain) {
      children.add(Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: RainPainter(_now)))));
    }
    final tags = <Widget>[];

    for (var row = 0; row < SceneLayout.rows; row++) {
      children
        ..add(LibraryArt.layer(LibraryArt.chairs(row)))
        ..add(LibraryArt.layer(LibraryArt.table(row)));
      final inRow = _occupants.values.where((o) => o.row == row).toList()
        // اللي يمشي يمر ورا الجالسين
        ..sort((a, b) {
          final wa = a.phase == _Phase.entering || a.phase == _Phase.walkingOut ? 0 : 1;
          final wb = b.phase == _Phase.entering || b.phase == _Phase.walkingOut ? 0 : 1;
          return wa != wb ? wa.compareTo(wb) : a.seat.index.compareTo(b.seat.index);
        });
      for (final o in inRow) {
        final r = _render(o);
        final w = SceneLayout.charWidth(row);
        final h = SceneLayout.charHeight(row);
        children.add(Positioned(
          left: r.x - w / 2,
          top: r.top,
          width: w,
          height: h,
          child: Opacity(
            opacity: r.alpha.clamp(0.0, 1.0),
            child: CustomPaint(
              painter: CharacterPainter(
                avatar: o.seat.avatar,
                pose: r.pose,
                mood: r.mood,
                time: _now,
                seed: o.seat.index + o.seat.uid.hashCode % 7,
                sit: r.sit,
                facingLeft: o.phase == _Phase.entering,
                clipBottom: r.pose == CharacterPose.sitting ? null : SceneLayout.clipLineFor(row, r.top),
              ),
            ),
          ),
        ));
        // الاسم فوق الراس: الجالس راسه أنزل
        tags.add(_tagFor(o, r.x, r.top + h * (CharacterPainter.seatedDrop * r.sit) / 150, r.alpha));
      }
      children
        ..add(LibraryArt.layer(LibraryArt.props(row)))
        ..add(Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: LampGlowPainter(row, glow: glow)))));
    }

    return SizedBox(
      width: SceneLayout.width,
      height: SceneLayout.height,
      child: ClipRect(
        child: Stack(children: [
          ...children,
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: AmbientPainter(_now)))),
          if (widget.place == Place.sunset)
            const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: SunsetGlowPainter()))),
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _ParticlesPainter(_particles, _now)))),
          const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: VignettePainter()))),
          ...tags,
        ]),
      ),
    );
  }

  Widget _tagFor(_Occupant o, double x, double top, double alpha) {
    final isMe = o.seat.uid == widget.myUid;
    final s = SceneLayout.scaleOf(o.row);
    final exiting = o.phase == _Phase.standingUp || o.phase == _Phase.cheering || o.phase == _Phase.walkingOut;
    final String text;
    final Color bg;
    Color fg = Colors.white;
    if (exiting && o.burned) {
      text = '🔥 ${o.seat.name}';
      bg = const Color(0xFFE5483A);
    } else if (exiting) {
      text = '⭐ ${o.seat.name}';
      bg = const Color(0xFF3FA66B);
    } else if (isMe) {
      text = 'أنت';
      bg = LibraryPalette.lamp;
      fg = const Color(0xFF3A2414);
    } else {
      text = o.seat.name;
      bg = const Color(0xFF15100D).withValues(alpha: 0.62);
    }
    return Positioned(
      left: x - 60,
      width: 120,
      top: top - 16 * s,
      child: IgnorePointer(
        child: Opacity(
          opacity: alpha.clamp(0.0, 1.0),
          child: Center(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 1.5 * s),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: isMe ? 0 : 0.10), width: 0.6),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 6, offset: const Offset(0, 2))],
              ),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5 * s, height: 1.35, fontWeight: FontWeight.w600, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ParticlesPainter extends CustomPainter {
  _ParticlesPainter(this.particles, this.now);
  final List<_Particle> particles;
  final double now;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final t = now - p.born;
      if (t < 0) continue;
      final k = (t / p.life).clamp(0.0, 1.0);
      final gravity = p.kind == 0 ? -18.0 : 80.0; // الجمر يطلع لفوق، النجوم تنزل
      final pos = p.origin + p.velocity * t + Offset(math.sin(t * 6 + p.size) * 4, 0.5 * gravity * t * t);
      final a = (1 - k) * (k < 0.1 ? k / 0.1 : 1);
      if (p.kind == 0) {
        canvas.drawCircle(
            pos,
            p.size * 2.4,
            Paint()
              ..blendMode = BlendMode.plus
              ..color = p.color.withValues(alpha: 0.25 * a));
        canvas.drawCircle(pos, p.size * (1 - k * 0.5), Paint()..color = p.color.withValues(alpha: a));
      } else {
        _star(canvas, pos, p.size * 1.4, t * 4, Paint()..color = p.color.withValues(alpha: a));
      }
    }
  }

  void _star(Canvas canvas, Offset c, double r, double rot, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rad = i.isEven ? r : r * 0.45;
      final a = rot + i * math.pi / 5;
      final p = c + Offset(math.cos(a) * rad, math.sin(a) * rad);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(_ParticlesPainter old) => true;
}

/// شخصيات وهمية للمعاينة والاختبارات.
List<Seat> demoSeats() => List.generate(
      7,
      (i) => Seat(
        index: [0, 2, 3, 5, 6, 8, 10][i],
        uid: 'u$i',
        name: ['سارة', 'محمد', 'ريم', 'عبدالله', 'نورة', 'فهد', 'لمى'][i],
        avatar: Avatar(
          skin: [1, 3, 0, 2, 4, 2, 1][i],
          hair: [5, 6, 1, 4, 3, 7, 2][i],
          hairColor: [3, 0, 2, 5, 1, 0, 6][i],
          outfit: [5, 4, 2, 6, 1, 4, 3][i],
        ),
        sessionId: 's$i',
        endsAt: DateTime(2026, 12, 10, 12),
      ),
    );
