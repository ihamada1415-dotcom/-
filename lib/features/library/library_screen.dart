import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../providers.dart';
import '../../theme.dart';
import '../rooms/room_models.dart';
import '../rooms/room_repository.dart';
import '../session/firebase_session_backend.dart';
import '../session/lifecycle_guard.dart';
import '../session/session_controller.dart';
import 'library_scene.dart';
import 'scene_layout.dart';

/// شاشة المكتبة. [roomId] = null يعني المكتبة العامة (نختار أول وحدة فيها مكان).
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, this.roomId});

  final String? roomId;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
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

  bool get _isPublic => widget.roomId == null;

  @override
  void initState() {
    super.initState();
    _resolveRoom();
  }

  Future<void> _resolveRoom() async {
    if (!_isPublic) {
      setState(() => _roomId = widget.roomId);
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
    _session?.dispose();
    super.dispose();
  }

  Future<void> _sitDown() async {
    final profile = ref.read(profileProvider).value;
    var roomId = _roomId;
    if (profile == null || roomId == null || _joining) return;
    setState(() => _joining = true);

    final rooms = ref.read(roomRepositoryProvider);
    final sessions = ref.read(sessionRepositoryProvider);
    final presence = ref.read(presenceServiceProvider);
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
        await sessions.create(
            id: sessionId, uid: profile.uid, roomId: roomId, durationMin: _minutes);
        await presence.enter(
            uid: profile.uid, roomId: roomId, seatIndex: seatIndex, sessionId: sessionId);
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
      setState(() {
        _session = controller;
        _mySessionId = sessionId;
        _sawMySeat = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('ما قدرنا نجلسك: $e')));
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

  void _onSessionChanged() {
    final s = _session;
    if (s == null) return;
    if (s.status == SessionStatus.burned) HapticFeedback.heavyImpact();
    if (mounted) setState(() {});
  }

  Future<void> _confirmGiveUp() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تبي تستسلم؟'),
        content: const Text('شخصيتك بتقوم من الكرسي وتطلع من المكتبة، والكل بيشوفها 🔥'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('أكمّل')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.fire),
            child: const Text('استسلم'),
          ),
        ],
      ),
    );
    if (ok == true) _session?.giveUp();
  }

  void _resetSession() {
    _session?.removeListener(_onSessionChanged);
    _session?.dispose();
    setState(() => _session = null);
  }

  @override
  Widget build(BuildContext context) {
    final roomId = _roomId;
    final session = _session;
    final running = session?.isRunning ?? false;

    Widget body;
    if (_error != null) {
      body = Center(child: Text('صار خطأ: $_error'));
    } else if (roomId == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final seats = ref.watch(seatsProvider(roomId)).value ?? const <Seat>[];
      _checkSeatStillMine(seats);
      final room = ref.watch(roomProvider(roomId)).value;
      body = Column(
        children: [
          _TopBar(
            title: room?.name ?? 'المكتبة',
            code: room?.code,
            count: seats.length,
            session: session,
            onBack: running ? _confirmGiveUp : () => context.pop(),
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.contain,
              child: LibraryScene(seats: seats, myUid: ref.watch(uidProvider)),
            ),
          ),
          _BottomPanel(
            session: session,
            minutes: _minutes,
            durations: _durations,
            joining: _joining,
            full: seats.length >= SceneLayout.seatCount && !_isPublic,
            onMinutes: (m) => setState(() => _minutes = m),
            onSit: _sitDown,
            onGiveUp: _confirmGiveUp,
            onAgain: _resetSession,
            onHome: () => context.go('/'),
          ),
        ],
      );
    }

    final scaffold = PopScope(
      canPop: !running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && running) _confirmGiveUp();
      },
      child: Scaffold(body: SafeArea(child: body)),
    );

    return session == null ? scaffold : LifecycleGuard(controller: session, child: scaffold);
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.code,
    required this.count,
    required this.session,
    required this.onBack,
  });

  final String title;
  final String? code;
  final int count;
  final SessionController? session;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
      child: Row(
        children: [
          IconButton(onPressed: onBack, icon: const Icon(Icons.arrow_back)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                Text(
                  [
                    '$count/${SceneLayout.seatCount} يركزون',
                    if (code != null) 'الكود: $code',
                  ].join('  ·  '),
                  style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.65)),
                ),
              ],
            ),
          ),
          if (code != null)
            IconButton(
              tooltip: 'نسخ الكود',
              icon: const Icon(Icons.copy, size: 20),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code!));
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('انسخ الكود وأرسله لأصحابك')));
              },
            ),
          if (s != null && s.isRunning) _Countdown(remaining: s.remaining),
        ],
      ),
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.remaining});
  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final m = remaining.inMinutes.toString().padLeft(2, '0');
    final s = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.woodDark,
        border: Border.all(color: AppColors.lamp, width: 2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$m:$s',
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: AppColors.lamp,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    required this.session,
    required this.minutes,
    required this.durations,
    required this.joining,
    required this.full,
    required this.onMinutes,
    required this.onSit,
    required this.onGiveUp,
    required this.onAgain,
    required this.onHome,
  });

  final SessionController? session;
  final int minutes;
  final List<int> durations;
  final bool joining;
  final bool full;
  final ValueChanged<int> onMinutes;
  final VoidCallback onSit;
  final VoidCallback onGiveUp;
  final VoidCallback onAgain;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final Widget content;

    if (s == null) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('كم دقيقة بتركز؟', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in durations)
                ChoiceChip(
                  label: Text('$d د'),
                  selected: d == minutes,
                  onSelected: (_) => onMinutes(d),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: joining || full ? null : onSit,
            child: Text(full ? 'المكتبة ممتلئة' : (joining ? 'قاعد تجلس...' : 'اجلس وابدأ التركيز')),
          ),
          const SizedBox(height: 6),
          Text(
            'إذا طلعت من التطبيق أو استسلمت، شخصيتك بتقوم من الكرسي 🔥',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.6)),
          ),
        ],
      );
    } else if (s.isRunning) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'لا تطلع من التطبيق! قفل الشاشة عادي 🔒',
            style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onGiveUp, child: const Text('استسلام')),
        ],
      );
    } else {
      final burned = s.status == SessionStatus.burned;
      final mins = s.duration.inMinutes;
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            burned ? '🔥 حرقت الروم!' : '⭐ أحسنت!',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: burned ? AppColors.fire : AppColors.success,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            burned
                ? (s.burnReason == BurnReason.leftApp
                    ? 'طلعت من التطبيق، وشخصيتك قامت من الكرسي.'
                    : 'استسلمت، وشخصيتك قامت من الكرسي.')
                : 'ركزت $mins دقيقة وكسبت $mins عملة 🪙',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: onHome, child: const Text('الرئيسية'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: onAgain, child: const Text('جلسة ثانية'))),
            ],
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: const BoxDecoration(
        color: Color(0xFF1E2530),
        border: Border(top: BorderSide(color: AppColors.woodDark, width: 3)),
      ),
      child: content,
    );
  }
}
