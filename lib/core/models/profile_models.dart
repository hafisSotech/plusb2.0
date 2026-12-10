class FirmInfo {
  final String code;
  final String name;

  const FirmInfo({required this.code, required this.name});

  factory FirmInfo.fromJson(Map<String, dynamic> json) => FirmInfo(
    code: (json['code'] as String?) ?? '',
    name: (json['name'] as String?) ?? '',
  );

  Map<String, dynamic> toJson() => {'code': code, 'name': name};
}

class UserInfo {
  final String id;
  final String name;

  const UserInfo({required this.id, required this.name});

  factory UserInfo.fromJson(Map<String, dynamic> json) => UserInfo(
    id: (json['id'] as String?) ?? '',
    name: (json['name'] as String?) ?? '',
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class RoleInfo {
  final int id;
  final String name;
  final String? home;

  const RoleInfo({required this.id, required this.name, this.home});

  factory RoleInfo.fromJson(Map<String, dynamic> json) => RoleInfo(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: (json['name'] as String?) ?? '',
    home: json['home'] as String?,
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'home': home};
}

class UserProfile {
  final int version;
  final FirmInfo firm;
  final UserInfo user;
  final RoleInfo? role;
  final List<String> features;
  final List<String> menu;
  final List<String> tiles;
  final Map<String, dynamic> defaults;
  final DateTime? issuedAt;

  const UserProfile({
    required this.version,
    required this.firm,
    required this.user,
    required this.role,
    required this.features,
    required this.menu,
    required this.tiles,
    required this.defaults,
    required this.issuedAt,
  });

  bool get hasNoFeatures => role == null || features.isEmpty;
  bool allowsFeature(String key) => features.contains(key);

  /// Preserves server order while guaranteeing only allowed features appear.
  List<String> get allowedMenu =>
      menu.where((key) => features.contains(key)).toList();

  List<String> get allowedTiles =>
      tiles.where((key) => features.contains(key)).toList();
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      version: (json['version'] as num?)?.toInt() ?? 0,
      firm: FirmInfo.fromJson(_mapOrEmpty(json['firm'])),
      user: UserInfo.fromJson(_mapOrEmpty(json['user'])),
      role: json['role'] is Map
          ? RoleInfo.fromJson(Map<String, dynamic>.from(json['role'] as Map))
          : null,
      features: _stringList(json['features']),
      menu: _stringList(json['menu']),
      tiles: _stringList(json['tiles']),
      defaults: _mapOrEmpty(json['defaults']),
      issuedAt: json['issuedAt'] is String
          ? DateTime.tryParse(json['issuedAt'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'firm': firm.toJson(),
    'user': user.toJson(),
    'role': role?.toJson(),
    'features': features,
    'menu': menu,
    'tiles': tiles,
    'defaults': defaults,
    'issuedAt': issuedAt?.toUtc().toIso8601String(),
  };

  static List<String> _stringList(dynamic value) {
    if (value is! List) return const [];
    return value.whereType<String>().toList();
  }

  static Map<String, dynamic> _mapOrEmpty(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return const {};
  }
}

class SignInResponse {
  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final UserProfile profile;
  final Map<String, dynamic> rawProfileJson;

  const SignInResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    required this.profile,
    required this.rawProfileJson,
  });

  factory SignInResponse.fromJson(Map<String, dynamic> json) {
    final profileMap = (json['profile'] as Map<String, dynamic>?) ?? const {};
    return SignInResponse(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      expiresIn: (json['expiresIn'] as num?)?.toInt() ?? 900,
      profile: UserProfile.fromJson(profileMap),
      rawProfileJson: profileMap,
    );
  }
}
