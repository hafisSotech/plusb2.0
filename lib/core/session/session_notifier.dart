import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/home/data/profile_repository.dart';
import '../config/app_config.dart';
import '../network/api_client.dart';
import '../network/api_error.dart';
import '../storage/profile_cache.dart';
import '../storage/secure_token_store.dart';
import 'session_state.dart';

class SessionNotifier extends Notifier<SessionState> {
  /// Kept strictly in RAM while on the waiting screen; NEVER persisted.
  String? _inMemoryWaitingPassword;
  Timer? _profileTimer;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  Timer? _reconnectTimer;

  @override
  SessionState build() {
    final apiClient = ref.read(apiClientProvider);
    apiClient.onSessionExpired = _handleForcedSignOut;

    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
        final hasNetwork = results.any((r) => r != ConnectivityResult.none);
        if (hasNetwork &&
            state.status == SessionStatus.signedIn &&
            state.isOffline) {
          // Short delay so DHCP / local route is ready before calling the API
          _reconnectTimer?.cancel();
          _reconnectTimer = Timer(const Duration(seconds: 2), () {
            if (state.status == SessionStatus.signedIn && state.isOffline) {
              refreshProfile();
            }
          });
        }
      }, onError: (_) {});
    } catch (_) {
      // Ignore in headless unit tests where platform channels are unavailable
    }

    ref.onDispose(() {
      _profileTimer?.cancel();
      _reconnectTimer?.cancel();
      _connectivitySub?.cancel();
      _inMemoryWaitingPassword = null;
    });

    Future.microtask(_bootstrap);
    return const SessionState.initializing();
  }

  Future<void> _bootstrap() async {
    final tokenStore = ref.read(secureTokenStoreProvider);
    final profileRepo = ref.read(profileRepositoryProvider);

    final refreshToken = await tokenStore.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      state = const SessionState.signedOut();
      return;
    }

    final cached = await profileRepo.loadCached();
    if (cached != null) {
      // Show cached profile immediately, then quietly verify with ?v=N
      state = SessionState(
        status: SessionStatus.signedIn,
        profile: cached.profile,
        lastUpdated: cached.updatedAt,
      );
      _startProfileTimer();
      unawaited(refreshProfile());
      return;
    }

    // Tokens exist but no cache yet: fetch profile before entering Home
    try {
      final result = await profileRepo.fetchProfile();
      if (result is ProfileUpdated) {
        state = SessionState(
          status: SessionStatus.signedIn,
          profile: result.profile,
          lastUpdated: result.checkedAt,
        );
        _startProfileTimer();
      } else {
        state = const SessionState.signedOut();
      }
    } on ApiException catch (e) {
      state = SessionState.signedOut(message: e.userMessage);
    }
  }

  /// Signs in from the Sign-In screen. Throws ApiException for inline errors.
  Future<void> signIn({
    required String userId,
    required String password,
  }) async {
    final authRepo = ref.read(authRepositoryProvider);
    final outcome = await authRepo.signIn(userId: userId, password: password);

    switch (outcome) {
      case SignInSuccess(:final data):
        _inMemoryWaitingPassword = null;
        state = SessionState(
          status: SessionStatus.signedIn,
          profile: data.profile,
          lastUpdated: DateTime.now().toUtc(),
          isOffline: false,
        );
        _startProfileTimer();

      case SignInPersonWaiting(:final message):
        _inMemoryWaitingPassword = password;
        state = SessionState(
          status: SessionStatus.personWaiting,
          message: message,
          pendingUserId: userId.trim(),
          lastWaitingCheckAt: DateTime.now().toUtc(),
        );

      case SignInPhoneWaiting(:final message):
        _inMemoryWaitingPassword = password;
        state = SessionState(
          status: SessionStatus.phoneWaiting,
          message: message,
          pendingUserId: userId.trim(),
          lastWaitingCheckAt: DateTime.now().toUtc(),
        );

      case SignInBlocked(:final message):
        _inMemoryWaitingPassword = null;
        state = SessionState(status: SessionStatus.blocked, message: message);
    }
  }

  /// Seconds remaining before "Check again" is allowed (0 = ready).
  int waitingCooldownRemainingSeconds() {
    final last = state.lastWaitingCheckAt;
    if (last == null) return 0;
    final elapsed = DateTime.now().toUtc().difference(last);
    final remaining = AppConfig.waitingCooldown - elapsed;
    return remaining.isNegative ? 0 : remaining.inSeconds;
  }

  /// Re-checks approval from the Waiting screen using in-memory credentials.
  Future<String?> checkApprovalAgain() async {
    if (waitingCooldownRemainingSeconds() > 0) {
      return null;
    }

    final userId = state.pendingUserId;
    final password = _inMemoryWaitingPassword;
    if (userId == null || password == null) {
      backToSignIn();
      return null;
    }

    state = state.copyWith(lastWaitingCheckAt: DateTime.now().toUtc());
    try {
      await signIn(userId: userId, password: password);
      return null;
    } on ApiException catch (e) {
      return e.userMessage;
    }
  }

  /// Leaves Waiting or Blocked screen and clears the in-memory password.
  void backToSignIn() {
    _inMemoryWaitingPassword = null;
    _profileTimer?.cancel();
    state = const SessionState.signedOut();
  }

  /// Quietly checks GET /profile?v=N (or full GET /profile when forceFullFetch is true).
  Future<void> refreshProfile({bool forceFullFetch = false}) async {
    if (state.status != SessionStatus.signedIn || state.isRefreshingProfile) {
      return;
    }

    final versionToSend = forceFullFetch ? null : state.profile?.version;
    state = state.copyWith(isRefreshingProfile: true);
    final profileRepo = ref.read(profileRepositoryProvider);

    if (kDebugMode) {
      debugPrint(
        '[PROFILE] checking (mode=${forceFullFetch ? 'full' : 'v=$versionToSend'})',
      );
    }

    try {
      final result = await profileRepo
          .fetchProfile(currentVersion: versionToSend)
          .timeout(const Duration(seconds: 25));

      if (state.status != SessionStatus.signedIn) return;

      switch (result) {
        case ProfileUpdated(:final profile, :final checkedAt):
          if (kDebugMode) {
            debugPrint(
              '[PROFILE] 200 updated -> v=${profile.version} '
              '(features=${profile.features.length}, '
              'menu=${profile.menu.length}, tiles=${profile.tiles.length})',
            );
          }
          state = state.copyWith(
            profile: profile,
            lastUpdated: checkedAt,
            isOffline: false,
            isRefreshingProfile: false,
          );
        case ProfileNotModified(:final checkedAt):
          if (kDebugMode) {
            debugPrint(
              '[PROFILE] 304 not modified (v=${state.profile?.version})',
            );
          }
          state = state.copyWith(
            lastUpdated: checkedAt,
            isOffline: false,
            isRefreshingProfile: false,
          );
      }
    } on TimeoutException {
      if (kDebugMode) {
        debugPrint('[PROFILE] request timed out after 25s');
      }
      if (state.status != SessionStatus.signedIn) return;
      state = state.copyWith(isOffline: true, isRefreshingProfile: false);
    } on ApiException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[PROFILE] ApiException: ${e.code.name} (status=${e.statusCode})',
        );
      }
      if (state.status != SessionStatus.signedIn) return;
      state = state.copyWith(
        isOffline: e.code == ApiErrorCode.noConnection ? true : state.isOffline,
        isRefreshingProfile: false,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PROFILE] unexpected error: ${e.runtimeType}');
      }
      if (state.status != SessionStatus.signedIn) return;
      state = state.copyWith(isRefreshingProfile: false);
    } finally {
      if (state.status == SessionStatus.signedIn && state.isRefreshingProfile) {
        state = state.copyWith(isRefreshingProfile: false);
      }
    }
  }

  void onAppResumed() {
    if (state.status == SessionStatus.signedIn) {
      unawaited(refreshProfile());
    }
  }

  Future<void> signOut() async {
    _profileTimer?.cancel();
    _inMemoryWaitingPassword = null;
    await ref.read(authRepositoryProvider).signOut();
    state = const SessionState.signedOut();
  }

  void _handleForcedSignOut(ApiErrorCode reason) {
    _profileTimer?.cancel();
    _inMemoryWaitingPassword = null;
    ref.read(profileCacheProvider).clearProfile();

    final msg = ApiException(code: reason).userMessage;
    if (reason == ApiErrorCode.deviceRevoked) {
      state = SessionState(status: SessionStatus.blocked, message: msg);
      return;
    }

    state = SessionState.signedOut(message: msg);
  }

  void _startProfileTimer() {
    _profileTimer?.cancel();
    _profileTimer = Timer.periodic(
      AppConfig.profileRefreshInterval,
      (_) => refreshProfile(),
    );
  }
}

final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(
  SessionNotifier.new,
);
