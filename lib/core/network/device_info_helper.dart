import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DeviceMetadata {
  final String deviceName;
  final String platform;

  const DeviceMetadata({required this.deviceName, required this.platform});
}

class DeviceInfoHelper {
  final DeviceInfoPlugin _plugin = DeviceInfoPlugin();

  Future<DeviceMetadata> getMetadata() async {
    try {
      if (Platform.isAndroid) {
        final info = await _plugin.androidInfo;
        final raw = '${info.manufacturer} ${info.model}'.trim();
        return DeviceMetadata(
          deviceName: _truncate(raw.isEmpty ? 'Android phone' : raw),
          platform: 'android',
        );
      }
      if (Platform.isIOS) {
        final info = await _plugin.iosInfo;
        final raw = info.name.isNotEmpty ? info.name : info.utsname.machine;
        return DeviceMetadata(
          deviceName: _truncate(raw.isEmpty ? 'iPhone' : raw),
          platform: 'ios',
        );
      }
    } catch (_) {
      // Fallback if device info fails
    }
    return const DeviceMetadata(
      deviceName: 'Mobile device',
      platform: 'android',
    );
  }

  String _truncate(String value) =>
      value.length > 100 ? value.substring(0, 100) : value;
}

final deviceInfoHelperProvider = Provider<DeviceInfoHelper>((ref) {
  return DeviceInfoHelper();
});
