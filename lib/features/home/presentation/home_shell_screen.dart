import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/session/session_notifier.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../placeholders/data/placeholder_data_repository.dart';
import '../../placeholders/domain/feature_registry.dart';

class HomeShellScreen extends ConsumerStatefulWidget {
  const HomeShellScreen({super.key});

  @override
  ConsumerState<HomeShellScreen> createState() => _HomeShellScreenState();
}

class _HomeShellScreenState extends ConsumerState<HomeShellScreen> {
  Timer? _clockTicker;

  @override
  void initState() {
    super.initState();
    // Refresh relative "Last updated X min ago" text once per minute
    _clockTicker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTicker?.cancel();
    super.dispose();
  }

  String _greeting(String fullName) {
    final hour = DateTime.now().hour;
    final prefix = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final firstName = fullName.trim().split(RegExp(r'\s+')).first;
    return firstName.isEmpty ? prefix : '$prefix, $firstName';
  }

  String _relativeTime(DateTime? updatedAt) {
    if (updatedAt == null) return 'just now';
    final diff = DateTime.now().toUtc().difference(updatedAt.toUtc());
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${diff.inDays} d ago';
  }

  void _openMoreSheet(
    BuildContext context,
    List<FeatureDefinition> overflowModules,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final module in overflowModules)
                ListTile(
                  minVerticalPadding: 14,
                  leading: Icon(module.icon),
                  title: Text(module.title),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.push('/feature/${module.key}');
                  },
                ),
              if (overflowModules.isNotEmpty) const Divider(),
              ListTile(
                minVerticalPadding: 14,
                leading: const Icon(LucideIcons.settings),
                title: const Text('Settings'),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push('/settings');
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final profile = session.profile;
    final theme = Theme.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final tiles = FeatureRegistry.resolveTiles(profile.allowedTiles);
    final modules = FeatureRegistry.resolveModules(profile.allowedMenu);
    final hasVisibleItems = tiles.isNotEmpty || modules.isNotEmpty;

    final barModules = modules.take(2).toList();
    final overflowModules = modules.skip(2).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          profile.firm.name.isNotEmpty ? profile.firm.name : 'PlusB',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(LucideIcons.settings, size: 22),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (session.isOffline)
            StatusBanner(
              icon: LucideIcons.wifiOff,
              message:
                  'Offline - updated ${_relativeTime(session.lastUpdated)}',
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref
                  .read(sessionProvider.notifier)
                  .refreshProfile(forceFullFetch: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsetsDirectional.all(16),
                children: [
                  Text(
                    _greeting(profile.user.name),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    session.isRefreshingProfile
                        ? 'Checking for updates...'
                        : 'Last updated ${_relativeTime(session.lastUpdated)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.65,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (profile.hasNoFeatures || !hasVisibleItems)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Nothing is set up for you yet. Please ask your administrator.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                    )
                  else ...[
                    if (tiles.isNotEmpty) ...[
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: tiles.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent: (116 * textScale).clamp(116, 172),
                        ),
                        itemBuilder: (context, index) {
                          return _MetricTileCard(tile: tiles[index]);
                        },
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (modules.isNotEmpty)
                      Card(
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: modules.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final module = modules[index];
                            return ListTile(
                              minVerticalPadding: 14,
                              leading: Icon(
                                module.icon,
                                color: theme.colorScheme.primary,
                              ),
                              title: Text(
                                module.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing: const Icon(
                                LucideIcons.chevronRight,
                                size: 18,
                              ),
                              onTap: () =>
                                  context.push('/feature/${module.key}'),
                            );
                          },
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        onDestinationSelected: (index) {
          if (index == 0) return;
          if (index <= barModules.length) {
            final target = barModules[index - 1];
            context.push('/feature/${target.key}');
          } else {
            _openMoreSheet(context, overflowModules);
          }
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          for (final mod in barModules)
            NavigationDestination(icon: Icon(mod.icon), label: mod.shortLabel),
          const NavigationDestination(
            icon: Icon(LucideIcons.menu),
            label: 'More',
          ),
        ],
      ),
    );
  }
}

class _MetricTileCard extends ConsumerWidget {
  final FeatureDefinition tile;
  const _MetricTileCard({required this.tile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final repo = ref.watch(businessDataRepositoryProvider);

    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              tile.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.78),
              ),
            ),
            FutureBuilder<String>(
              future: repo.getTileValue(tile.key),
              initialData: '-',
              builder: (context, snapshot) {
                return Text(
                  snapshot.data ?? '-',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
