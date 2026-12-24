import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/items/presentation/item_lookup_screen.dart';
import '../../features/placeholders/domain/feature_registry.dart';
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
    ref.listen<SessionState>(sessionProvider, (_, _) => notifyListeners());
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
        SessionStatus.personWaiting => loc == '/waiting' ? null : '/waiting',
        SessionStatus.blocked => loc == '/blocked' ? null : '/blocked',
        SessionStatus.signedIn => () {
          if (loc == '/splash' ||
              loc == '/signin' ||
              loc == '/waiting' ||
              loc == '/blocked') {
            return '/home';
          }
          if (loc.startsWith('/feature/')) {
            final key = loc.substring('/feature/'.length);
            final profile = session.profile;
            final isAllowed =
                profile != null &&
                profile.allowsFeature(key) &&
                FeatureRegistry.lookup(key) != null;
            if (!isAllowed) {
              return '/home';
            }
          }
          return null;
        }(),
      };
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/signin', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/waiting', builder: (_, _) => const WaitingScreen()),
      GoRoute(path: '/blocked', builder: (_, _) => const BlockedScreen()),
      GoRoute(path: '/home', builder: (_, _) => const HomeShellScreen()),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(
        path: '/feature/:key',
        builder: (_, state) {
          final key = state.pathParameters['key'] ?? '';
          // The redirect above already checks that the profile allows the key.
          return switch (key) {
            'stock_lookup' => const ItemLookupScreen(
              key: ValueKey('stock_lookup'),
              title: 'Stock lookup',
            ),
            'price_lookup' => const ItemLookupScreen(
              key: ValueKey('price_lookup'),
              title: 'Price lookup',
              priceFirst: true,
            ),
            _ => FeaturePlaceholderScreen(featureKey: key),
          };
        },
      ),
    ],
  );
});
