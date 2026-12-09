import 'package:flutter_riverpod/flutter_riverpod.dart';

class PlaceholderItem {
  final String title;
  final String subtitle;
  final String trailing;

  const PlaceholderItem({
    required this.title,
    required this.subtitle,
    required this.trailing,
  });
}

abstract class BusinessDataRepository {
  /// Phase 1 tiles show "-" until business endpoints exist.
  Future<String> getTileValue(String tileKey);

  /// Sample preview rows for placeholder feature screens.
  Future<List<PlaceholderItem>> getPreviewItems(String featureKey);
}

class FakeBusinessDataRepository implements BusinessDataRepository {
  @override
  Future<String> getTileValue(String tileKey) async {
    return '-';
  }

  @override
  Future<List<PlaceholderItem>> getPreviewItems(String featureKey) async {
    return switch (featureKey) {
      'stock_lookup' => const [
        PlaceholderItem(
          title: 'Sample Item A',
          subtitle: 'Main Godown',
          trailing: '42 pcs',
        ),
        PlaceholderItem(
          title: 'Sample Item B',
          subtitle: 'Branch Store',
          trailing: '18 pcs',
        ),
      ],
      'price_lookup' => const [
        PlaceholderItem(
          title: 'Sample Item A',
          subtitle: 'Retail / Wholesale',
          trailing: 'Sample rate',
        ),
        PlaceholderItem(
          title: 'Sample Item B',
          subtitle: 'Retail / Wholesale',
          trailing: 'Sample rate',
        ),
      ],
      'party_ledger' => const [
        PlaceholderItem(
          title: 'Sample Customer 1',
          subtitle: 'Sample ledger entry',
          trailing: '-',
        ),
        PlaceholderItem(
          title: 'Sample Supplier 1',
          subtitle: 'Sample ledger entry',
          trailing: '-',
        ),
      ],
      _ => const [
        PlaceholderItem(
          title: 'Sample record 1',
          subtitle: 'Preview layout only',
          trailing: '-',
        ),
        PlaceholderItem(
          title: 'Sample record 2',
          subtitle: 'Preview layout only',
          trailing: '-',
        ),
      ],
    };
  }
}

final businessDataRepositoryProvider = Provider<BusinessDataRepository>((ref) {
  return FakeBusinessDataRepository();
});
