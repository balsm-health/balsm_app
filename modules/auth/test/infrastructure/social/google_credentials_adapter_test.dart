import 'package:auth/src/infrastructure/social/google_credentials_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

GoogleSignInException _error(GoogleSignInExceptionCode code, String? description) =>
    GoogleSignInException(code: code, description: description);

void main() {
  group('GoogleCredentialsAdapter.isUserCancel', () {
    test('backing out of the account chooser is a cancel', () {
      expect(
        GoogleCredentialsAdapter.isUserCancel(
          _error(GoogleSignInExceptionCode.canceled, 'activity is cancelled by the user.'),
        ),
        isTrue,
      );
    });

    test('a cancel with no description is a cancel', () {
      expect(GoogleCredentialsAdapter.isUserCancel(_error(GoogleSignInExceptionCode.canceled, null)), isTrue);
    });

    test('an unregistered package or SHA-1 ("[16] Account reauth failed.") is a failure', () {
      expect(
        GoogleCredentialsAdapter.isUserCancel(
          _error(GoogleSignInExceptionCode.canceled, '[16] Account reauth failed.'),
        ),
        isFalse,
      );
    });

    test('a developer error status ("[10] …") reported as canceled is a failure', () {
      expect(
        GoogleCredentialsAdapter.isUserCancel(_error(GoogleSignInExceptionCode.canceled, '[10] Developer error')),
        isFalse,
      );
    });

    test('any other code is a failure', () {
      expect(
        GoogleCredentialsAdapter.isUserCancel(_error(GoogleSignInExceptionCode.providerConfigurationError, null)),
        isFalse,
      );
    });
  });
}
