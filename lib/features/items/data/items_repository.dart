import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import 'item.dart';

/// Carries the plain message shown on screen next to the retry button.
class ItemsException implements Exception {
  final String message;
  const ItemsException(this.message);
}

class ItemsRepository {
  final ApiClient _apiClient;

  ItemsRepository(this._apiClient);

  Future<List<Item>> search(String q, {CancelToken? cancelToken}) {
    return _guard(() async {
      final response = await _apiClient.dio.get<dynamic>(
        '/data/items',
        queryParameters: {'q': q, 'take': 20},
        cancelToken: cancelToken,
      );
      final data = response.data as Map;
      return (data['items'] as List)
          .map((row) => Item.fromJson(Map<String, dynamic>.from(row as Map)))
          .toList();
    });
  }

  Future<Item> fetch(String itemId, {CancelToken? cancelToken}) {
    return _guard(() async {
      final response = await _apiClient.dio.get<dynamic>(
        '/data/items/${Uri.encodeComponent(itemId)}',
        cancelToken: cancelToken,
      );
      return Item.fromJson(Map<String, dynamic>.from(response.data as Map));
    });
  }

  /// A cancelled request is rethrown as is; everything else gets a message.
  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw ItemsException(_messageFor(e));
    } catch (_) {
      throw ItemsException(
        const ApiException(code: ApiErrorCode.unknown).userMessage,
      );
    }
  }

  String _messageFor(DioException e) {
    final data = e.response?.data;
    final code = data is Map ? data['error'] : null;

    return switch ((e.response?.statusCode, code)) {
      (403, 'FORBIDDEN') => 'You do not have access to this.',
      (404, 'ITEM_NOT_FOUND') => 'This item was not found.',
      (400, 'INVALID_REQUEST') => 'Search text is too long.',
      (503, 'DATA_NOT_CONFIGURED') =>
        'Data is not ready for this company. Contact your admin.',
      // 401, no network and timeout keep the existing handling.
      _ => _apiClient.mapDioException(e).userMessage,
    };
  }
}

final itemsRepositoryProvider = Provider<ItemsRepository>((ref) {
  return ItemsRepository(ref.watch(apiClientProvider));
});
