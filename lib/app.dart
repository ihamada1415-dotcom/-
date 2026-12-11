import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'features/avatar/avatar_editor_screen.dart';
import 'features/home/home_screen.dart';
import 'features/library/library_screen.dart';
import 'features/social/friends_screen.dart';
import 'features/stats/stats_screen.dart';
import 'providers.dart';
import 'theme.dart';
import 'ui/splash.dart';

/// انتقال ناعم: يظهر ويكبر شوي.
CustomTransitionPage<void> _page(GoRouterState state, Widget child) => CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      transitionsBuilder: (_, anim, _, child) {
        final c = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(scale: Tween(begin: 0.965, end: 1.0).animate(c), child: child),
        );
      },
    );

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(profileProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    refreshListenable: refresh,
    redirect: (context, state) {
      final profile = ref.read(profileProvider);
      final loc = state.matchedLocation;
      if (!profile.hasValue) return loc == '/loading' ? null : '/loading';
      final onboarding = loc == '/welcome';
      if (profile.value == null) return onboarding ? null : '/welcome';
      if (onboarding || loc == '/loading') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/loading', pageBuilder: (_, s) => _page(s, const SplashScreen())),
      GoRoute(path: '/welcome', pageBuilder: (_, s) => _page(s, const OnboardingScreen())),
      GoRoute(path: '/', pageBuilder: (_, s) => _page(s, const HomeScreen())),
      GoRoute(path: '/avatar', pageBuilder: (_, s) => _page(s, const AvatarEditorScreen())),
      GoRoute(path: '/stats', pageBuilder: (_, s) => _page(s, const StatsScreen())),
      GoRoute(path: '/friends', pageBuilder: (_, s) => _page(s, const FriendsScreen())),
      GoRoute(
        path: '/library/:roomId',
        pageBuilder: (_, s) {
          final id = s.pathParameters['roomId']!;
          return _page(s, LibraryScreen(roomId: id == 'public' ? null : id));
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
      title: 'راوي',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: ref.watch(routerProvider),
      scrollBehavior: const _SmoothScroll(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
    );
  }
}

/// Bouncing scroll everywhere; avoids the shader-based stretch overscroll.
class _SmoothScroll extends MaterialScrollBehavior {
  const _SmoothScroll();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}
