import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plusb2/core/models/device_model.dart';
import 'package:plusb2/core/models/profile_models.dart';
import 'package:plusb2/core/network/api_client.dart';
import 'package:plusb2/core/network/api_error.dart';
import 'package:plusb2/core/session/session_notifier.dart';
import 'package:plusb2/core/session/session_state.dart';
import 'package:plusb2/core/storage/profile_cache.dart';
import 'package:plusb2/core/storage/secure_token_store.dart';
import 'package:plusb2/features/auth/data/auth_repository.dart';
import 'package:plusb2/features/home/data/profile_repository.dart';

class _FakeTokenStore implements SecureTokenStore {
  String? refresh;
  bool cleared = false;

  @override
  Future<void> clearTokens() async {
    refresh = null;
    cleared = true;
  }

  @override
  Future<String?> getAccessToken() async => null;
  @override
  Future<String> getOrCreateInstallId() async => 'install-12345678';
  @override
  Future<String?> getRefreshToken() async => refresh;
  @override
  Future<bool> isAccessTokenExpiringSoon({
    Duration buffer = const Duration(seconds: 60),
  }) async => false;
  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresInSeconds,
  }) async {
    refresh = refreshToken;
  }
}

class _FakeProfileCache implements ProfileCache {
  bool cleared = false;
  @override
  Future<void> clearProfile() async => cleared = true;
  @override
  Future<String?> getRememberedUserId() async => null;
  @override
  Future<CachedProfileRecord?> readProfile() async => null;
  @override
  Future<void> saveProfileJson(Map<String, dynamic> jsonMap) async {}
  @override
  Future<void> saveRememberedUserId(String userId) async {}
  @override
  Future<void> touchUpdatedAt() async {}
}

class _FakeAuthRepo implements AuthRepository {
  SignInOutcome? nextOutcome;
  bool signOutCalled = false;

  @override
  Future<List<UserDevice>> fetchDevices() async => const [];

  @override
  Future<SignInOutcome> signIn({
    required String userId,
    required String password,
  }) async => nextOutcome!;

  @override
  Future<void> signOut() async {
    signOutCalled = true;
  }
}

class _FakeProfileRepo implements ProfileRepository {
  final List<int?> requestedVersions = [];
  bool hangNextFetch = false;

  @override
  Future<ProfileFetchResult> fetchProfile({int? currentVersion}) async {
    requestedVersions.add(currentVersion);
    if (hangNextFetch) {
      return Completer<ProfileFetchResult>().future;
    }
    return ProfileNotModified(checkedAt: DateTime.now().toUtc());
  }

  @override
  Future<CachedProfile?> loadCached() async => null;
}

