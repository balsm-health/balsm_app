import 'package:auth/auth.dart';
import 'package:auth/src/infrastructure/platform/device_time_zone.dart';
import 'package:auth/src/infrastructure/social/apple_credentials_adapter.dart';
import 'package:auth/src/infrastructure/social/google_credentials_adapter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// The platform interface is how google_sign_in is faked without a device.
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

/// Only the two calls the adapter makes; anything else is a test failure.
class _Google extends GoogleSignInPlatform {
  String? name;
  String? idToken = 'id-token';
  Exception? error;

  @override
  Future<void> init(InitParameters params) async {}

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) async {
    if (error case final e?) throw e;
    return AuthenticationResults(
      user: GoogleSignInUserData(email: 'e', id: 'i', displayName: name),
      authenticationTokens: AuthenticationTokenData(idToken: idToken),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(String channel, Future<Object?> Function() reply) {
    messenger.setMockMethodCallHandler(MethodChannel(channel), (_) => reply());
    addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(channel), null));
  }

  group('Apple', () {
    const channel = 'com.aboutyou.dart_packages.sign_in_with_apple';
    Map<String, Object?> credential({String? idToken}) => {
          'type': 'appleid',
          'identityToken': idToken,
          'authorizationCode': 'code',
          'givenName': 'G',
          'familyName': 'F',
        };

    Future<SocialCredentialsResult> obtain(Future<Object?> Function() reply) {
      answer(channel, reply);
      return const AppleCredentialsAdapter().obtain();
    }

    test('a credential carries the token, the code, the raw nonce and the name', () async {
      final result = await obtain(() async => credential(idToken: 'jwt')) as SocialCredentials;

      expect((result.idToken, result.authorizationCode, result.email), ('jwt', 'code', ''));
      expect((result.givenName, result.familyName), ('G', 'F'));
      expect(result.nonce, hasLength(43));
    });

    test('no identity token is a configuration failure', () async {
      final result = await obtain(() async => credential()) as SocialCredentialsFailure;

      expect(result.missingToken, isTrue);
    });

    test('only a dismissed sheet is a cancellation', () async {
      expect(
        await obtain(() async => throw PlatformException(code: 'authorization-error/canceled')),
        isA<SocialCredentialsCancelled>(),
      );
      expect(
        await obtain(() async => throw PlatformException(code: 'authorization-error/failed')),
        isA<SocialCredentialsFailure>(),
      );
      expect(await obtain(() async => null), isA<SocialCredentialsFailure>());
    });
  });

  group('Google', () {
    final google = _Google();
    setUpAll(() => GoogleSignInPlatform.instance = google);
    setUp(() {
      google
        ..name = null
        ..idToken = 'id-token'
        ..error = null;
    });
    const adapter = GoogleCredentialsAdapter(serverClientId: 'server');

    test('the one display name is split into given and family', () async {
      for (final (display, given, family) in [
        (null, null, null),
        ('  ', null, null),
        ('Given', 'Given', null),
        ('Given Two Words', 'Given', 'Two Words'),
      ]) {
        google.name = display;

        final result = await adapter.obtain() as SocialCredentials;

        expect((result.givenName, result.familyName), (given, family), reason: '$display');
        expect((result.idToken, result.email), ('id-token', 'e'));
      }
    });

    test('no id token is a configuration failure', () async {
      google.idToken = null;

      expect((await adapter.obtain() as SocialCredentialsFailure).missingToken, isTrue);
    });

    test('only a dismissed sheet is a cancellation', () async {
      google.error = const GoogleSignInException(code: GoogleSignInExceptionCode.canceled);
      expect(await adapter.obtain(), isA<SocialCredentialsCancelled>());
      google.error = const GoogleSignInException(code: GoogleSignInExceptionCode.unknownError);
      expect(await adapter.obtain(), isA<SocialCredentialsFailure>());
      google.error = Exception('boom');
      expect(await adapter.obtain(), isA<SocialCredentialsFailure>());
    });
  });

  test('the time zone is what the platform says, or null', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final read = container.read(deviceTimeZoneProvider);

    answer('flutter_timezone', () async => 'Africa/Cairo');
    expect(await read(), 'Africa/Cairo');
    answer('flutter_timezone', () async => throw PlatformException(code: 'none'));
    expect(await read(), isNull);
  });
}
