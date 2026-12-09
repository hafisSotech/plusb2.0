import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../session/session_notifier.dart';
import '../session/session_state.dart';

// We will create these screens in Step 6:
import '../../features/auth/presentation/sign_in_screen.dart';
import '../../features/waiting/presentation/waiting_screen.dart';
import '../../features/waiting/presentation/blocked_screen.dart';
import '../../features/home/presentation/home_shell_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/placeholders/presentation/feature_placeholder_screen.dart';

class _RouterRefreshListenable extends ChangeNotifier {
  _RouterRefreshListenable(Ref ref) {
    ref.listen<SessionState>(sessionProvider, (_, __) => notifyListeners());
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _RouterRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final loc = state.matchedLocation;

      return switch (session.status) {
        SessionStatus.initializing => loc == '/splash' ? null : '/splash',
        SessionStatus.signedOut => loc == '/signin' ? null : '/signin',
        SessionStatus.personWaiting ||
        SessionStatus.phoneWaiting => loc == '/waiting' ? null : '/waiting',
        SessionStatus.blocked => loc == '/blocked' ? null : '/blocked',
        SessionStatus.signedIn =>
          (loc == '/splash' ||
                  loc == '/signin' ||
                  loc == '/waiting' ||
                  loc == '/blocked')
              ? '/home'
              : null,
      };
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, __) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/signin', builder: (_, __) => const SignInScreen()),
      GoRoute(path: '/waiting', builder: (_, __) => const WaitingScreen()),
      GoRoute(path: '/blocked', builder: (_, __) => const BlockedScreen()),
      GoRoute(path: '/home', builder: (_, __) => const HomeShellScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      GoRoute(
        path: '/feature/:key',
        builder: (_, state) => FeaturePlaceholderScreen(
          featureKey: state.pathParameters['key'] ?? '',
        ),
      ),
    ],
  );
});
