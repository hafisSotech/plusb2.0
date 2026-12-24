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

  ApiClient({
    required this._tokenStore,
    this.onSessionExpired,
    Dio? dio,
    Dio? refreshDio,
  }) : _dio = dio ?? Dio(_baseOptions()),
       _refreshDio = refreshDio ?? Dio(_baseOptions()) {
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
    // Treat 304 (unchanged profile) as a valid response
    validateStatus: (status) =>
        status != null && ((status >= 200 && status < 300) || status == 304),
  );

  Dio get dio => _dio;

  /// Safe logger: NEVER logs tokens, passwords, request bodies, or response bodies.
  Interceptor _buildSafeLogInterceptor() {
    String pathWithQuery(RequestOptions options) {
      final q = options.uri.query;
      return q.isEmpty ? options.path : '${options.path}?$q';
    }

    return InterceptorsWrapper(
      onRequest: (options, handler) {
        debugPrint('[API] --> ${options.method} ${pathWithQuery(options)}');
        handler.next(options);
      },
      onResponse: (response, handler) {
        debugPrint(
          '[API] <-- ${response.statusCode} '
          '${response.requestOptions.method} ${pathWithQuery(response.requestOptions)}',
        );
        handler.next(response);
      },
      onError: (err, handler) {
        debugPrint(
          '[API] ERR ${err.response?.statusCode ?? err.type.name} '
          '${err.requestOptions.method} ${pathWithQuery(err.requestOptions)}',
        );
        handler.next(err);
      },
    );
  }

  Interceptor _buildAuthInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) async {
        if (!AppConfig.isHttpsValid) {
          return handler.reject(
            DioException(
              requestOptions: options,
              error: const ApiException(
                code: ApiErrorCode.httpsRequired,
                statusCode: 400,
              ),
            ),
          );
        }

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
            // If proactive refresh fails offline, continue so caller handles cleanly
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

        // Handle live 403 revocation/block while the app is open
        if (status == 403 && requiresAuth) {
          final apiErr = ApiException.fromResponse(status, err.response?.data);
          if (apiErr.code == ApiErrorCode.deviceRevoked ||
              apiErr.code == ApiErrorCode.accessRevoked ||
              apiErr.code == ApiErrorCode.userNotApproved ||
              apiErr.code == ApiErrorCode.firmNotEnabled ||
              apiErr.code == ApiErrorCode.noFirm) {
            await _handleSessionEnded(apiErr.code);
            return handler.reject(
              DioException(
                requestOptions: err.requestOptions,
                error: apiErr,
                response: err.response,
              ),
            );
          }
        }

        // Handle 401 with single-flight rotating refresh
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
          } on DioException catch (retryErr) {
            // Without this the caller never gets an answer when the retry fails.
            return handler.reject(retryErr);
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
  /// Concurrent callers (even 50 at once) await the exact same Completer.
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

      final response = await _refreshDio.post<dynamic>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );

      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : null;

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
      if (_shouldEndSession(apiErr.code)) {
        await _handleSessionEnded(apiErr.code);
      }
      completer.completeError(apiErr);
      return await completer.future;
    } on DioException catch (e) {
      final apiErr = mapDioException(e);
      if (_shouldEndSession(apiErr.code)) {
        await _handleSessionEnded(apiErr.code);
      }
      // On noConnection / timeout / 429, tokens are intentionally kept for retry
      completer.completeError(apiErr);
      return await completer.future;
    } finally {
      _refreshCompleter = null;
    }
  }

  bool _shouldEndSession(ApiErrorCode code) =>
      code == ApiErrorCode.accessRevoked ||
      code == ApiErrorCode.deviceRevoked ||
      code == ApiErrorCode.sessionExpired ||
      code == ApiErrorCode.userNotApproved ||
      code == ApiErrorCode.firmNotEnabled ||
      code == ApiErrorCode.noFirm;

  Future<void> _handleSessionEnded(ApiErrorCode reason) async {
    await _tokenStore.clearTokens();
    onSessionExpired?.call(reason);
  }

  ApiException mapDioException(DioException e) {
    if (e.error is ApiException) {
      return e.error as ApiException;
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.transformTimeout:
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
    }
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final tokenStore = ref.watch(secureTokenStoreProvider);
  return ApiClient(tokenStore: tokenStore);
});
