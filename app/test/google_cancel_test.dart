import 'package:duebook/features/auth/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

void main() {
  test('closing the account picker counts as a cancel', () {
    const e = GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled,
      description: 'activity is cancelled by the user.',
    );
    expect(googleCancelledByPerson(e), isTrue);
  });

  test('Google refusing the app key is not a cancel', () {
    const e = GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled,
      description: '[16] Account reauth failed.',
    );
    expect(googleCancelledByPerson(e), isFalse);
  });

  test('other Google errors are not a cancel', () {
    const e = GoogleSignInException(
      code: GoogleSignInExceptionCode.providerConfigurationError,
    );
    expect(googleCancelledByPerson(e), isFalse);
  });
}
