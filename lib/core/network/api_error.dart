enum ApiErrorCode {
  invalidCredentials,
  temporarilyLocked,
  rateLimited,
  userNotApproved,
  devicePending,
  deviceRevoked,
  firmNotEnabled,
  noFirm,
  sessionExpired,
  accessRevoked,
  invalidRequest,
  serverError,
  httpsRequired,
  noConnection,
  unknown,
}

class ApiException implements Exception {
  final ApiErrorCode code;
  final int? statusCode;
  final String? deviceId; // populated on 202 DEVICE_PENDING

  const ApiException({required this.code, this.statusCode, this.deviceId});

  String get userMessage => switch (code) {
    ApiErrorCode.invalidCredentials => 'The ID or the password is not correct.',
    ApiErrorCode.temporarilyLocked =>
      'Too many wrong tries. Please wait 15 minutes and try again.',
    ApiErrorCode.rateLimited =>
      'Too many requests. Please wait a minute and try again.',
    ApiErrorCode.userNotApproved =>
      'Waiting for approval. Your administrator must approve you first.',
    ApiErrorCode.devicePending =>
      'This phone is waiting for approval by your administrator.',
    ApiErrorCode.deviceRevoked =>
      'This phone has been blocked. Please contact your administrator.',
    ApiErrorCode.firmNotEnabled || ApiErrorCode.noFirm =>
      'Your company is not set up for the mobile app yet. Please contact your administrator.',
    ApiErrorCode.sessionExpired =>
      'Your sign-in has ended. Please sign in again.',
    ApiErrorCode.accessRevoked =>
      'Your access has been removed. Please contact your administrator.',
    ApiErrorCode.httpsRequired =>
      'Configuration error (the address must be https). Contact support.',
    ApiErrorCode.noConnection =>
      'No connection. You can keep using the last information.',
    ApiErrorCode.invalidRequest ||
    ApiErrorCode.serverError ||
    ApiErrorCode.unknown =>
      'Something went wrong. Please try again; if it continues, contact support.',
  };

  static ApiException fromResponse(int? statusCode, dynamic data) {
    final String? rawCode = data is Map<String, dynamic>
        ? data['error'] as String?
        : null;
    final String? deviceId = data is Map<String, dynamic>
        ? data['deviceId']?.toString()
        : null;

    if (statusCode == 202 && rawCode == 'DEVICE_PENDING') {
      return ApiException(
        code: ApiErrorCode.devicePending,
        statusCode: 202,
        deviceId: deviceId,
      );
    }

    if (statusCode == 429) {
      return ApiException(
        code: rawCode == 'TEMPORARILY_LOCKED'
            ? ApiErrorCode.temporarilyLocked
            : ApiErrorCode.rateLimited,
        statusCode: 429,
      );
    }

    final mapped = switch (rawCode) {
      'INVALID_CREDENTIALS' => ApiErrorCode.invalidCredentials,
      'USER_NOT_APPROVED' => ApiErrorCode.userNotApproved,
      'DEVICE_REVOKED' => ApiErrorCode.deviceRevoked,
      'FIRM_NOT_ENABLED' => ApiErrorCode.firmNotEnabled,
      'NO_FIRM' => ApiErrorCode.noFirm,
      'ACCESS_REVOKED' => ApiErrorCode.accessRevoked,
      'INVALID_REFRESH' => ApiErrorCode.sessionExpired,
      'HTTPS_REQUIRED' => ApiErrorCode.httpsRequired,
      'INVALID_REQUEST' => ApiErrorCode.invalidRequest,
      'SERVER_ERROR' => ApiErrorCode.serverError,
      _ =>
        (statusCode == 401)
            ? ApiErrorCode.sessionExpired
            : (statusCode == 500 || statusCode == 503)
            ? ApiErrorCode.serverError
            : ApiErrorCode.unknown,
    };

    return ApiException(code: mapped, statusCode: statusCode);
  }
}
