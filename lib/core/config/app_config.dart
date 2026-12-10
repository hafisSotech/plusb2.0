class AppConfig {
  /// Passed at build time: --dart-define=ENV=dev or --dart-define=ENV=prod
  /// Defaults to 'prod' so a release build can never accidentally allow HTTP.
  static const String env = String.fromEnvironment('ENV', defaultValue: 'prod');

  /// Optional override when Hafis provides the final production HTTPS address:
  /// --dart-define=ENV=prod --dart-define=API_BASE_URL=https://your-domain.com
  static const String _overrideBaseHost = String.fromEnvironment(
    'API_BASE_URL',
  );

  static const String _devBaseHost = 'http://192.168.1.43:5080';
  static const String _prodBaseHost = 'https://api.plusb.sotech.in';

  static bool get isDev => env.toLowerCase() == 'dev';
  static bool get isProd => !isDev;

  static String get baseHost {
    if (_overrideBaseHost.isNotEmpty) {
      return _overrideBaseHost.replaceFirst(RegExp(r'/+$'), '');
    }
    return isDev ? _devBaseHost : _prodBaseHost;
  }

  static String get apiBaseUrl => '$baseHost/api/v1';

  /// Safety check: production builds must use HTTPS only.
  static bool get isHttpsValid => isDev || baseHost.startsWith('https://');

  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 20);
  static const Duration waitingCooldown = Duration(seconds: 30);
  static const Duration profileRefreshInterval = Duration(minutes: 15);
}
