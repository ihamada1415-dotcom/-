import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../theme.dart';

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    final profile = ref.watch(profileProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('سجلّي')),
      body: history.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) {
          final done = list.where((s) => s.result == 'success').length;
          final burned = list.where((s) => s.result == 'burned').length;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  _Stat('⏱', '${profile?.totalFocusMin ?? 0}', 'دقيقة تركيز'),
                  _Stat('⭐', '$done', 'جلسة ناجحة'),
                  _Stat('🔥', '$burned', 'روم محروق'),
                ],
              ),
              const SizedBox(height: 20),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('ما فيه جلسات للحين. ادخل المكتبة وابدأ!', textAlign: TextAlign.center),
                ),
              for (final s in list)
                ListTile(
                  leading: Text(
                    switch (s.result) { 'success' => '⭐', 'burned' => '🔥', _ => '⏳' },
                    style: const TextStyle(fontSize: 22),
                  ),
                  title: Text('${s.durationMin} دقيقة'),
                  subtitle: Text(_fmt(s.startedAt)),
                  trailing: Text(
                    switch (s.result) { 'success' => 'نجحت', 'burned' => 'محروقة', _ => 'شغّالة' },
                    style: TextStyle(
                      color: s.result == 'success'
                          ? AppColors.success
                          : (s.result == 'burned' ? AppColors.fire : null),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  static String _fmt(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${two(d.month)}/${two(d.day)}  ${two(d.hour)}:${two(d.minute)}';
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.emoji, this.value, this.label);
  final String emoji;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFF232C38),
            border: Border.all(color: AppColors.woodDark, width: 2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 22)),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      );
}
