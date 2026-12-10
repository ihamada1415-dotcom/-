import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'features/avatar/avatar_editor_screen.dart';
import 'features/home/home_screen.dart';
import 'features/library/library_screen.dart';
import 'features/stats/stats_screen.dart';
import 'providers.dart';
import 'theme.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(profileProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    refreshListenable: refresh,
    redirect: (context, state) {
      final profile = ref.read(profileProvider);
      if (profile.isLoading && !profile.hasValue) return '/loading';
      final onboarding = state.matchedLocation == '/welcome';
      if (profile.value == null) return onboarding ? null : '/welcome';
      if (onboarding || state.matchedLocation == '/loading') return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/loading',
        builder: (_, _) => const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/welcome', builder: (_, _) => const AvatarEditorScreen(firstTime: true)),
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(path: '/avatar', builder: (_, _) => const AvatarEditorScreen()),
      GoRoute(path: '/stats', builder: (_, _) => const StatsScreen()),
      GoRoute(
        path: '/library/:roomId',
        builder: (_, state) {
          final id = state.pathParameters['roomId']!;
          return LibraryScreen(roomId: id == 'public' ? null : id);
        },
      ),
    ],
  );
});

class LibraryFocusApp extends ConsumerWidget {
  const LibraryFocusApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'المكتبة',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
    );
  }
}
