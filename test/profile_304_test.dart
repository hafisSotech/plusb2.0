import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plusb2/core/models/profile_models.dart';
import 'package:plusb2/core/network/api_client.dart';
import 'package:plusb2/core/storage/profile_cache.dart';
import 'package:plusb2/core/storage/secure_token_store.dart';
import 'package:plusb2/features/home/data/profile_repository.dart';
import 'package:plusb2/features/placeholders/domain/feature_registry.dart';

class _DummyTokenStore implements SecureTokenStore {
  @override
  Future<void> clearTokens() async {}
  @override
  Future<String?> getAccessToken() async => 'valid_token';
  @override
  Future<String> getOrCreateInstallId() async => 'install-12345678';
  @override
  Future<String?> getRefreshToken() async => 'valid_refresh';
  @override
  Future<bool> isAccessTokenExpiringSoon({
    Duration buffer = const Duration(seconds: 60),
  }) async => false;
  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresInSeconds,
  }) async {}
}

class _FakeProfileCache implements ProfileCache {
  Map<String, dynamic>? savedJson;
  DateTime? updatedAt;
  int touchCount = 0;

  @override
  Future<void> clearProfile() async {
    savedJson = null;
    updatedAt = null;
  }

  @override
  Future<String?> getRememberedUserId() async => null;

  @override
  Future<CachedProfileRecord?> readProfile() async {
    if (savedJson == null) return null;
    return CachedProfileRecord(
      profileJson: savedJson!,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  @override
  Future<void> saveProfileJson(Map<String, dynamic> jsonMap) async {
    savedJson = jsonMap;
    updatedAt = DateTime.now().toUtc();
  }

  @override
  Future<void> saveRememberedUserId(String userId) async {}

  @override
  Future<void> touchUpdatedAt() async {
    touchCount++;
    updatedAt = DateTime.now().toUtc();
  }
}

class _FakeAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  _FakeAdapter(this.handler);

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
    'GET /profile?v=6 handles 304 without overwriting cached profile',
    () async {
      final cache = _FakeProfileCache();
      await cache.saveProfileJson({
        'version': 6,
        'firm': {'code': 'SOTD', 'name': 'SOTD Demo'},
        'user': {'id': '225544', 'name': 'Anil'},
        'role': {'id': 1, 'name': 'Owner'},
        'features': ['dashboard', 'stock_lookup'],
        'menu': ['dashboard', 'stock_lookup'],
        'tiles': ['tile_sales_today'],
        'defaults': {},
      });

      dynamic capturedVersion;
      final dio = Dio(
        BaseOptions(
          baseUrl: 'https://test.local/api/v1',
          validateStatus: (s) =>
              s != null && ((s >= 200 && s < 300) || s == 304),
        ),
      );
      dio.httpClientAdapter = _FakeAdapter((options) async {
        capturedVersion = options.queryParameters['v'];
        return ResponseBody.fromString('', 304);
      });

      final apiClient = ApiClient(tokenStore: _DummyTokenStore(), dio: dio);
      final repo = ProfileRepository(apiClient: apiClient, cache: cache);

      final result = await repo.fetchProfile(currentVersion: 6);

      expect(capturedVersion, 6);
      expect(result, isA<ProfileNotModified>());
      expect(cache.touchCount, 1);
      expect(cache.savedJson?['version'], 6);
    },
  );

  test('unknown feature keys are safely ignored and never crash', () {
    final profile = UserProfile.fromJson({
      'version': 7,
      'firm': {'code': 'SOTD', 'name': 'SOTD Demo'},
      'user': {'id': '225544', 'name': 'Anil'},
      'role': {'id': 1, 'name': 'Owner'},
      'features': ['dashboard', 'future_ai_module', 'tile_sales_today'],
      'menu': ['dashboard', 'future_ai_module', 'stock_lookup'],
      'tiles': ['tile_sales_today', 'tile_future_metric'],
      'defaults': {},
    });

    // stock_lookup is in menu but not in features -> filtered out
    // future_ai_module is unknown -> ignored by FeatureRegistry
    final modules = FeatureRegistry.resolveModules(profile.allowedMenu);
    final tiles = FeatureRegistry.resolveTiles(profile.allowedTiles);

    expect(modules.map((m) => m.key).toList(), ['dashboard']);
    expect(tiles.map((t) => t.key).toList(), ['tile_sales_today']);
  });
}
