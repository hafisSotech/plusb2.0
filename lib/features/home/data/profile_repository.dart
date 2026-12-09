import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/profile_models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../../core/storage/profile_cache.dart';

class CachedProfile {
  final UserProfile profile;
  final DateTime updatedAt;

  const CachedProfile({required this.profile, required this.updatedAt});
}

sealed class ProfileFetchResult {
  final DateTime checkedAt;
  const ProfileFetchResult(this.checkedAt);
}

class ProfileUpdated extends ProfileFetchResult {
  final UserProfile profile;
  const ProfileUpdated({required this.profile, required DateTime checkedAt})
    : super(checkedAt);
}

class ProfileNotModified extends ProfileFetchResult {
  const ProfileNotModified({required DateTime checkedAt}) : super(checkedAt);
}

class ProfileRepository {
  final ApiClient _apiClient;
  final ProfileCache _cache;

  ProfileRepository({required ApiClient apiClient, required ProfileCache cache})
    : _apiClient = apiClient,
      _cache = cache;

  Future<CachedProfile?> loadCached() async {
    final record = await _cache.readProfile();
    if (record == null) return null;
    return CachedProfile(
      profile: UserProfile.fromJson(record.profileJson),
      updatedAt: record.updatedAt,
    );
  }

  Future<ProfileFetchResult> fetchProfile({int? currentVersion}) async {
    try {
      final response = await _apiClient.dio.get(
        '/profile',
        queryParameters: currentVersion != null ? {'v': currentVersion} : null,
      );

      final now = DateTime.now().toUtc();

      if (response.statusCode == 304) {
        await _cache.touchUpdatedAt();
        return ProfileNotModified(checkedAt: now);
      }

      if (response.statusCode == 200 && response.data != null) {
        final profile = UserProfile.fromJson(response.data!);
        await _cache.saveProfileJson(response.data!);
        return ProfileUpdated(profile: profile, checkedAt: now);
      }

      throw ApiException.fromResponse(response.statusCode, response.data);
    } on DioException catch (e) {
      throw _apiClient.mapDioException(e);
    }
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(
    apiClient: ref.watch(apiClientProvider),
    cache: ref.watch(profileCacheProvider),
  );
});
