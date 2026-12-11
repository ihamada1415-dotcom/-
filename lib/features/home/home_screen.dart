import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../progress/progress.dart';
import '../social/social_repository.dart';
import '../progress/progress_widgets.dart';
import '../../theme.dart';
import '../../ui/components.dart';
import '../library/library_scene.dart';
import '../library/scene_layout.dart';
import '../rooms/room_models.dart';
import '../rooms/room_repository.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static String _greeting(DateTime now) {
    final h = now.hour;
    if (h < 5) return 'سهرانين؟';
    if (h < 12) return 'صباح الخير';
    if (h < 17) return 'هلا والله';
    return 'مساء الخير';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final summary = ref.watch(focusSummaryProvider);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              FadeSlideIn(
                child: Row(children: [
                  Semantics(
                    button: true,
                    label: 'تعديل شخصيتك',
                    child: Pressable(
                      onTap: () => context.push('/avatar'),
                      child: CharacterBust(avatar: profile.avatar, size: 56),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_greeting(DateTime.now()), style: t.bodyMedium),
                      Text(profile.name, style: t.headlineSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      SizedBox(width: 150, child: LevelBar(level: ref.watch(levelProvider), compact: true)),
                    ]),
                  ),
                  InfoPill(icon: '🪙', text: '${profile.coins}'),
                ]),
              ),
              if (ref.watch(isDemoProvider)) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: Text(
                    '🧪 نسخة تجريبية: الشخصيات اللي بالمكتبة وهمية، والسجل السابق تجريبي',
                    style: t.bodySmall,
                  ),
                ),
              ],
              const SizedBox(height: 22),
              FadeSlideIn(
                delay: const Duration(milliseconds: 60),
                child: _TodayStrip(summary: summary),
              ),
              for (final inv in ref.watch(invitesProvider).value ?? const <RoomInvite>[])
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: FadeSlideIn(child: _InviteBanner(invite: inv)),
                ),
              const SizedBox(height: 18),
              const FadeSlideIn(delay: Duration(milliseconds: 100), child: _FriendsCard()),
              const SizedBox(height: 16),
              const FadeSlideIn(delay: Duration(milliseconds: 120), child: _PublicLibraryCard()),
              const SizedBox(height: 16),
              const FadeSlideIn(delay: Duration(milliseconds: 180), child: _PrivateRoomsCard()),
              const SizedBox(height: 16),
              FadeSlideIn(
                delay: const Duration(milliseconds: 240),
                child: Pressable(
                  onTap: () => context.push('/stats'),
                  child: GlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    child: Row(children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.amber.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(Icons.insights_rounded, color: AppColors.amber),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('سجلّك وإحصائياتك', style: t.titleMedium),
                          Text('${summary.successCount} جلسة ناجحة · ${summary.burnedCount} روم محروق',
                              style: t.bodySmall),
                        ]),
                      ),
                      const Icon(Icons.chevron_left_rounded, color: AppColors.textTertiary),
                    ]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodayStrip extends StatelessWidget {
  const _TodayStrip({required this.summary});
  final FocusSummary summary;

  @override
  Widget build(BuildContext context) {
    Widget tile(String emoji, String value, String label) => Expanded(
          child: Column(children: [
            Text(emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 4),
            Text(value,
                style: const TextStyle(
                    fontFamily: appFont, fontSize: 21, fontWeight: FontWeight.w700, color: AppColors.text)),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ]),
        );
    Widget divider() => Container(width: 1, height: 44, color: AppColors.outline);

    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Row(children: [
        tile('⏱️', '${summary.todayMinutes}', 'دقيقة اليوم'),
        divider(),
        tile('🔥', '${summary.streakDays}', summary.streakDays == 1 ? 'يوم متتالي' : 'أيام متتالية'),
        divider(),
        tile('⭐', '${summary.successCount}', 'جلسة ناجحة'),
      ]),
    );
  }
}

