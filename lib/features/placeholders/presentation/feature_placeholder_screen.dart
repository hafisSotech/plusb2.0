import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/placeholder_data_repository.dart';
import '../domain/feature_registry.dart';

class FeaturePlaceholderScreen extends ConsumerWidget {
  final String featureKey;

  const FeaturePlaceholderScreen({super.key, required this.featureKey});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final def = FeatureRegistry.lookup(featureKey);
    final repo = ref.watch(businessDataRepositoryProvider);
    final theme = Theme.of(context);

    final title = def?.title ?? 'Feature';
    final description =
        def?.description ?? 'This screen will connect to live data soon..';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsetsDirectional.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (def != null) ...[
                        Icon(def.icon, color: theme.colorScheme.primary),
                        const SizedBox(width: 10),
                      ],
                      Chip(
                        label: const Text('Coming soon'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.75,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Sample preview',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          FutureBuilder<List<PlaceholderItem>>(
            future: repo.getPreviewItems(featureKey),
            builder: (context, snapshot) {
              final items = snapshot.data ?? const [];
              if (items.isEmpty) {
                return const SizedBox.shrink();
              }
              return Card(
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return ListTile(
                      title: Text(item.title),
                      subtitle: Text(item.subtitle),
                      trailing: Text(
                        item.trailing,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
