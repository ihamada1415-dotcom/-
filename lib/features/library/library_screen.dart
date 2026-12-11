import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../ambience/ambience.dart';
import '../ambience/ambience_sheet.dart';
import '../../providers.dart';
import '../progress/progress.dart';
import '../social/room_sheet.dart';
import '../progress/progress_widgets.dart';
import '../../theme.dart';
import '../../ui/components.dart';
import '../avatar/character_painter.dart';
import '../rooms/room_models.dart';
import '../rooms/room_repository.dart';
import '../session/firebase_session_backend.dart';
import '../session/lifecycle_guard.dart';
import '../session/session_controller.dart';
import 'library_backdrop.dart';
import 'library_scene.dart';
import 'scene_layout.dart';

/// شاشة المكتبة. [roomId] = null يعني المكتبة العامة (نختار أول وحدة فيها مكان).
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.roomId});

  final String? roomId;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _Toast {
  _Toast(this.id, this.text, this.color);
  final int id;
  final String text;
  final Color color;
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  static const _durations = [10, 15, 25, 30, 45, 60, 90, 120];

  String? _roomId;
  Object? _error;
  int _minutes = 25;
  bool _joining = false;
  SessionController? _session;
  String? _mySessionId;
  bool _sawMySeat = false;
  final _toasts = <_Toast>[];
  var _toastId = 0;

  bool get _isPublic => widget.roomId == null;

  @override
  void initState() {
    super.initState();
    _resolveRoom();
    _sound = ref.read(soundServiceProvider);
    // نشغّل صوت الخلفية المختار أول ما تدخل
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final a = ref.read(ambienceProvider);
      _sound.setAmbient(a.ambient, a.volume);
    });
  }

  late final SoundService _sound;

  void _fx(Effect e) {
    if (ref.read(ambienceProvider).effects) _sound.play(e);
  }

  Future<void> _resolveRoom() async {
    if (!_isPublic) {
      setState(() => _roomId = widget.roomId);
      // نحفظها بـ "غرفي" عشان يرجع لها بسرعة
      final uid = ref.read(uidProvider);
      try {
        final room = await ref.read(roomRepositoryProvider).watchRoom(widget.roomId!).first;
        if (uid != null && !room.isPublic) await ref.read(socialRepositoryProvider).rememberRoom(uid, room);
        if (uid != null) await ref.read(socialRepositoryProvider).dismissInvite(uid, room.id);
      } catch (_) {}
      return;
    }
    try {
      final id = await ref.read(roomRepositoryProvider).publicRoomWithSpace();
      if (mounted) setState(() => _roomId = id);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _sound.pause();
    _session?.dispose();
    super.dispose();
  }

  // ───────────── الجلسة ─────────────
  Future<void> _sitDown() async {
    final profile = ref.read(profileProvider).value;
    var roomId = _roomId;
    if (profile == null || roomId == null || _joining) return;
    HapticFeedback.mediumImpact();
    setState(() => _joining = true);

    final rooms = ref.read(roomRepositoryProvider);
    final sessions = ref.read(sessionRepositoryProvider);
    final presence = ref.read(presenceProvider);
    final duration = Duration(minutes: _minutes);
    final sessionId = sessions.newSessionId();

    try {
      int seatIndex;
      while (true) {
        try {
          seatIndex = await rooms.takeSeat(
            roomId: roomId!,
            user: profile,
            sessionId: sessionId,
            endsAt: DateTime.now().add(duration),
          );
          break;
        } on RoomFullException {
          if (!_isPublic) rethrow;
          // المكتبة العامة امتلأت → ننتقل للي بعدها
          roomId = await rooms.publicRoomWithSpace();
          if (mounted) setState(() => _roomId = roomId);
        }
      }
      try {
        await sessions.create(id: sessionId, uid: profile.uid, roomId: roomId, durationMin: _minutes);
        await presence.enter(uid: profile.uid, roomId: roomId, seatIndex: seatIndex, sessionId: sessionId);
      } catch (_) {
        await rooms.freeSeat(roomId, seatIndex);
        rethrow;
      }

      final controller = SessionController(
        backend: FirebaseSessionBackend(
          rooms: rooms,
          sessions: sessions,
          presence: presence,
          uid: profile.uid,
          roomId: roomId,
          seatIndex: seatIndex,
          sessionId: sessionId,
        ),
        probe: PlatformScreenStateProbe(),
      )..addListener(_onSessionChanged);
      unawaited(WakelockPlus.enable().catchError((_) {}));
      controller.start(duration);
      _fx(Effect.sit);
      // أصدقاؤك يشوفون إنك تركّز الحين ويقدرون ينضمون
      unawaited(ref
          .read(socialRepositoryProvider)
          .setFocus(profile.uid,
              roomId: roomId,
              roomName: ref.read(roomProvider(roomId)).value?.name ?? 'المكتبة',
              endsAt: DateTime.now().add(duration))
          .catchError((_) {}));
      setState(() {
        _session = controller;
        _mySessionId = sessionId;
        _sawMySeat = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ما قدرنا نجلسك: $e')));
      }
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  /// لو السيرفر قوّم شخصيتي (مثلًا انقطع نتي فترة طويلة)، نحرق الجلسة هنا برضو.
  void _checkSeatStillMine(List<Seat> seats) {
    final s = _session;
    if (s == null || !s.isRunning) return;
    final mine = seats.where((x) => x.sessionId == _mySessionId).firstOrNull;
    if (mine != null && mine.state == SeatState.sitting) {
      _sawMySeat = true;
    } else if (_sawMySeat) {
      WidgetsBinding.instance.addPostFrameCallback((_) => s.burn(BurnReason.leftApp));
    }
  }

  SessionStatus? _lastStatus;

  void _onSessionChanged() {
    final s = _session;
    if (s == null) return;
    if (s.status == SessionStatus.burned && _lastStatus != s.status) {
      HapticFeedback.heavyImpact();
      _fx(Effect.burn);
    }
    if (s.status == SessionStatus.completed && _lastStatus != s.status) {
      HapticFeedback.mediumImpact();
      _fx(Effect.success);
    }
    _lastStatus = s.status;
    if (!s.isRunning) {
      final uid = ref.read(uidProvider);
      if (uid != null) unawaited(ref.read(socialRepositoryProvider).clearFocus(uid).catchError((_) {}));
    }
    if (mounted) setState(() {});
  }

  Future<void> _confirmLeave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تبي تطلع من المكتبة؟'),
        content: const Text('جلستك للحين شغّالة. لو طلعت، شخصيتك بتقوم من الكرسي قدام الكل وتنحسب روم محروق 🔥'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('أكمّل التركيز')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.fire),
            child: const Text('أطلع'),
          ),
        ],
      ),
    );
    if (ok == true) {
      _session?.giveUp();
    }
  }

  void _resetSession() {
    _session?.removeListener(_onSessionChanged);
    _session?.dispose();
    setState(() => _session = null);
  }

  // ───────────── الإشعارات ─────────────
  void _onSceneEvent(SceneEvent e) {
    final uid = ref.read(uidProvider);
    if (e.seat.uid == uid) return;
    final (text, color) = switch (e.kind) {
      SceneEventKind.joined => ('${e.seat.name} جلس يركز 📖', AppColors.amber),
      SceneEventKind.burned => ('${e.seat.name} حرق الروم 🔥', AppColors.fire),
      SceneEventKind.completed => ('${e.seat.name} خلّص جلسته ⭐', AppColors.success),
    };
    final toast = _Toast(_toastId++, text, color);
    setState(() {
      _toasts.insert(0, toast);
      if (_toasts.length > 3) _toasts.removeLast();
    });
    Future<void>.delayed(const Duration(milliseconds: 3600), () {
      if (mounted) setState(() => _toasts.remove(toast));
    });
  }

  // ───────────── الواجهة ─────────────
  @override
  Widget build(BuildContext context) {
    final roomId = _roomId;
    final session = _session;
    final running = session?.isRunning ?? false;
    final finished = session != null && !running;

    Widget body;
    if (_error != null) {
      body = Center(child: Text('صار خطأ: $_error'));
    } else if (roomId == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final seatsAsync = ref.watch(seatsProvider(roomId));
      final seats = seatsAsync.value ?? const <Seat>[];
      _checkSeatStillMine(seats);
      final room = ref.watch(roomProvider(roomId)).value;
      final mySeat = seats.where((s) => s.sessionId == _mySessionId).firstOrNull;

      body = Stack(children: [
        Column(children: [
          Expanded(
            child: ClipRect(
              child: DecoratedBox(
                decoration: const BoxDecoration(color: LibraryPalette.wallTop),
                child: SizedBox.expand(
                  child: FittedBox(
                    fit: BoxFit.fitWidth,
                    alignment: Alignment.bottomCenter,
                    child: LibraryScene(
                      seats: seats,
                      myUid: ref.watch(uidProvider),
                      onEvent: _onSceneEvent,
                      ready: seatsAsync.hasValue,
                      place: ref.watch(ambienceProvider.select((a) => a.place)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _BottomPanel(
            session: session,
            minutes: _minutes,
            durations: [if (ref.watch(isDemoProvider)) 1, ..._durations],
            joining: _joining,
            full: seats.length >= SceneLayout.seatCount && !_isPublic,
            seatNumber: mySeat == null ? null : mySeat.index + 1,
            onMinutes: (m) => setState(() => _minutes = m),
            onSit: _sitDown,
            onGiveUp: () => _session?.giveUp(),
          ),
        ]),
        // الشريط العلوي
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Column(children: [
              _TopBar(
                title: room?.name ?? 'المكتبة',
                code: room?.code,
                count: seats.length,
                onBack: running ? _confirmLeave : () => context.pop(),
                onInfo: room == null || room.isPublic ? null : () => showRoomSheet(context, room),
                onAmbience: () => showAmbienceSheet(context),
              ),
              const SizedBox(height: 10),
              for (final t in _toasts)
                Padding(
                  key: ValueKey(t.id),
                  padding: const EdgeInsets.only(bottom: 6),
                  child: FadeSlideIn(offset: -10, child: _ToastChip(toast: t)),
                ),
            ]),
          ),
        ),
        if (finished)
          Positioned.fill(
            child: _ResultOverlay(
              session: session,
              onAgain: _resetSession,
              onHome: () => context.go('/'),
            ),
          ),
      ]);
    }

    final scaffold = PopScope(
      canPop: !running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && running) _confirmLeave();
      },
      child: Scaffold(backgroundColor: AppColors.bg, body: body),
    );

    return session == null ? scaffold : LifecycleGuard(controller: session, child: scaffold);
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.code,
    required this.count,
    required this.onBack,
    this.onInfo,
    this.onAmbience,
  });

  final VoidCallback? onAmbience;

  final String title;
  final String? code;
  final int count;
  final VoidCallback onBack;
  final VoidCallback? onInfo;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      GlassIconButton(icon: Icons.arrow_forward_rounded, tooltip: 'رجوع', onTap: onBack),
      const SizedBox(width: 10),
      Expanded(
        child: GlassCard(
          radius: 22,
          blur: 14,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          tint: Colors.black,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w700, fontSize: 15)),
                Text(
                  code == null ? '$count يركزون الحين' : '$count يركزون · الكود $code',
                  style: const TextStyle(fontFamily: appFont, fontSize: 12, color: AppColors.textSecondary),
                ),
              ]),
            ),
            if (code != null)
              Semantics(
                button: true,
                label: 'الغرفة: الكود ودعوة الأصدقاء',
                child: Pressable(
                  onTap: onInfo ??
                      () {
                        Clipboard.setData(ClipboardData(text: code!));
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text('انسخ الكود $code — أرسله لأصحابك')));
                      },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.ios_share_rounded, size: 15, color: AppColors.amber),
                      SizedBox(width: 4),
                      Text('ادعُ',
                          style: TextStyle(
                              fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.amber)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
      if (onAmbience != null) ...[
        const SizedBox(width: 10),
        GlassIconButton(icon: Icons.headphones_rounded, tooltip: 'الجو والأصوات', onTap: onAmbience!),
      ],
    ]);
  }
}