class _PublicLibraryCard extends ConsumerWidget {
  const _PublicLibraryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seatsAsync = ref.watch(seatsProvider('${RoomRepository.publicPrefix}1'));
    final seats = seatsAsync.value ?? const <Seat>[];
    final t = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: 'ادخل المكتبة العامة، ${seats.length} يركزون الحين',
      child: Pressable(
        onTap: () => context.push('/library/public'),
        child: Container(
          height: 330,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 30, offset: const Offset(0, 14))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(fit: StackFit.expand, children: [
              IgnorePointer(
                child: FittedBox(
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomCenter,
                  child: LibraryScene(seats: seats, myUid: ref.watch(uidProvider), ready: seatsAsync.hasValue),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x55000000), Colors.transparent, Color(0xAA120E0C), Color(0xF2120E0C)],
                    stops: [0, 0.3, 0.72, 1],
                  ),
                ),
              ),
              const PositionedDirectional(top: 14, start: 14, child: _LiveChip()),
              Positioned(
                left: 18,
                right: 18,
                bottom: 18,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('المكتبة العامة', style: t.headlineSmall),
                      const SizedBox(height: 2),
                      Text(
                        seats.isEmpty
                            ? 'فاضية… كن أول واحد يجلس'
                            : '${seats.length} من ${SceneLayout.seatCount} يركزون الحين',
                        style: t.bodyMedium?.copyWith(color: AppColors.text.withValues(alpha: 0.8)),
                      ),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.amber,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.45), blurRadius: 18)],
                    ),
                    child: const Text('ادخل',
                        style: TextStyle(
                            fontFamily: appFont, fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.onAmber)),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _LiveChip extends StatefulWidget {
  const _LiveChip();

  @override
  State<_LiveChip> createState() => _LiveChipState();
}

class _LiveChipState extends State<_LiveChip> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.fire,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.fire.withValues(alpha: 0.7 * (1 - _c.value)),
                    blurRadius: 2,
                    spreadRadius: 6 * _c.value,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 7),
          const Text('مباشر',
              style: TextStyle(fontFamily: appFont, fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.text)),
        ]),
      );
}

class _PrivateRoomsCard extends ConsumerWidget {
  const _PrivateRoomsCard();

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = await showGlassSheet<String>(context, const _CreateRoomSheet());
    if (name == null || !context.mounted) return;
    final uid = ref.read(uidProvider)!;
    final room = await ref
        .read(roomRepositoryProvider)
        .createPrivateRoom(name: name.isEmpty ? 'غرفتنا' : name, ownerUid: uid);
    if (context.mounted) context.push('/library/${room.id}');
  }

  Future<void> _join(BuildContext context, WidgetRef ref) async {
    final room = await showGlassSheet<Room>(context, const _JoinRoomSheet());
    if (room != null && context.mounted) context.push('/library/${room.id}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF8A3644).withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Center(child: Text('🔑', style: TextStyle(fontSize: 20))),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('غرفة خاصة مع أصحابك', style: t.titleMedium),
              Text('سوّ غرفة وعطهم الكود، أو ادخل بكود', style: t.bodySmall),
            ]),
          ),
        ]),
        for (final r in (ref.watch(myRoomsProvider).value ?? const <RecentRoom>[]).take(3))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Pressable(
              onTap: () => context.push('/library/${r.id}'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Row(children: [
                  const Icon(Icons.meeting_room_outlined, size: 19, color: AppColors.textSecondary),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r.name, style: t.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if (r.code != null) Text(r.code!, style: t.bodySmall?.copyWith(letterSpacing: 2)),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_left_rounded, color: AppColors.textTertiary, size: 20),
                ]),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: GhostButton(label: 'إنشاء غرفة', icon: Icons.add_rounded, onPressed: () => _create(context, ref))),
          const SizedBox(width: 10),
          Expanded(child: GhostButton(label: 'دخول بكود', icon: Icons.key_rounded, onPressed: () => _join(context, ref))),
        ]),
      ]),
    );
  }
}

class _CreateRoomSheet extends StatefulWidget {
  const _CreateRoomSheet();

  @override
  State<_CreateRoomSheet> createState() => _CreateRoomSheetState();
}

class _CreateRoomSheetState extends State<_CreateRoomSheet> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('غرفة جديدة', style: t.titleLarge, textAlign: TextAlign.center),
      const SizedBox(height: 4),
      Text('بنعطيك كود من ٦ خانات ترسله لأصحابك', style: t.bodyMedium, textAlign: TextAlign.center),
      const SizedBox(height: 18),
      TextField(
        controller: _c,
        autofocus: true,
        maxLength: 24,
        decoration: const InputDecoration(hintText: 'اسم الغرفة (مثلًا: شلة المذاكرة)', counterText: ''),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      const SizedBox(height: 16),
      PrimaryButton(label: 'إنشاء', onPressed: () => Navigator.pop(context, _c.text.trim())),
    ]);
  }
}

class _JoinRoomSheet extends ConsumerStatefulWidget {
  const _JoinRoomSheet();

