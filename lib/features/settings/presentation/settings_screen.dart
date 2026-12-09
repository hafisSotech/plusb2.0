import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../core/models/device_model.dart';
import '../../../core/network/api_error.dart';
import '../../../core/network/device_info_helper.dart';
import '../../../core/session/session_notifier.dart';
import '../../auth/data/auth_repository.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  List<UserDevice>? _devices;
  String? _devicesError;
  bool _loadingDevices = true;
  String? _thisDeviceName;
  String _appVersion = '';
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loadingDevices = true;
      _devicesError = null;
    });

    final meta = await ref.read(deviceInfoHelperProvider).getMetadata();
    final pkg = await PackageInfo.fromPlatform();

    if (mounted) {
      setState(() {
        _thisDeviceName = meta.deviceName;
        _appVersion = '${pkg.version} (${pkg.buildNumber})';
      });
    }

    try {
      final list = await ref.read(authRepositoryProvider).fetchDevices();
      if (mounted) {
        setState(() {
          _devices = list;
          _loadingDevices = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _devicesError = e.userMessage;
          _loadingDevices = false;
        });
      }
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out'),
        content: const Text('Are you sure you want to sign out of this phone?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _signingOut = true);
    await ref.read(sessionProvider.notifier).signOut();
  }

  String _formatLastSeen(DateTime? dt) {
    if (dt == null) return 'Never';
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt.toLocal());
  }

  String _statusLabel(DeviceStatus status) => switch (status) {
    DeviceStatus.approved => 'Approved',
    DeviceStatus.pending => 'Waiting',
    DeviceStatus.revoked => 'Blocked',
    DeviceStatus.unknown => 'Unknown',
  };

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(sessionProvider).profile;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          padding: const EdgeInsetsDirectional.all(16),
          children: [
            if (profile != null) ...[
              Card(
                child: ListTile(
                  title: Text(
                    profile.user.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${profile.firm.name} • ID ${profile.user.id}',
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
            Text(
              'Your phones',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (_loadingDevices)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (_devicesError != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(_devicesError!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _loadData,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            else if (_devices == null || _devices!.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No phones found.'),
                ),
              )
            else
              Card(
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _devices!.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final device = _devices![index];
                    final isThisPhone =
                        _thisDeviceName != null &&
                        device.name.toLowerCase() ==
                            _thisDeviceName!.toLowerCase();

                    return ListTile(
                      leading: const Icon(LucideIcons.smartphone),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              device.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (isThisPhone) ...[
                            const SizedBox(width: 8),
                            Chip(
                              label: const Text('This phone'),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                            ),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        '${_statusLabel(device.status)} • Last seen: ${_formatLastSeen(device.lastSeen)}',
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 20),
            Card(
              child: ListTile(
                title: const Text('App version'),
                trailing: Text(
                  _appVersion.isEmpty ? '-' : _appVersion,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _signingOut ? null : _confirmSignOut,
              icon: const Icon(LucideIcons.logOut, size: 18),
              label: Text(_signingOut ? 'Signing out...' : 'Sign out'),
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
                side: BorderSide(color: theme.colorScheme.error),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
