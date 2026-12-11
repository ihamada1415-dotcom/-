import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../theme.dart';
import '../../ui/components.dart';
import '../rooms/room_models.dart';

/// ورقة الغرفة الخاصة: الكود، دعوة الأصدقاء، وتغيير الاسم لصاحب الغرفة.
Future<void> showRoomSheet(BuildContext context, Room room) => showGlassSheet<void>(context, _RoomSheet(room: room));

class _RoomSheet extends ConsumerStatefulWidget {
  const _RoomSheet({required this.room});
  final Room room;

  @override
  ConsumerState<_RoomSheet> createState() => _RoomSheetState();
}

class _RoomSheetState extends ConsumerState<_RoomSheet> {
  final _invited = <String>{};
  late final _name = TextEditingController(text: widget.room.name);
  bool _editing = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _invite(UserProfile friend) async {
    final me = ref.read(profileProvider).value;
    if (me == null) return;
    HapticFeedback.selectionClick();
    setState(() => _invited.add(friend.uid));
    try {
      await ref.read(socialRepositoryProvider).invite(from: me, toUid: friend.uid, room: widget.room);
    } catch (e) {
      if (mounted) setState(() => _invited.remove(friend.uid));
    }
  }

  Future<void> _rename() async {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    await ref.read(socialRepositoryProvider).renameRoom(widget.room.id, n);
    if (mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final room = widget.room;
    final isOwner = room.ownerUid != null && room.ownerUid == ref.watch(uidProvider);
    final friends = ref.watch(friendsProvider).value ?? const <UserProfile>[];
    final now = DateTime.now();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (_editing)
        Row(children: [
          Expanded(
            child: TextField(
              controller: _name,
              autofocus: true,
              maxLength: 24,
              decoration: const InputDecoration(hintText: 'اسم الغرفة', counterText: ''),
              onSubmitted: (_) => _rename(),
            ),
          ),
          const SizedBox(width: 8),
          GlassIconButton(icon: Icons.check_rounded, tooltip: 'حفظ', onTap: _rename),
        ])
      else
        Row(children: [
          Expanded(child: Text(room.name, style: t.headlineSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (isOwner)
            GlassIconButton(icon: Icons.edit_rounded, tooltip: 'غيّر الاسم', onTap: () => setState(() => _editing = true)),
        ]),
      const SizedBox(height: 14),
      // الكود
      Semantics(
        button: true,
        label: 'نسخ كود الغرفة ${room.code}',
        child: Pressable(
          onTap: () {
            Clipboard.setData(ClipboardData(text: room.code ?? ''));
            HapticFeedback.selectionClick();
            ScaffoldMessenger.maybeOf(context)
                ?.showSnackBar(SnackBar(content: Text('انسخ الكود ${room.code} — أرسله لأصحابك')));
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.amber.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
            ),
            child: Row(children: [
              Text('كود الغرفة', style: t.bodyMedium),
              const Spacer(),
              Text(room.code ?? '',
                  style: const TextStyle(
                      fontFamily: appFont,
                      fontSize: 22,
                      letterSpacing: 4,
                      fontWeight: FontWeight.w700,
                      color: AppColors.amberLight)),
              const SizedBox(width: 10),
              const Icon(Icons.copy_rounded, size: 18, color: AppColors.amber),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 18),
      Text('ادعُ أصدقاءك', style: t.titleMedium),
      const SizedBox(height: 6),
      if (friends.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text('ما عندك أصدقاء للحين. أضفهم بكودهم من صفحة الأصدقاء 👥', style: t.bodySmall),
        )
      else
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: ListView(shrinkWrap: true, children: [
            for (final f in friends)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  CharacterBust(avatar: f.avatar, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(f.name, style: t.bodyLarge),
                      Text(
                        f.focus?.roomId == room.id && f.focusingAt(now)
                            ? 'معك بالغرفة 📖'
                            : f.focusingAt(now)
                                ? 'يركّز في ${f.focus!.roomName}'
                                : 'متاح',
                        style: t.bodySmall,
                      ),
                    ]),
                  ),
                  SizedBox(
                    height: 36,
                    child: _invited.contains(f.uid)
                        ? const Center(
                            child: Text('انرسلت ✓',
                                style: TextStyle(fontFamily: appFont, color: AppColors.success, fontSize: 13)))
                        : TextButton(onPressed: () => _invite(f), child: const Text('ادعُ')),
                  ),
                ]),
              ),
          ]),
        ),
    ]);
  }
}
