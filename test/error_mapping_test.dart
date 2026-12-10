import 'package:flutter_test/flutter_test.dart';
import 'package:plusb2/core/network/api_error.dart';

void main() {
  group('ApiException error mapping', () {
    test('maps every API contract status and error code to a plain sentence', () {
      final cases = <(int?, dynamic, ApiErrorCode, String)>[
        (
          401,
          {'error': 'INVALID_CREDENTIALS'},
          ApiErrorCode.invalidCredentials,
          'The ID or the password is not correct.',
        ),
        (
          429,
          {'error': 'TEMPORARILY_LOCKED'},
          ApiErrorCode.temporarilyLocked,
          'Too many wrong tries. Please wait 15 minutes and try again.',
        ),
        (
          429,
          null,
          ApiErrorCode.rateLimited,
          'Too many requests. Please wait a minute and try again.',
        ),
        (
          403,
          {'error': 'USER_NOT_APPROVED'},
          ApiErrorCode.userNotApproved,
          'Waiting for approval. Your administrator must approve you first.',
        ),
        (
          202,
          {'error': 'DEVICE_PENDING', 'deviceId': 'dev-123'},
          ApiErrorCode.devicePending,
          'This phone is waiting for approval by your administrator.',
        ),
        (
          403,
          {'error': 'DEVICE_REVOKED'},
          ApiErrorCode.deviceRevoked,
          'This phone has been blocked. Please contact your administrator.',
        ),
        (
          403,
          {'error': 'FIRM_NOT_ENABLED'},
          ApiErrorCode.firmNotEnabled,
          'Your company is not set up for the mobile app yet. Please contact your administrator.',
        ),
        (
          403,
          {'error': 'NO_FIRM'},
          ApiErrorCode.noFirm,
          'Your company is not set up for the mobile app yet. Please contact your administrator.',
        ),
        (
          401,
          {'error': 'INVALID_REFRESH'},
          ApiErrorCode.sessionExpired,
          'Your sign-in has ended. Please sign in again.',
        ),
        (
          403,
          {'error': 'ACCESS_REVOKED'},
          ApiErrorCode.accessRevoked,
          'Your access has been removed. Please contact your administrator.',
        ),
        (
          400,
          {'error': 'HTTPS_REQUIRED'},
          ApiErrorCode.httpsRequired,
          'Configuration error (the address must be https). Contact support.',
        ),
        (
          500,
          {'error': 'SERVER_ERROR'},
          ApiErrorCode.serverError,
          'Something went wrong. Please try again; if it continues, contact support.',
        ),
      ];

      for (final (status, body, expectedCode, expectedMessage) in cases) {
        final err = ApiException.fromResponse(status, body);
        expect(err.code, expectedCode);
        expect(err.userMessage, expectedMessage);
        // Never expose raw error codes in user-facing sentences
        expect(err.userMessage.contains('_'), isFalse);
      }
    });

    test('parses numeric or string deviceId on 202 DEVICE_PENDING', () {
      final err = ApiException.fromResponse(202, {
        'error': 'DEVICE_PENDING',
        'deviceId': 42,
      });
      expect(err.code, ApiErrorCode.devicePending);
      expect(err.deviceId, '42');
    });
  });
}
