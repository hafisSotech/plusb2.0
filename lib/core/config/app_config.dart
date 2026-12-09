class AppConfig {
  /// Change to http://10.0.2.2:5080 if testing on an Android emulator
  /// running on the same machine as the API, or HTTPS in production.
  static const String baseHost = 'http://192.168.1.43:5080';
  static const String apiBaseUrl = '$baseHost/api/v1';
  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 20);
  static const Duration waitingCooldown = Duration(seconds: 30);
  static const Duration profileRefreshInterval = Duration(minutes: 15);
}