class _ToastChip extends StatelessWidget {
  const _ToastChip({required this.toast});
  final _Toast toast;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: toast.color.withValues(alpha: 0.45)),
              ),
              child: Text(toast.text,
                  style: const TextStyle(
                      fontFamily: appFont, fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
            ),
          ),
        ),
      );
}

class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    required this.session,
    required this.minutes,
    required this.durations,
    required this.joining,
    required this.full,
    required this.seatNumber,
    required this.onMinutes,
    required this.onSit,
    required this.onGiveUp,
  });

  final SessionController? session;
  final int minutes;
  final List<int> durations;
  final bool joining;
  final bool full;
  final int? seatNumber;
  final ValueChanged<int> onMinutes;
  final VoidCallback onSit;
  final VoidCallback onGiveUp;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final t = Theme.of(context).textTheme;
    final Widget content;

    if (s != null && s.isRunning) {
      content = Row(key: const ValueKey('running'), children: [
        _RingTimer(remaining: s.remaining, total: s.duration, size: 116),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(seatNumber == null ? 'جالس تركز 📖' : 'جالس على الكرسي $seatNumber 📖', style: t.titleMedium),
            const SizedBox(height: 4),
            Text('قفل الشاشة عادي 🔒\nبس لا تطلع من التطبيق', style: t.bodySmall),
            const SizedBox(height: 12),
            HoldToConfirmButton(label: 'اضغط مطوّل للاستسلام', onConfirmed: onGiveUp),
          ]),
        ),
      ]);
    } else {
      content = Column(key: const ValueKey('idle'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('كم دقيقة بتركز؟', style: t.titleMedium),
          const Spacer(),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Text(
              minutes == 1 ? 'دقيقة تجربة' : '$minutes دقيقة',
              key: ValueKey(minutes),
              style: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w700, color: AppColors.amber),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        _DurationPicker(values: durations, selected: minutes, onChanged: onMinutes),
        const SizedBox(height: 16),
        PrimaryButton(
          label: full ? 'الغرفة ممتلئة' : 'اجلس وابدأ التركيز',
          icon: full ? null : Icons.chair_rounded,
          loading: joining,
          onPressed: full ? null : onSit,
        ),
      ]);
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AppColors.amber.withValues(alpha: 0.18))),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 30, offset: const Offset(0, -6))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(duration: const Duration(milliseconds: 280), child: content),
          ),
        ),
      ),
    );
  }
}

