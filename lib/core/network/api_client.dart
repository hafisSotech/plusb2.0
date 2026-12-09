import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_config.dart';
import '../storage/secure_token_store.dart';
import 'api_error.dart';

typedef SessionExpiredCallback = void Function(ApiErrorCode reason);

class ApiClient {
  final SecureTokenStore _tokenStore;
  final Dio _dio;
  final Dio _refreshDio;
  SessionExpiredCallback? onSessionExpired;

  /// Single-flight lock: ensures only ONE /auth/refresh runs at any moment.
  Completer<String?>? _refreshCompleter;

  ApiClient({required SecureTokenStore tokenStore, this.onSessionExpired})
    : _tokenStore = tokenStore,
      _dio = Dio(_baseOptions()),
      _refreshDio = Dio(_baseOptions()) {
    _dio.interceptors.add(_buildAuthInterceptor());
    if (kDebugMode) {
      _dio.interceptors.add(_buildSafeLogInterceptor());
      _refreshDio.interceptors.add(_buildSafeLogInterceptor());
    }
  }

  static BaseOptions _baseOptions() => BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: AppConfig.connectTimeout,
    receiveTimeout: AppConfig.receiveTimeout,
    headers: const {'Content-Type': 'application/json'},
    // Treat 304 (unchanged profile) and 202 (device pending) as non-error responses
    validateStatus: (status) =>
        status != null && ((status >= 200 && status < 300) || status == 304),
  );

  Dio get dio => _dio;

  /// Safe logger: NEVER logs tokens, passwords, request bodies, or response bodies.
  Interceptor _buildSafeLogInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) {
        debugPrint('[API] --> ${options.method} ${options.path}');
        handler.next(options);
      },
      onResponse: (response, handler) {
        debugPrint(
          '[API] <-- ${response.statusCode} ${response.requestOptions.method} ${response.requestOptions.path}',
        );
        handler.next(response);
      },
      onError: (err, handler) {
        debugPrint(
          '[API] ERR ${err.response?.statusCode ?? err.type.name} ${err.requestOptions.method} ${err.requestOptions.path}',
        );
        handler.next(err);
      },
    );
  }

  Interceptor _buildAuthInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) async {
        final requiresAuth = options.extra['requiresAuth'] != false;
        if (!requiresAuth) {
          return handler.next(options);
        }

        // Proactive quiet refresh if the access token is about to expire
        String? token = await _tokenStore.getAccessToken();
        if (token != null && await _tokenStore.isAccessTokenExpiringSoon()) {
          try {
            token = await _refreshSingleFlight();
          } on ApiException {
            // If proactive refresh fails offline, still try with current token
            // or let onError map the exact failure cleanly.
          }
        }

        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (err, handler) async {
        final status = err.response?.statusCode;
        final requiresAuth = err.requestOptions.extra['requiresAuth'] != false;
        final alreadyRetried = err.requestOptions.extra['_retried'] == true;

        if (status == 401 && requiresAuth && !alreadyRetried) {
          try {
            final newToken = await _refreshSingleFlight();
            if (newToken != null) {
              final retryOptions = err.requestOptions;
              retryOptions.headers['Authorization'] = 'Bearer $newToken';
              retryOptions.extra['_retried'] = true;

              final response = await _dio.fetch(retryOptions);
              return handler.resolve(response);
            }
          } on ApiException catch (apiErr) {
            return handler.reject(
              DioException(
                requestOptions: err.requestOptions,
                error: apiErr,
                response: err.response,
              ),
            );
          }
        }

        handler.next(err);
      },
    );
  }

  /// Runs AT MOST ONE /auth/refresh call at a time.
  /// Concurrent callers await the same Completer.
  Future<String?> _refreshSingleFlight() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final completer = Completer<String?>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await _tokenStore.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        await _handleSessionEnded(ApiErrorCode.sessionExpired);
        completer.completeError(
          const ApiException(
            code: ApiErrorCode.sessionExpired,
            statusCode: 401,
          ),
        );
        return await completer.future;
      }

      final response = await _refreshDio.post(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );

      final data = response.data;
      if (response.statusCode == 200 && data != null) {
        final newAccess = data['accessToken'] as String;
        final newRefresh = data['refreshToken'] as String;
        final expiresIn = (data['expiresIn'] as num?)?.toInt() ?? 900;

        // Rule: save new refresh token BEFORE using new access token
        await _tokenStore.saveTokens(
          accessToken: newAccess,
          refreshToken: newRefresh,
          expiresInSeconds: expiresIn,
        );

        completer.complete(newAccess);
        return newAccess;
      }

      final apiErr = ApiException.fromResponse(response.statusCode, data);
      if (apiErr.code == ApiErrorCode.accessRevoked ||
          apiErr.code == ApiErrorCode.sessionExpired) {
        await _handleSessionEnded(apiErr.code);
      }
      completer.completeError(apiErr);
      return await completer.future;
    } on DioException catch (e) {
      final apiErr = mapDioException(e);
      if (apiErr.code == ApiErrorCode.accessRevoked ||
          apiErr.code == ApiErrorCode.sessionExpired) {
        await _handleSessionEnded(apiErr.code);
      }
      // Note: on noConnection / timeout or 429, tokens are intentionally KEPT
      // so the same refresh token can be retried once connectivity returns.
      completer.completeError(apiErr);
      return await completer.future;
    } finally {
      _refreshCompleter = null;
    }
  }

  Future<void> _handleSessionEnded(ApiErrorCode reason) async {
    await _tokenStore.clearTokens();
    onSessionExpired?.call(reason);
  }

  /// Helper to convert any DioException into our exact ApiException.
  ApiException mapDioException(DioException e) {
    if (e.error is ApiException) {
      return e.error as ApiException;
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return const ApiException(code: ApiErrorCode.noConnection);
      case DioExceptionType.badResponse:
        return ApiException.fromResponse(
          e.response?.statusCode,
          e.response?.data,
        );
      case DioExceptionType.badCertificate:
        return const ApiException(code: ApiErrorCode.httpsRequired);
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        return const ApiException(code: ApiErrorCode.noConnection);
      case DioExceptionType.transformTimeout:
        // TODO: Handle this case.
        throw UnimplementedError();
    }
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final tokenStore = ref.watch(secureTokenStoreProvider);
  return ApiClient(tokenStore: tokenStore);
});