UserProfile _sampleProfile() => UserProfile.fromJson({
  'version': 1,
  'firm': {'code': 'SOTD', 'name': 'SOTD Demo'},
  'user': {'id': '225544', 'name': 'Anil'},
  'role': {'id': 1, 'name': 'Owner'},
  'features': ['dashboard'],
  'menu': ['dashboard'],
  'tiles': [],
  'defaults': {},
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer createContainer({
    required _FakeAuthRepo authRepo,
    required _FakeTokenStore tokenStore,
    required _FakeProfileCache profileCache,
    required ApiClient apiClient,
    _FakeProfileRepo? profileRepo,
  }) {
    return ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(authRepo),
        profileRepositoryProvider.overrideWithValue(
          profileRepo ?? _FakeProfileRepo(),
        ),
        secureTokenStoreProvider.overrideWithValue(tokenStore),
        profileCacheProvider.overrideWithValue(profileCache),
        apiClientProvider.overrideWithValue(apiClient),
      ],
    );
  }

  test(
    'transitions through signedOut -> personWaiting -> signedIn -> signOut',
    () async {
      final tokenStore = _FakeTokenStore();
      final cache = _FakeProfileCache();
      final authRepo = _FakeAuthRepo();
      final apiClient = ApiClient(tokenStore: tokenStore);

      final container = createContainer(
        authRepo: authRepo,
        tokenStore: tokenStore,
        profileCache: cache,
        apiClient: apiClient,
      );
      addTearDown(container.dispose);

      // Bootstrap completes to signedOut when no refresh token exists
      container.read(sessionProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(sessionProvider).status, SessionStatus.signedOut);

      // 1. Person waiting
      authRepo.nextOutcome = const SignInPersonWaiting(
        'Waiting for approval. Your administrator must approve you first.',
      );
      await container
          .read(sessionProvider.notifier)
          .signIn(userId: '225544', password: 'secret');
      expect(
        container.read(sessionProvider).status,
        SessionStatus.personWaiting,
      );
      // 30-second cooldown must be active immediately after entering waiting state
      expect(
        container
            .read(sessionProvider.notifier)
            .waitingCooldownRemainingSeconds(),
        greaterThan(0),
      );

      // 2. Signed in
      final profile = _sampleProfile();
      authRepo.nextOutcome = SignInSuccess(
        SignInResponse(
          accessToken: 'acc',
          refreshToken: 'ref',
          expiresIn: 900,
          profile: profile,
          rawProfileJson: profile.toJson(),
        ),
      );
      await container
          .read(sessionProvider.notifier)
          .signIn(userId: '225544', password: 'secret');
      expect(container.read(sessionProvider).status, SessionStatus.signedIn);
      expect(container.read(sessionProvider).profile?.firm.code, 'SOTD');

      // 3. Sign out
      await container.read(sessionProvider.notifier).signOut();
      expect(authRepo.signOutCalled, isTrue);
      expect(container.read(sessionProvider).status, SessionStatus.signedOut);
    },
  );

  test(
    'live DEVICE_REVOKED transitions directly to blocked and clears cache',
    () async {
      final tokenStore = _FakeTokenStore();
      final cache = _FakeProfileCache();
      final authRepo = _FakeAuthRepo();
      final apiClient = ApiClient(tokenStore: tokenStore);

      final container = createContainer(
        authRepo: authRepo,
        tokenStore: tokenStore,
        profileCache: cache,
        apiClient: apiClient,
      );
      addTearDown(container.dispose);

      container.read(sessionProvider);
      await Future<void>.delayed(Duration.zero);

      apiClient.onSessionExpired?.call(ApiErrorCode.deviceRevoked);

      expect(container.read(sessionProvider).status, SessionStatus.blocked);
      expect(cache.cleared, isTrue);
    },
  );

  test(
    'live ACCESS_REVOKED transitions to signedOut with plain message',
    () async {
      final tokenStore = _FakeTokenStore();
      final cache = _FakeProfileCache();
      final authRepo = _FakeAuthRepo();
      final apiClient = ApiClient(tokenStore: tokenStore);

      final container = createContainer(
        authRepo: authRepo,
        tokenStore: tokenStore,
        profileCache: cache,
        apiClient: apiClient,
      );
      addTearDown(container.dispose);

      container.read(sessionProvider);
      await Future<void>.delayed(Duration.zero);

      apiClient.onSessionExpired?.call(ApiErrorCode.accessRevoked);

      final state = container.read(sessionProvider);
      expect(state.status, SessionStatus.signedOut);
      expect(
        state.message,
        'Your access has been removed. Please contact your administrator.',
      );
      expect(cache.cleared, isTrue);
    },
  );

  testWidgets('25s profile timeout puts signed-in session offline', (
    tester,
  ) async {
    final tokenStore = _FakeTokenStore();
    final cache = _FakeProfileCache();
    final authRepo = _FakeAuthRepo();
    final profileRepo = _FakeProfileRepo();
    final apiClient = ApiClient(tokenStore: tokenStore);

    final container = createContainer(
      authRepo: authRepo,
      tokenStore: tokenStore,
      profileCache: cache,
      apiClient: apiClient,
      profileRepo: profileRepo,
    );

    container.read(sessionProvider);
    await tester.pump();

    final profile = _sampleProfile();
    authRepo.nextOutcome = SignInSuccess(
      SignInResponse(
        accessToken: 'acc',
        refreshToken: 'ref',
        expiresIn: 900,
        profile: profile,
        rawProfileJson: profile.toJson(),
      ),
    );
    await container
        .read(sessionProvider.notifier)
        .signIn(userId: '225544', password: 'secret');
    expect(container.read(sessionProvider).status, SessionStatus.signedIn);
    expect(container.read(sessionProvider).isOffline, isFalse);

    profileRepo.hangNextFetch = true;
    unawaited(container.read(sessionProvider.notifier).refreshProfile());
    await tester.pump();
    expect(container.read(sessionProvider).isRefreshingProfile, isTrue);

    // At 24s, still waiting and not offline yet
    await tester.pump(const Duration(seconds: 24));
    expect(container.read(sessionProvider).isOffline, isFalse);

    // At 25s, TimeoutException fires -> app goes offline
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    final state = container.read(sessionProvider);
    expect(state.status, SessionStatus.signedIn);
    expect(state.isOffline, isTrue);
    expect(state.isRefreshingProfile, isFalse);

    // Dispose before testWidgets checks for pending timers
    container.dispose();
  });

  test(
    'forceFullFetch sends no version while normal refresh sends ?v=N',
    () async {
      final tokenStore = _FakeTokenStore();
      final cache = _FakeProfileCache();
      final authRepo = _FakeAuthRepo();
      final profileRepo = _FakeProfileRepo();
      final apiClient = ApiClient(tokenStore: tokenStore);

      final container = createContainer(
        authRepo: authRepo,
        tokenStore: tokenStore,
        profileCache: cache,
        apiClient: apiClient,
        profileRepo: profileRepo,
      );
      addTearDown(container.dispose);

      container.read(sessionProvider);
      await Future<void>.delayed(Duration.zero);

      final profile = _sampleProfile();
      authRepo.nextOutcome = SignInSuccess(
        SignInResponse(
          accessToken: 'acc',
          refreshToken: 'ref',
          expiresIn: 900,
          profile: profile,
          rawProfileJson: profile.toJson(),
        ),
      );
      await container
          .read(sessionProvider.notifier)
          .signIn(userId: '225544', password: 'secret');

      // Normal refresh sends cached version (1)
      await container.read(sessionProvider.notifier).refreshProfile();
      expect(profileRepo.requestedVersions.last, 1);

      // forceFullFetch sends null (no version)
      await container
          .read(sessionProvider.notifier)
          .refreshProfile(forceFullFetch: true);
      expect(profileRepo.requestedVersions.last, isNull);
    },
  );
}
