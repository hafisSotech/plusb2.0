import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plusb2/core/network/api_client.dart';
import 'package:plusb2/core/storage/secure_token_store.dart';

class _InMemoryTokenStore implements SecureTokenStore {
  String? accessToken;
  String? refreshToken;
  bool expiringSoon = false;
  final List<String> saveOrderLog = [];

  _InMemoryTokenStore({this.accessToken, this.refreshToken});

  @override
  Future<void> clearTokens() async {
    accessToken = null;
    refreshToken = null;
  }

  @override
  Future<String?> getAccessToken() async => accessToken;

  @override
  Future<String> getOrCreateInstallId() async => 'test-install-id-123456';

  @override
  Future<String?> getRefreshToken() async => refreshToken;

  @override
  Future<bool> isAccessTokenExpiringSoon({
    Duration buffer = const Duration(seconds: 60),
  }) async => expiringSoon;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresInSeconds,
  }) async {
    this.refreshToken = refreshToken;
    saveOrderLog.add('refresh:$refreshToken');
    this.accessToken = accessToken;
    saveOrderLog.add('access:$accessToken');
    expiringSoon = false;
  }
}

class _FakeHttpAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  _FakeHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    '50 concurrent 401 requests trigger exactly ONE /auth/refresh call',
    () async {
      final tokenStore = _InMemoryTokenStore(
        accessToken: 'old_access',
        refreshToken: 'old_refresh',
      );

      int refreshCallCount = 0;

      final dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'));
      dio.httpClientAdapter = _FakeHttpAdapter((options) async {
        final auth = options.headers['Authorization'];
        if (auth == 'Bearer old_access') {
          return ResponseBody.fromString(
            '',
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        if (auth == 'Bearer new_access') {
          return ResponseBody.fromString(
            jsonEncode({'ok': true}),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        return ResponseBody.fromString('', 500);
      });

      final refreshDio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'));
      refreshDio.httpClientAdapter = _FakeHttpAdapter((options) async {
        refreshCallCount++;
        // Simulate real network latency so all 50 calls collide on the lock
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return ResponseBody.fromString(
          jsonEncode({
            'accessToken': 'new_access',
            'refreshToken': 'new_refresh',
            'expiresIn': 900,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final apiClient = ApiClient(
        tokenStore: tokenStore,
        dio: dio,
        refreshDio: refreshDio,
      );

      final responses = await Future.wait(
        List.generate(50, (_) => apiClient.dio.get<dynamic>('/profile')),
      );

      expect(refreshCallCount, 1);
      expect(responses.length, 50);
      for (final res in responses) {
        expect(res.statusCode, 200);
      }
      expect(tokenStore.refreshToken, 'new_refresh');
      expect(tokenStore.accessToken, 'new_access');
    },
  );
}
