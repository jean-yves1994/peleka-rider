import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/splash_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/auth_view_model.dart';
import '../../features/dashboard/home_shell.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/jobs/presentation/offers_screen.dart';
import '../../features/jobs/presentation/active_job_screen.dart';
import '../../features/earnings/presentation/earnings_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../theme/app_theme.dart';

/// Built ONCE. Never `ref.watch` here — that rebuilds the whole GoRouter on
/// every auth change and snaps back to `initialLocation`. `redirect` is the
/// single source of truth and re-runs whenever `refreshListenable` fires.
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: _AuthListenable(ref),
    redirect: (context, state) {
      final auth = ref.read(authViewModelProvider);
      final loc = state.matchedLocation;
      const public = ['/splash', '/login'];
      final isPublic = public.contains(loc);
      final onSplash = loc == '/splash';

      // Root must resolve somewhere or GoRouter throws.
      if (loc == '/') {
        return switch (auth.status) {
          AuthStatus.authenticated => '/home',
          AuthStatus.unauthenticated => '/login',
          AuthStatus.unknown => '/splash',
        };
      }

      if (auth.status == AuthStatus.unknown) return onSplash ? null : '/splash';
      if (auth.status == AuthStatus.authenticated) return isPublic ? '/home' : null;
      // Signed out — anything not public goes to login.
      return isPublic && !onSplash ? null : '/login';
    },
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: AppColors.snow,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.explore_off_outlined, size: 44, color: AppColors.silver),
            const SizedBox(height: 14),
            const Text('Page not found', style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
            const SizedBox(height: 18),
            ElevatedButton(
                onPressed: () => context.go('/home'),
                child: const Text('Go to dashboard')),
          ]))),
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      ShellRoute(
        builder: (_, __, child) => HomeShell(child: child),
        routes: [
          GoRoute(path: '/home', builder: (_, __) => const DashboardScreen()),
          GoRoute(path: '/offers', builder: (_, __) => const OffersScreen()),
          GoRoute(path: '/earnings', builder: (_, __) => const EarningsScreen()),
          GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
        ]),
      GoRoute(path: '/job/:id',
          builder: (_, s) => ActiveJobScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
    ],
  );
});

/// Bridges Riverpod auth state into GoRouter's Listenable.
class _AuthListenable extends ChangeNotifier {
  _AuthListenable(this._ref) {
    _ref.listen(authViewModelProvider, (prev, next) {
      if (prev?.status != next.status) notifyListeners();
    });
  }
  final Ref _ref;
}
