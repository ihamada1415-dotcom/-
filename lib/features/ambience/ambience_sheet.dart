import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../ui/components.dart';
import 'ambience.dart';

/// لوحة "الجو": تختار وقت المكتبة، صوت الخلفية، والمؤثرات.
Future<void> showAmbienceSheet(BuildContext context) => showGlassSheet(context, const AmbienceSheet());

class AmbienceSheet extends ConsumerWidget {
  const AmbienceSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(ambienceProvider);
    final ctrl = ref.read(ambienceProvider.notifier);
    final sound = ref.read(soundServiceProvider);
    const h = TextStyle(fontFamily: appFont, fontWeight: FontWeight.w700, fontSize: 14);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      const Text('الجو', style: TextStyle(fontFamily: appFont, fontWeight: FontWeight.w800, fontSize: 19)),
      const SizedBox(height: 4),
      const Text('اختار وقت المكتبة والصوت اللي يساعدك تركّز',
          style: TextStyle(fontFamily: appFont, fontSize: 13, color: AppColors.textSecondary)),
      const SizedBox(height: 16),
      const Text('المكان', style: h),
      const SizedBox(height: 8),
      Row(children: [
        for (final p in Place.values) ...[
          if (p != Place.values.first) const SizedBox(width: 8),
          Expanded(child: _PlaceCard(place: p, selected: a.place == p, onTap: () => ctrl.setPlace(p))),
        ],
      ]),
      const SizedBox(height: 18),
      const Text('صوت الخلفية', style: h),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final s in Ambient.values)
          ChoiceChip(
            label: Text('${s.emoji} ${s.label}', style: const TextStyle(fontFamily: appFont)),
            selected: a.ambient == s,
            onSelected: (_) {
              ctrl.setAmbient(s);
              sound.setAmbient(s, a.volume);
            },
          ),
      ]),
      if (a.ambient != Ambient.off)
        Row(children: [
          const Icon(Icons.volume_down_rounded, size: 20, color: AppColors.textSecondary),
          Expanded(
            child: Slider(
              value: a.volume,
              onChanged: (v) {
                ctrl.setVolume(v);
                sound.setVolume(v);
              },
            ),
          ),
          const Icon(Icons.volume_up_rounded, size: 20, color: AppColors.textSecondary),
        ]),
      const SizedBox(height: 6),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: a.effects,
        onChanged: ctrl.setEffects,
        title: const Text('مؤثرات الجلوس والإنجاز', style: h),
        subtitle: const Text('صوت كرسي لما تجلس، وجرس لما تخلّص',
            style: TextStyle(fontFamily: appFont, fontSize: 12, color: AppColors.textSecondary)),
      ),
    ]);
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place, required this.selected, required this.onTap});

  final Place place;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: place.label,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? AppColors.amber : Colors.white12, width: selected ? 2 : 1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 0.8,
              child: Stack(fit: StackFit.expand, children: [
                Image.asset(place.background, fit: BoxFit.cover, alignment: const Alignment(-0.3, -0.4), cacheWidth: 260),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xCC000000)],
                      stops: [0.45, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 8,
                  child: Text('${place.emoji} ${place.label}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
