import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CachedProfileRecord {
  final Map<String, dynamic> profileJson;
  final DateTime updatedAt;

  const CachedProfileRecord({
    required this.profileJson,
    required this.updatedAt,
  });
}

class ProfileCache {
  static const _kProfileJson = 'plusb_profile_json';
  static const _kProfileUpdatedAt = 'plusb_profile_updated_at';
  static const _kRememberedUserId = 'plusb_last_user_id';

  Future<void> saveProfileJson(Map<String, dynamic> jsonMap) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProfileJson, jsonEncode(jsonMap));
    await prefs.setString(
      _kProfileUpdatedAt,
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  Future<void> touchUpdatedAt() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kProfileUpdatedAt,
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  Future<CachedProfileRecord?> readProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kProfileJson);
    if (raw == null) return null;

    final updatedRaw = prefs.getString(_kProfileUpdatedAt);
    final updatedAt = updatedRaw != null ? DateTime.tryParse(updatedRaw) : null;

    return CachedProfileRecord(
      profileJson: jsonDecode(raw) as Map<String, dynamic>,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  Future<void> clearProfile() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kProfileJson);
    await prefs.remove(_kProfileUpdatedAt);
  }

  Future<void> saveRememberedUserId(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRememberedUserId, userId);
  }

  Future<String?> getRememberedUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kRememberedUserId);
  }
}

final profileCacheProvider = Provider<ProfileCache>((ref) {
  return ProfileCache();
});
