import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../theme.dart';
import '../../ui/components.dart';
import '../progress/progress.dart';
import '../rooms/room_models.dart';

/// الأصدقاء: كودك، إضافة بكود، مين يركّز الحين (وتنضم له)، وترتيبكم.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final _code = TextEditingController();
  bool _adding = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final uid = ref.read(uidProvider);
    if (uid == null || _code.text.trim().length < 6) return;
    setState(() {
      _adding = true;
      _error = null;
    });
    try {
      final f = await ref.read(socialRepositoryProvider).addFriendByCode(uid, _code.text);
      _code.clear();
      HapticFeedback.mediumImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('صرت أنت و${f.name} أصدقاء 🤝')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _remove(UserProfile f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('تشيل ${f.name} من أصدقائك؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.fire),
            child: const Text('شيله'),
          ),
        ],
      ),
    );
    final uid = ref.read(uidProvider);
    if (ok == true && uid != null) await ref.read(socialRepositoryProvider).removeFriend(uid, f.uid);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final code = ref.watch(friendCodeProvider).value;
    final friends = ref.watch(friendsProvider);
    final me = ref.watch(profileProvider).value;
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('الأصدقاء')),
      body: AppBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            FadeSlideIn(
              child: GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('كودك', style: t.bodyMedium),
                  const SizedBox(height: 4),
                  Row(children: [
                    Text(code ?? '······',
                        style: const TextStyle(
                            fontFamily: appFont,
                            fontSize: 30,
                            letterSpacing: 5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.amberLight)),
                    const Spacer(),
                    if (code != null)
                      GlassIconButton(
                        icon: Icons.copy_rounded,
                        tooltip: 'نسخ كودك',
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: code));
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('انسخ كودك — أرسله لصاحبك يضيفك')));
                        },
                      ),
                  ]),
                  Text('أرسله لأصحابك، أو حط كودهم تحت', style: t.bodySmall),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _code,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 18, letterSpacing: 3, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(hintText: 'كود صاحبك', counterText: '', errorText: _error),
                        onChanged: (_) => setState(() => _error = null),
                        onSubmitted: (_) => _add(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 110,
                      child: PrimaryButton(label: 'أضف', loading: _adding, onPressed: _add),
                    ),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 20),
            friends.when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator())),
              error: (e, _) => Text('$e'),
              data: (list) {
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Column(children: [
                      const Text('👥', style: TextStyle(fontSize: 44)),
                      const SizedBox(height: 8),
                      Text('ما عندك أصدقاء للحين', style: t.titleMedium),
                      Text('التركيز مع أحد تعرفه أسهل بكثير', style: t.bodyMedium),
                    ]),
                  );
                }
                final focusing = list.where((f) => f.focusingAt(now)).toList()
                  ..sort((a, b) => a.focus!.endsAt.compareTo(b.focus!.endsAt));
                // الترتيب: أنت وأصدقاؤك حسب مجموع التركيز
                final board = [...list, ?me]..sort((a, b) => b.totalFocusMin.compareTo(a.totalFocusMin));
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (focusing.isNotEmpty) ...[
                    Text('يركّزون الحين', style: t.titleMedium),
                    const SizedBox(height: 8),
                    for (final f in focusing)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _FocusingCard(friend: f, now: now),
                      ),
                    const SizedBox(height: 12),
                  ],
                  Text('الترتيب', style: t.titleMedium),
                  Text('مجموع دقائق التركيز', style: t.bodySmall),
                  const SizedBox(height: 8),
                  GlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Column(children: [
                      for (final (i, f) in board.indexed)
                        _BoardRow(
                          rank: i + 1,
                          profile: f,
                          isMe: f.uid == me?.uid,
                          focusing: f.focusingAt(now),
                          onLongPress: f.uid == me?.uid ? null : () => _remove(f),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Text('اضغط مطوّل على صديق عشان تشيله', style: t.bodySmall, textAlign: TextAlign.center),
                ]);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FocusingCard extends StatelessWidget {
  const _FocusingCard({required this.friend, required this.now});
  final UserProfile friend;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final left = friend.focus!.endsAt.difference(now).inMinutes + 1;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(children: [
        Stack(children: [
          CharacterBust(avatar: friend.avatar, size: 48),
          const PositionedDirectional(bottom: 0, end: 0, child: _LiveDot()),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(friend.name, style: t.titleMedium),
            Text('في ${friend.focus!.roomName} · باقي $left د', style: t.bodySmall),
          ]),
        ),
        SizedBox(
          width: 96,
          child: PrimaryButton(
            label: 'انضم',
            onPressed: () {
              context.push('/library/${friend.focus!.roomId}');
            },
          ),
        ),
      ]),
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) => Container(
        width: 13,
        height: 13,
        decoration: BoxDecoration(
          color: AppColors.success,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.surface, width: 2),
        ),
      );
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({
    required this.rank,
    required this.profile,
    required this.isMe,
    required this.focusing,
    this.onLongPress,
  });

  final int rank;
  final UserProfile profile;
  final bool isMe;
  final bool focusing;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final medal = switch (rank) { 1 => '🥇', 2 => '🥈', 3 => '🥉', _ => '$rank' };
    final lv = Level.fromMinutes(profile.totalFocusMin);
    final h = profile.totalFocusMin ~/ 60, m = profile.totalFocusMin % 60;
    return GestureDetector(
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        decoration: isMe
            ? BoxDecoration(color: AppColors.amber.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12))
            : null,
        child: Row(children: [
          SizedBox(width: 30, child: Text(medal, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17))),
          const SizedBox(width: 6),
          Stack(children: [
            CharacterBust(avatar: profile.avatar, size: 38, ring: false),
            if (focusing) const PositionedDirectional(bottom: 0, end: 0, child: _LiveDot()),
          ]),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(isMe ? '${profile.name} (أنت)' : profile.name, style: t.bodyLarge, maxLines: 1),
              Text('مستوى ${lv.number} · ${lv.title}', style: t.bodySmall),
            ]),
          ),
          Text(h > 0 ? '$h س ${m > 0 ? '$m د' : ''}' : '$m د',
              style: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w700, color: AppColors.text)),
        ]),
      ),
    );
  }
}
