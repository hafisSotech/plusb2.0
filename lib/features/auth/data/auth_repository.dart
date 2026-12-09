import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/device_model.dart';
import '../../../core/models/profile_models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../../core/network/device_info_helper.dart';
import '../../../core/storage/profile_cache.dart';
import '../../../core/storage/secure_token_store.dart';

sealed class SignInOutcome {
  const SignInOutcome();
}

class SignInSuccess extends SignInOutcome {
  final SignInResponse data;
  const SignInSuccess(this.data);
}

class SignInPersonWaiting extends SignInOutcome {
  final String message;
  const SignInPersonWaiting(this.message);
}

class SignInPhoneWaiting extends SignInOutcome {
  final String message;
  final String? deviceId;
  const SignInPhoneWaiting({required this.message, this.deviceId});
}

class SignInBlocked extends SignInOutcome {
  final String message;
  const SignInBlocked(this.message);
}

class AuthRepository {
  final ApiClient _apiClient;
  final SecureTokenStore _tokenStore;
  final ProfileCache _profileCache;
  final DeviceInfoHelper _deviceInfo;

  AuthRepository({
    required ApiClient apiClient,
    required SecureTokenStore tokenStore,
    required ProfileCache profileCache,
    required DeviceInfoHelper deviceInfo,
  }) : _apiClient = apiClient,
       _tokenStore = tokenStore,
       _profileCache = profileCache,
       _deviceInfo = deviceInfo;

  Future<SignInOutcome> signIn({
    required String userId,
    required String password,
  }) async {
    final trimmedId = userId.trim();
    await _profileCache.saveRememberedUserId(trimmedId);

    final installId = await _tokenStore.getOrCreateInstallId();
    final meta = await _deviceInfo.getMetadata();

    try {
      final response = await _apiClient.dio.post(
        '/auth/signin',
        data: {
          'userId': trimmedId,
          'password': password,
          'installId': installId,
          'deviceName': meta.deviceName,
          'platform': meta.platform,
        },
        options: Options(extra: const {'requiresAuth': false}),
      );

      // 202 DEVICE_PENDING is treated as a valid response by validateStatus
      if (response.statusCode == 202) {
        final err = ApiException.fromResponse(202, response.data);
        return SignInPhoneWaiting(
          message: err.userMessage,
          deviceId: err.deviceId,
        );
      }

      if (response.statusCode == 200 && response.data != null) {
        final parsed = SignInResponse.fromJson(response.data!);

        await _tokenStore.saveTokens(
          accessToken: parsed.accessToken,
          refreshToken: parsed.refreshToken,
          expiresInSeconds: parsed.expiresIn,
        );
        await _profileCache.saveProfileJson(parsed.rawProfileJson);

        return SignInSuccess(parsed);
      }

      throw ApiException.fromResponse(response.statusCode, response.data);
    } on DioException catch (e) {
      final apiErr = _apiClient.mapDioException(e);

      if (apiErr.code == ApiErrorCode.userNotApproved) {
        return SignInPersonWaiting(apiErr.userMessage);
      }
      if (apiErr.code == ApiErrorCode.devicePending) {
        return SignInPhoneWaiting(
          message: apiErr.userMessage,
          deviceId: apiErr.deviceId,
        );
      }
      if (apiErr.code == ApiErrorCode.deviceRevoked) {
        return SignInBlocked(apiErr.userMessage);
      }

      throw apiErr;
    }
  }

  /// Calls POST /auth/signout and ALWAYS clears local tokens & cached profile.
  Future<void> signOut() async {
    try {
      await _apiClient.dio.post<void>('/auth/signout');
    } catch (_) {
      // Ignore network errors on sign-out; local cleanup still runs.
    } finally {
      await _tokenStore.clearTokens();
      await _profileCache.clearProfile();
    }
  }

  Future<List<UserDevice>> fetchDevices() async {
    try {
      final response = await _apiClient.dio.get<dynamic>('/devices');
      final raw = response.data;

      List<dynamic> list = const [];
      if (raw is List) {
        list = raw;
      } else if (raw is Map && raw['devices'] is List) {
        list = raw['devices'] as List;
      }

      final devices = <UserDevice>[];
      for (final item in list) {
        if (item is Map) {
          devices.add(UserDevice.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      return devices;
    } on DioException catch (e) {
      throw _apiClient.mapDioException(e);
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    apiClient: ref.watch(apiClientProvider),
    tokenStore: ref.watch(secureTokenStoreProvider),
    profileCache: ref.watch(profileCacheProvider),
    deviceInfo: ref.watch(deviceInfoHelperProvider),
  );
});