class _DurationPicker extends StatelessWidget {
  const _DurationPicker({required this.values, required this.selected, required this.onChanged});
  final List<int> values;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final v = values[i];
          final sel = v == selected;
          return Semantics(
            selected: sel,
            button: true,
            label: v == 1 ? 'دقيقة تجربة' : '$v دقيقة',
            child: Pressable(
              onTap: () => onChanged(v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: 62,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: sel
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [AppColors.amberLight, AppColors.amberDeep],
                        )
                      : null,
                  color: sel ? null : Colors.white.withValues(alpha: 0.05),
                  border: Border.all(color: sel ? Colors.transparent : AppColors.outline),
                  boxShadow: sel
                      ? [BoxShadow(color: AppColors.amber.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 4))]
                      : null,
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$v',
                      style: TextStyle(
                        fontFamily: appFont,
                        fontSize: 21,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: sel ? AppColors.onAmber : AppColors.text,
                      )),
                  Text(v == 1 ? 'تجربة' : 'دقيقة',
                      style: TextStyle(
                        fontFamily: appFont,
                        fontSize: 10.5,
                        color: sel ? AppColors.onAmber.withValues(alpha: 0.75) : AppColors.textTertiary,
                      )),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RingTimer extends StatelessWidget {
  const _RingTimer({required this.remaining, required this.total, this.size = 120});
  final Duration remaining;
  final Duration total;
  final double size;

  @override
  Widget build(BuildContext context) {
    final m = remaining.inMinutes.toString().padLeft(2, '0');
    final s = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    final progress = total.inSeconds == 0 ? 0.0 : 1 - remaining.inSeconds / total.inSeconds;
    return Semantics(
      label: 'باقي $m دقيقة و $s ثانية',
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: progress),
          duration: const Duration(milliseconds: 900),
          builder: (_, p, _) => CustomPaint(
            painter: _RingPainter(p),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text('$m:$s',
                      style: const TextStyle(
                        fontFamily: appFont,
                        fontSize: 27,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                        fontFeatures: [FontFeature.tabularFigures()],
                      )),
                ),
                const Text('باقي', style: TextStyle(fontFamily: appFont, fontSize: 11.5, color: AppColors.textTertiary)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 9.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2 + 2);
    canvas.drawArc(r, 0, math.pi * 2, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = Colors.white.withValues(alpha: 0.07));
    // المتبقي يقصر مع الوقت
    final sweep = math.pi * 2 * (1 - progress).clamp(0.0, 1.0);
    if (sweep <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: -math.pi / 2 + math.pi * 2,
        colors: const [AppColors.amberDeep, AppColors.amberLight, AppColors.amberDeep],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    canvas.drawArc(r, -math.pi / 2, sweep, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke + 8
          ..strokeCap = StrokeCap.round
          ..color = AppColors.amber.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawArc(r, -math.pi / 2, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

/// بطاقة النتيجة: نجاح ⭐ أو روم محروق 🔥.
class _ResultOverlay extends ConsumerWidget {
  const _ResultOverlay({required this.session, required this.onAgain, required this.onHome});
  final SessionController session;
  final VoidCallback onAgain;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final burned = session.status == SessionStatus.burned;
    final mins = session.duration.inMinutes;
    final profile = ref.watch(profileProvider).value;
    final accent = burned ? AppColors.fire : AppColors.success;
    final t = Theme.of(context).textTheme;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10 * v, sigmaY: 10 * v),
        child: ColoredBox(color: Colors.black.withValues(alpha: 0.5 * v), child: Opacity(opacity: v, child: child)),
      ),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: GlassCard(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.4, end: 1),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.elasticOut,
                  builder: (_, s, child) => Transform.scale(scale: s, child: child),
                  child: Center(
                    child: Container(
                      width: 132,
                      height: 132,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [accent.withValues(alpha: 0.35), accent.withValues(alpha: 0)]),
                      ),
                      child: profile == null
                          ? Center(child: Text(burned ? '🔥' : '⭐', style: const TextStyle(fontSize: 56)))
                          : Stack(alignment: Alignment.center, clipBehavior: Clip.hardEdge, children: [
                              Positioned(
                                top: 0,
                                child: Character(
                                  avatar: profile.avatar,
                                  width: 118,
                                  pose: burned ? CharacterPose.standing : CharacterPose.cheering,
                                  mood: burned ? CharacterMood.sad : CharacterMood.happy,
                                ),
                              ),
                              PositionedDirectional(
                                bottom: 6,
                                end: 8,
                                child: Text(burned ? '🔥' : '⭐', style: const TextStyle(fontSize: 34)),
                              ),
                            ]),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(burned ? 'حرقت الروم!' : 'كفو! خلّصت جلستك',
                    style: t.headlineSmall?.copyWith(color: accent), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text(
                  burned
                      ? (session.burnReason == BurnReason.leftApp
                          ? 'طلعت من التطبيق، وشخصيتك قامت من الكرسي قدام الكل.'
                          : 'استسلمت، وشخصيتك قامت من الكرسي.')
                      : 'ركزت $mins ${mins == 1 ? 'دقيقة' : 'دقيقة'} بدون ما تطلع. شخصيتك احتفلت قدام الكل 🎉',
                  style: t.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                if (!burned) ...[
                  const SizedBox(height: 16),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    InfoPill(icon: '🪙', text: '+$mins عملة'),
                    const SizedBox(width: 8),
                    InfoPill(icon: '⏱️', text: '$mins د', color: AppColors.success),
                  ]),
                  const SizedBox(height: 16),
                  LevelBar(level: ref.watch(levelProvider)),
                ],
                const SizedBox(height: 22),
                PrimaryButton(
                  label: burned ? 'جرّب مرة ثانية' : 'جلسة ثانية',
                  icon: Icons.refresh_rounded,
                  onPressed: onAgain,
                ),
                const SizedBox(height: 10),
                GhostButton(label: 'الرئيسية', onPressed: onHome),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