  @override
  ConsumerState<_JoinRoomSheet> createState() => _JoinRoomSheetState();
}

class _JoinRoomSheetState extends ConsumerState<_JoinRoomSheet> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_c.text.length < 6) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final room = await ref.read(roomRepositoryProvider).findByCode(_c.text);
      if (mounted) Navigator.pop(context, room);
    } catch (e) {
      HapticFeedback.heavyImpact();
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final code = _c.text;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('دخول بكود', style: t.titleLarge, textAlign: TextAlign.center),
      const SizedBox(height: 4),
      Text('اكتب الكود اللي أرسله لك صاحبك', style: t.bodyMedium, textAlign: TextAlign.center),
      const SizedBox(height: 20),
      // خانات الكود (حقل مخفي يستقبل الكتابة)
      GestureDetector(
        onTap: () => _focus.requestFocus(),
        child: Stack(children: [
          Opacity(
            opacity: 0,
            child: TextField(
              controller: _c,
              focusNode: _focus,
              autofocus: true,
              maxLength: 6,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
                TextInputFormatter.withFunction(
                    (o, n) => n.copyWith(text: n.text.toUpperCase())),
              ],
              onChanged: (_) {
                setState(() => _error = null);
                if (_c.text.length == 6) _submit();
              },
            ),
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 6; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 44,
                  height: 56,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _error != null
                          ? AppColors.fire
                          : i == code.length
                              ? AppColors.amber
                              : AppColors.outline,
                      width: i == code.length ? 1.8 : 1,
                    ),
                  ),
                  child: Text(i < code.length ? code[i] : '',
                      style: const TextStyle(
                          fontFamily: appFont, fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.text)),
                ),
            ]),
          ),
        ]),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 200),
        child: _error == null
            ? const SizedBox(height: 16)
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!, style: const TextStyle(color: AppColors.fire), textAlign: TextAlign.center),
              ),
      ),
      PrimaryButton(label: 'دخول', loading: _loading, onPressed: code.length == 6 ? _submit : null),
    ]);
  }
}


/// صديق دعاك لغرفة.
class _InviteBanner extends ConsumerWidget {
  const _InviteBanner({required this.invite});
  final RoomInvite invite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      tint: const Color(0xFF3A2A16),
      child: Row(children: [
        const Text('✉️', style: TextStyle(fontSize: 24)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${invite.fromName} يدعوك', style: t.titleMedium),
            Text('لغرفة «${invite.roomName}»', style: t.bodySmall),
          ]),
        ),
        TextButton(
          onPressed: () => context.push('/library/${invite.roomId}'),
          child: const Text('انضم'),
        ),
        IconButton(
          tooltip: 'تجاهل',
          icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textTertiary),
          onPressed: () {
            final uid = ref.read(uidProvider);
            if (uid != null) ref.read(socialRepositoryProvider).dismissInvite(uid, invite.roomId);
          },
        ),
      ]),
    );
  }
}

/// الأصدقاء: صورهم، واللي يركّز الحين عليه نقطة خضرا.
class _FriendsCard extends ConsumerWidget {
  const _FriendsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final friends = ref.watch(friendsProvider).value ?? const <UserProfile>[];
    final now = DateTime.now();
    final live = friends.where((f) => f.focusingAt(now)).length;
    final shown = [...friends]..sort((a, b) => (b.focusingAt(now) ? 1 : 0) - (a.focusingAt(now) ? 1 : 0));
    return Pressable(
      onTap: () => context.push('/friends'),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Center(child: Text('👥', style: TextStyle(fontSize: 20))),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الأصدقاء', style: t.titleMedium),
              Text(
                friends.isEmpty
                    ? 'أضف أصحابك بالكود وركّزوا سوا'
                    : live > 0
                        ? '$live يركّزون الحين — انضم لهم'
                        : '${friends.length} أصدقاء',
                style: t.bodySmall?.copyWith(color: live > 0 ? AppColors.success : null),
              ),
            ]),
          ),
          SizedBox(
            width: 30.0 + 22 * (shown.take(4).length - 1).clamp(0, 3),
            height: 34,
            child: Stack(children: [
              for (final (i, f) in shown.take(4).indexed)
                PositionedDirectional(
                  start: i * 22.0,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: f.focusingAt(now) ? AppColors.success : AppColors.surface, width: 2),
                    ),
                    child: CharacterBust(avatar: f.avatar, size: 30, ring: false),
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_left_rounded, color: AppColors.textTertiary),
        ]),
      ),
    );
  }
}
