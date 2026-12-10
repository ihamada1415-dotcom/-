import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../theme.dart';
import '../avatar/pixel_avatar_painter.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _createRoom(BuildContext context, WidgetRef ref) async {
    final name = await _prompt(context,
        title: 'غرفة خاصة جديدة', hint: 'اسم الغرفة (مثلاً: شلة المذاكرة)', action: 'إنشاء');
    if (name == null || !context.mounted) return;
    final uid = ref.read(uidProvider)!;
    final room = await ref
        .read(roomRepositoryProvider)
        .createPrivateRoom(name: name.isEmpty ? 'غرفة خاصة' : name, ownerUid: uid);
    if (context.mounted) context.push('/library/${room.id}');
  }

  Future<void> _joinRoom(BuildContext context, WidgetRef ref) async {
    final code = await _prompt(context,
        title: 'دخول غرفة خاصة', hint: 'الكود (6 خانات)', action: 'دخول', upper: true);
    if (code == null || code.isEmpty || !context.mounted) return;
    try {
      final room = await ref.read(roomRepositoryProvider).findByCode(code);
      if (context.mounted) context.push('/library/${room.id}');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<String?> _prompt(BuildContext context,
      {required String title, required String hint, required String action, bool upper = false}) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: upper ? TextCapitalization.characters : TextCapitalization.none,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(action)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: () => context.push('/avatar'),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.wall,
                      border: Border.all(color: AppColors.woodDark, width: 3),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: PixelAvatar(avatar: profile.avatar, pixelSize: 5),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('هلا ${profile.name} 👋',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text('🪙 ${profile.coins} عملة   ·   ⏱ ${profile.totalFocusMin} دقيقة'),
                      TextButton.icon(
                        onPressed: () => context.push('/avatar'),
                        icon: const Icon(Icons.edit, size: 16),
                        label: const Text('عدّل شخصيتك'),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            _Card(
              emoji: '📚',
              title: 'المكتبة العامة',
              subtitle: 'اجلس مع ناس من كل مكان وركّزوا مع بعض',
              child: FilledButton(
                onPressed: () => context.push('/library/public'),
                child: const Text('ادخل المكتبة'),
              ),
            ),
            const SizedBox(height: 14),
            _Card(
              emoji: '🔑',
              title: 'غرفة خاصة',
              subtitle: 'سوّ غرفة وعطِ الكود لأصحابك، أو ادخل غرفة بكودها',
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _createRoom(context, ref),
                      child: const Text('إنشاء'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _joinRoom(context, ref),
                      child: const Text('دخول بكود'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ListTile(
              onTap: () => context.push('/stats'),
              leading: const Text('📈', style: TextStyle(fontSize: 22)),
              title: const Text('سجلّي'),
              trailing: const Icon(Icons.chevron_left),
              shape: RoundedRectangleBorder(
                side: const BorderSide(color: AppColors.woodDark, width: 2),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.emoji, required this.title, required this.subtitle, required this.child});
  final String emoji;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF232C38),
          border: Border.all(color: AppColors.woodDark, width: 2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$emoji  $title',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: 0.65))),
            const SizedBox(height: 14),
            child,
          ],
        ),
      );
}
