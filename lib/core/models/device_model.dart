enum DeviceStatus { pending, approved, revoked, unknown }

class UserDevice {
  final String deviceId;
  final String name;
  final String platform;
  final DeviceStatus status;
  final DateTime? lastSeen;
  final bool? isCurrent;
  final String? installId;

  const UserDevice({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.status,
    required this.lastSeen,
    this.isCurrent,
    this.installId,
  });

  factory UserDevice.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] as String?)?.toUpperCase();
    final status = switch (rawStatus) {
      'PENDING' => DeviceStatus.pending,
      'APPROVED' => DeviceStatus.approved,
      'REVOKED' => DeviceStatus.revoked,
      _ => DeviceStatus.unknown,
    };

    return UserDevice(
      deviceId: json['deviceId']?.toString() ?? '',
      name: (json['name'] as String?) ?? 'Unknown device',
      platform: (json['platform'] as String?) ?? '',
      status: status,
      lastSeen: json['lastSeen'] is String
          ? DateTime.tryParse(json['lastSeen'] as String)
          : null,
      isCurrent: json['isCurrent'] as bool?,
      installId: json['installId'] as String?,
    );
  }
}
