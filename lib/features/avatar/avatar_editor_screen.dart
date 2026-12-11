import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../theme.dart';
import '../../ui/components.dart';
import '../library/library_scene.dart';
import '../progress/progress.dart';
import 'avatar_editor.dart';
import 'avatar_model.dart';

/// أول مرة: ٣ خطوات (ترحيب ← الاسم ← الشخصية).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _page = PageController();
  final _name = TextEditingController();
  Avatar _avatar = AvatarEditor.random();
  int _step = 0;
  bool _saving = false;

  @override
  void dispose() {
    _page.dispose();
    _name.dispose();
    super.dispose();
  }

  void _go(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
    _page.animateToPage(step, duration: const Duration(milliseconds: 480), curve: Curves.easeInOutCubic);
  }

  Future<void> _finish() async {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(authServiceProvider).saveProfile(uid, name: _name.text, avatar: _avatar);
      if (mounted) context.go('/');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(children: [
            SizedBox(
              height: 52,
              child: Row(children: [
                const SizedBox(width: 8),
                AnimatedOpacity(
                  opacity: _step > 0 ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: IconButton(
                    onPressed: _step > 0 ? () => _go(_step - 1) : null,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    tooltip: 'رجوع',
                  ),
                ),
                const Spacer(),
                _Dots(count: 3, index: _step),
                const Spacer(),
                const SizedBox(width: 56),
              ]),
            ),
            Expanded(
              child: PageView(
                controller: _page,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _Welcome(onNext: () => _go(1)),
                  _NameStep(controller: _name, avatar: _avatar, onNext: () => _go(2)),
                  _AvatarStep(
                    avatar: _avatar,
                    name: _name.text,
                    saving: _saving,
                    onChanged: (a) => setState(() => _avatar = a),
                    onDone: _finish,
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});
  final int count;
  final int index;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 26 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i <= index ? AppColors.amber : Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
      ]);
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onNext});
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: Stack(fit: StackFit.expand, children: [
              FittedBox(
                fit: BoxFit.cover,
                alignment: const Alignment(0, 0.35),
                child: LibraryScene(seats: demoSeats()),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.transparent, AppColors.bg],
                    stops: [0, 0.6, 1],
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 4, 28, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FadeSlideIn(
            child: Text('راوي',
                style: t.titleMedium?.copyWith(color: AppColors.amber, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
          ),
          const SizedBox(height: 6),
          FadeSlideIn(child: Text('ركّز مع ناس\nفي مكتبة وحدة', style: t.displaySmall)),
          const SizedBox(height: 12),
          FadeSlideIn(
            delay: const Duration(milliseconds: 120),
            child: Text(
              'شخصيتك تجلس على كرسي جنب الناس اللي يذاكرون الحين. '
              'إذا طلعت من التطبيق، تقوم من الكرسي قدام الكل 🔥',
              style: t.bodyMedium?.copyWith(fontSize: 15.5),
            ),
          ),
          const SizedBox(height: 26),
          FadeSlideIn(
            delay: const Duration(milliseconds: 220),
            child: PrimaryButton(label: 'يلا نبدأ', icon: Icons.arrow_back_rounded, onPressed: onNext),
          ),
        ]),
      ),
    ]);
  }
}

class _NameStep extends StatefulWidget {
  const _NameStep({required this.controller, required this.avatar, required this.onNext});
  final TextEditingController controller;
  final Avatar avatar;
  final VoidCallback onNext;

  @override
  State<_NameStep> createState() => _NameStepState();
}

class _NameStepState extends State<_NameStep> {
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ok = widget.controller.text.trim().isNotEmpty;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CharacterStage(avatar: widget.avatar, height: 250),
        const SizedBox(height: 8),
        Text('وش نناديك؟', style: t.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text('الاسم يطلع فوق راس شخصيتك بالمكتبة', style: t.bodyMedium, textAlign: TextAlign.center),
        const SizedBox(height: 22),
        TextField(
          controller: widget.controller,
          autofocus: false,
          maxLength: 14,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          decoration: const InputDecoration(hintText: 'اسمك', counterText: ''),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => ok ? widget.onNext() : null,
        ),
        const SizedBox(height: 22),
        PrimaryButton(label: 'التالي', onPressed: ok ? widget.onNext : null),
      ]),
    );
  }
}

class _AvatarStep extends StatelessWidget {
  const _AvatarStep({
    required this.avatar,
    required this.name,
    required this.saving,
    required this.onChanged,
    required this.onDone,
  });

  final Avatar avatar;
  final String name;
  final bool saving;
  final ValueChanged<Avatar> onChanged;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text('سوّ شخصيتك يا ${name.trim()}',
                style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
            CharacterStage(
              avatar: avatar,
              height: 250,
              onRandom: () => onChanged(AvatarEditor.random()),
            ),
            const SizedBox(height: 8),
            AvatarEditor(avatar: avatar, onChanged: onChanged),
          ],
        ),
      ),
      _BottomBar(child: PrimaryButton(label: 'ادخل المكتبة', loading: saving, onPressed: onDone)),
    ]);
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.bg.withValues(alpha: 0), AppColors.bg],
          ),
        ),
        child: child,
      );
}

/// تعديل الشخصية من الرئيسية.
class AvatarEditorScreen extends ConsumerStatefulWidget {
  const AvatarEditorScreen({super.key});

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
    if (uid == null || _name.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(authServiceProvider).saveProfile(uid, name: _name.text, avatar: _avatar);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('انحفظت شخصيتك ✨')));
        context.pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('شخصيتك')),
      extendBodyBehindAppBar: false,
      body: AppBackground(
        child: Column(children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                CharacterStage(
                  avatar: _avatar,
                  height: 250,
                  onRandom: () => setState(() => _avatar = AvatarEditor.random()),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: _name,
                  maxLength: 14,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  decoration: const InputDecoration(hintText: 'اسمك', counterText: ''),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 18),
                AvatarEditor(
                  avatar: _avatar,
                  level: Level.fromMinutes(ref.watch(profileProvider).value?.totalFocusMin ?? 0).number,
                  onChanged: (a) => setState(() => _avatar = a),
                ),
              ],
            ),
          ),
          _BottomBar(
            child: PrimaryButton(
              label: 'حفظ',
              loading: _saving,
              onPressed: _name.text.trim().isEmpty ? null : _save,
            ),
          ),
        ]),
      ),
    );
  }
}
