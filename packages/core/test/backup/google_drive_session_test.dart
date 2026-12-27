import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
// The platform seam of google_sign_in; a transitive dependency, faked only here.
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The default Drive client factory, over a fake Google platform.
class _Google extends GoogleSignInPlatform {
  final inits = <InitParameters>[];
  bool signedIn = true;
  String? token = 'test-access';
  bool refuses = false;

  @override
  Future<void> init(InitParameters params) async => inits.add(params);

  @override
  Future<AuthenticationResults?> attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) async =>
      signedIn
          ? const AuthenticationResults(
              user: GoogleSignInUserData(email: 'user@example.com', id: '1'),
              authenticationTokens: AuthenticationTokenData(idToken: null),
            )
          : null;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async {
    if (refuses) throw const GoogleSignInException(code: GoogleSignInExceptionCode.canceled);
    final t = token;
    return t == null ? null : ClientAuthorizationTokenData(accessToken: t);
  }

  @override
  bool supportsAuthenticate() => true;
  @override
  bool authorizationRequiresUserInteraction() => false;
  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) => throw UnimplementedError();
  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async =>
      null;
  @override
  Future<void> signOut(SignOutParams params) async {}
  @override
  Future<void> disconnect(DisconnectParams params) async {}
}

void main() {
  final google = _Google();
  setUpAll(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    GoogleSignInPlatform.instance = google;
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      googleServerClientId: 'server-id',
      googleIosClientId: 'ios-id',
    );
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);
  setUp(() {
    google
      ..signedIn = true
      ..token = 'test-access'
      ..refuses = false;
  });

  test('sends the Google token with each Drive request, initialising once with the flavor ids', () async {
    final sent = <http.BaseRequest>[];
    final adapter = DriveBackupAdapter();
    final found = await http.runWithClient(
      () => adapter.hasBackup('k.aes'),
      () => MockClient((request) async {
        sent.add(request);
        return http.Response(jsonEncode({'files': <Object>[]}), 200, headers: {'content-type': 'application/json'});
      }),
    );
    await GoogleSignInGate.ensureInitialized();

    expect(found, isFalse);
    expect(sent.single.headers['Authorization'], 'Bearer test-access');
    expect(google.inits.map((p) => (p.serverClientId, p.clientId)), [('server-id', 'ios-id')]);
  });

  test('no signed-in account means no session', () async {
    google.signedIn = false;
    await expectLater(DriveBackupAdapter().download('k'), throwsA(isA<BackupUnavailableException>()));
  });

  test('no granted scope, or a refused prompt, means no session', () async {
    google.token = null;
    // authorizeScopes throws when the platform returns no tokens.
    expect(await DriveBackupAdapter().hasBackup('k'), isFalse);
    google.refuses = true;
    expect(await DriveBackupAdapter().hasBackup('k'), isFalse);
  });
}
