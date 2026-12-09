import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class SecureTokenStore {
  static const _kAccessToken = 'plusb_access_token';
  static const _kRefreshToken = 'plusb_refresh_token';
  static const _kExpiresAt = 'plusb_expires_at';
  static const _kInstallId = 'plusb_install_id';

  final FlutterSecureStorage _storage;
  final Uuid _uuid;

  SecureTokenStore({FlutterSecureStorage? storage, Uuid? uuid})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          ),
      _uuid = uuid ?? const Uuid();

  /// Generates a stable random installId (36 chars, within 8–100 limit) once.
  Future<String> getOrCreateInstallId() async {
    final existing = await _storage.read(key: _kInstallId);
    if (existing != null && existing.length >= 8) {
      return existing;
    }
    final generated = _uuid.v4();
    await _storage.write(key: _kInstallId, value: generated);
    return generated;
  }

  /// IMPORTANT: Always save refreshToken BEFORE using the new accessToken.
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresInSeconds,
  }) async {
    final expiresAt = DateTime.now()
        .toUtc()
        .add(Duration(seconds: expiresInSeconds))
        .toIso8601String();

    await _storage.write(key: _kRefreshToken, value: refreshToken);
    await _storage.write(key: _kAccessToken, value: accessToken);
    await _storage.write(key: _kExpiresAt, value: expiresAt);
  }

  Future<String?> getAccessToken() => _storage.read(key: _kAccessToken);
  Future<String?> getRefreshToken() => _storage.read(key: _kRefreshToken);

  Future<bool> isAccessTokenExpiringSoon({
    Duration buffer = const Duration(seconds: 60),
  }) async {
    final raw = await _storage.read(key: _kExpiresAt);
    if (raw == null) return true;
    final expiresAt = DateTime.tryParse(raw);
    if (expiresAt == null) return true;
    return DateTime.now().toUtc().isAfter(expiresAt.subtract(buffer));
  }

  /// Clears tokens on sign-out or ACCESS_REVOKED.
  Future<void> clearTokens() async {
    await Future.wait([
      _storage.delete(key: _kAccessToken),
      _storage.delete(key: _kRefreshToken),
      _storage.delete(key: _kExpiresAt),
    ]);
  }
}

/// Riverpod tip: `Provider` is for read-only services/repositories that don't
/// notify UI directly (just like a plain `Provider<T>` in the provider package).
final secureTokenStoreProvider = Provider<SecureTokenStore>((ref) {
  return SecureTokenStore();
});
