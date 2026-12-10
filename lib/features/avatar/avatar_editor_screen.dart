import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../theme.dart';
import 'avatar_model.dart';
import 'pixel_avatar_painter.dart';

/// محرر الشخصية. يستخدم أول مرة (onboarding) ومن الرئيسية للتعديل.
class AvatarEditorScreen extends ConsumerStatefulWidget {
  const AvatarEditorScreen({super.key, this.firstTime = false});

  final bool firstTime;

  @override
  ConsumerState<AvatarEditorScreen> createState() => _AvatarEditorScreenState();
}

class _AvatarEditorScreenState extends ConsumerState<AvatarEditorScreen> {
  final _name = TextEditingController();
  Avatar _avatar = const Avatar();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider).value;
    if (p != null) {
      _name.text = p.name;
      _avatar = p.avatar;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final uid = ref.read(uidProvider);
    final name = _name.text.trim();
    if (uid == null || name.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اكتب اسمك أول')));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(authRepositoryProvider).saveProfile(uid, name: name, avatar: _avatar);
      if (mounted) widget.firstTime ? context.go('/') : context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.firstTime ? 'سوّ شخصيتك' : 'تعديل الشخصية'),
        automaticallyImplyLeading: !widget.firstTime,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.wall,
                border: Border.all(color: AppColors.woodDark, width: 4),
                borderRadius: BorderRadius.circular(6),
              ),
              child: PixelAvatar(avatar: _avatar, pixelSize: 10),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            maxLength: 14,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              labelText: 'اسمك اللي يطلع فوق شخصيتك',
              border: OutlineInputBorder(),
            ),
          ),
          _Section(
            title: 'لون البشرة',
            child: _ColorRow(
              colors: Avatar.skinTones,
              selected: _avatar.skin,
              onTap: (i) => setState(() => _avatar = _avatar.copyWith(skin: i)),
            ),
          ),
          _Section(
            title: 'الشعر / غطاء الرأس',
            child: _OptionRow(
              count: Avatar.hairStyles.length,
              selected: _avatar.hair,
              label: (i) => Avatar.hairStyles[i].label,
              preview: (i) => _avatar.copyWith(hair: i),
              onTap: (i) => setState(() => _avatar = _avatar.copyWith(hair: i)),
            ),
          ),
          _Section(
            title: 'اللون',
            child: _ColorRow(
              colors: Avatar.hairColors,
              selected: _avatar.hairColor,
              onTap: (i) => setState(() => _avatar = _avatar.copyWith(hairColor: i)),
            ),
          ),
          _Section(
            title: 'اللبس',
            child: _OptionRow(
              count: Avatar.outfits.length,
              selected: _avatar.outfit,
              label: (i) => Avatar.outfits[i].label,
              preview: (i) => _avatar.copyWith(outfit: i),
              onTap: (i) => setState(() => _avatar = _avatar.copyWith(outfit: i)),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(widget.firstTime ? 'يلا للمكتبة' : 'حفظ'),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            child,
          ],
        ),
      );
}

class _ColorRow extends StatelessWidget {
  const _ColorRow({required this.colors, required this.selected, required this.onTap});
  final List<Color> colors;
  final int selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < colors.length; i++)
            GestureDetector(
              onTap: () => onTap(i),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors[i],
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: i == selected ? AppColors.lamp : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
            ),
        ],
      );
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.count,
    required this.selected,
    required this.label,
    required this.preview,
    required this.onTap,
  });

  final int count;
  final int selected;
  final String Function(int) label;
  final Avatar Function(int) preview;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 104,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: count,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => onTap(i),
            child: Container(
              width: 70,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.wall,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: i == selected ? AppColors.lamp : AppColors.woodDark,
                  width: i == selected ? 3 : 2,
                ),
              ),
              child: Column(
                children: [
                  PixelAvatar(avatar: preview(i), pixelSize: 3.6),
                  const Spacer(),
                  Text(label(i), style: const TextStyle(fontSize: 11), maxLines: 1),
                ],
              ),
            ),
          ),
        ),
      );
}
