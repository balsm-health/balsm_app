import 'dart:convert';

import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:cryptography/cryptography.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Api extends Mock implements EmergencyQrApi {}

/// Synthetic identity only.
class _Reader implements ProfileIdentityReader {
  @override
  Future<ProfileQrPayload> readIdentity() async =>
      ProfileQrPayload(name: 'Test Person', lang: 'en', createdAt: DateTime.utc(2000));
}

const _offline = ApiException(code: 'offline', isOffline: true);
ApiException _status(int code) => ApiException(code: 'x', statusCode: code);

const _key = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
const _record = PermanentQrRecord(jti: 'j', keyB64Url: _key, etag: 'stale', qrUrl: 'u');

void main() {
  late _Api api;
  late PermanentQrStore store;
  late FakeEventBus bus;

  setUpAll(() {
    registerFallbackValue(const MintQrRequest(ciphertextBase64: '', ttlSeconds: 0, profileEtag: ''));
    registerFallbackValue(const UpdateQrCiphertextRequest(ciphertextBase64: '', profileEtag: ''));
  });

  setUp(() {
    api = _Api();
    store = PermanentQrStore(storage: FakeSecureStorage());
    bus = FakeEventBus();
  });

  MintEmergencyQrTokenUseCase mint() =>
      MintEmergencyQrTokenUseCase(api: api, identityReader: _Reader(), eventBus: bus, permanentStore: store);
  RevokeEmergencyQrTokenUseCase revoke() =>
      RevokeEmergencyQrTokenUseCase(api: api, eventBus: bus, permanentStore: store);

  group('temporary mint failures', () {
    for (final (error, type) in [
      (_status(401), UnauthorizedFailure),
      (_status(400), ValidationFailure),
      (_status(422), ValidationFailure),
      (_status(500), NetworkFailure),
    ]) {
      test('status ${error.statusCode} is $type and publishes nothing', () async {
        when(() => api.mint(any())).thenThrow(error);
        expect((await mint().call(ttlSeconds: 60)).error.runtimeType, type);
        expect(bus.published, isEmpty);
      });
    }

    test('a reply with no token id is a network failure', () async {
      when(() => api.mint(any())).thenThrow(TypeError());
      expect((await mint().call(ttlSeconds: 60)).error, isA<NetworkFailure>());
    });
  });

  group('revoke failures keep the record', () {
    for (final (error, type) in [
      (_status(401), UnauthorizedFailure),
      (_status(404), NotFoundFailure),
      (_offline, NetworkFailure),
    ]) {
      test('${error.statusCode} offline=${error.isOffline} is $type', () async {
        await store.write(_record);
        when(() => api.revoke(any())).thenThrow(error);
        final r = await revoke().call(tokenId: const QrTokenId.value('j'));
        expect(r.error.runtimeType, type);
        expect(await store.read(), isNotNull);
        expect(bus.published, isEmpty);
      });
    }
  });

  test('a 401 while refreshing keeps the record', () async {
    await store.write(_record);
    when(() => api.updateCiphertext(any(), any())).thenThrow(_status(401));
    final r = await RefreshPermanentQrUseCase(api: api, identityReader: _Reader(), permanentStore: store).call();
    expect(r.error, isA<UnauthorizedFailure>());
    expect((await store.read())!.etag, 'stale');
  });

  group('rotate', () {
    RotatePermanentQrUseCase rotate() =>
        RotatePermanentQrUseCase(revoke: revoke(), mint: mint(), permanentStore: store);
    setUp(() {
      when(() => api.mint(any())).thenAnswer((_) async => const MintQrResponse(tokenId: 'x', expiresAt: null));
    });

    test('with no QR yet it just mints one', () async {
      final r = await rotate().call();
      expect((await store.read())!.jti, r.value.token.jti.value);
      verifyNever(() => api.revoke(any()));
    });

    test('revokes the old token and mints a new one', () async {
      await store.write(_record);
      when(() => api.revoke('j')).thenAnswer((_) async {});
      final r = await rotate().call();
      expect(r.value.token.jti.value, isNot('j'));
      expect((await store.read())!.keyB64Url, isNot(_key));
    });

    test('mints nothing when the old token cannot be revoked', () async {
      await store.write(_record);
      when(() => api.revoke('j')).thenThrow(_offline);
      expect((await rotate().call()).error, isA<NetworkFailure>());
      verifyNever(() => api.mint(any()));
      expect((await store.read())!.jti, 'j');
    });
  });

  group('scan history', () {
    GetQrScanHistoryUseCase history() => GetQrScanHistoryUseCase(api: api);

    test('returns the entries', () async {
      when(() => api.scans()).thenAnswer((_) async => []);
      expect((await history().call()).value, isEmpty);
    });

    for (final (error, type) in [(_status(401), UnauthorizedFailure), (_status(500), NetworkFailure)]) {
      test('status ${error.statusCode} is $type', () async {
        when(() => api.scans()).thenThrow(error);
        expect((await history().call()).error.runtimeType, type);
      });
    }
  });

  group('resolve', () {
    final aes = AesGcm.with256bits();

    ResolveEmergencyQrTokenUseCase resolve() => ResolveEmergencyQrTokenUseCase(api: api);

    void reply(String ciphertextBase64) => when(() => api.resolve('t')).thenAnswer(
          (_) async => ResolveQrResponse(
            envelopeVersion: 1,
            type: 'profile',
            expiresAt: null,
            ciphertextBase64: ciphertextBase64,
          ),
        );

    Future<String> seal(String plain) async {
      final box = await aes.encrypt(utf8.encode(plain), secretKey: SecretKey(base64Url.decode('$_key=')));
      return base64.encode([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
    }

    test('decrypts a current payload with the unpadded key', () async {
      reply(await seal((await _Reader().readIdentity()).toJsonString()));
      final r = await resolve().call(tokenId: 't', keyBase64Url: _key);
      expect(r.value.payload!.name, 'Test Person');
      expect(r.value.type, 'profile');
    });

    test('a legacy payload has no data', () async {
      reply(await seal('{"createdAt":"2000-01-01T00:00:00Z"}'));
      expect((await resolve().call(tokenId: 't', keyBase64Url: _key)).value.payload, isNull);
    });

    for (final key in ['', 'short', '!!!!']) {
      test('key "$key" is refused before any request', () async {
        expect((await resolve().call(tokenId: 't', keyBase64Url: key)).error, isA<ValidationFailure>());
        verifyNever(() => api.resolve(any()));
      });
    }

    for (final (error, type) in [
      (_status(404), NotFoundFailure),
      (_status(410), NotFoundFailure),
      (_status(500), NetworkFailure),
    ]) {
      test('status ${error.statusCode} is $type', () async {
        when(() => api.resolve('t')).thenThrow(error);
        expect((await resolve().call(tokenId: 't', keyBase64Url: _key)).error.runtimeType, type);
      });
    }

    for (final (name, cipher) in [
      ('too short', base64.encode([1, 2, 3])),
      ('tampered', base64.encode(List.filled(40, 7))),
      ('not base64', '%%%'),
    ]) {
      test('a $name payload is refused', () async {
        reply(cipher);
        expect((await resolve().call(tokenId: 't', keyBase64Url: _key)).error, isA<ValidationFailure>());
      });
    }
  });

  test('providers build from the core ports', () {
    final c = ProviderContainer(
      overrides: [
        emergencyQrApiProvider.overrideWithValue(api),
        secureStorageProvider.overrideWithValue(FakeSecureStorage()),
        eventBusProvider.overrideWithValue(bus),
        profileIdentityReaderProvider.overrideWithValue(_Reader()),
      ],
    );
    addTearDown(c.dispose);
    expect(c.read(getQrScanHistoryUseCaseProvider), isA<GetQrScanHistoryUseCase>());
    expect(c.read(mintEmergencyQrTokenUseCaseProvider), isA<MintEmergencyQrTokenUseCase>());
    expect(c.read(refreshPermanentQrUseCaseProvider), isA<RefreshPermanentQrUseCase>());
    expect(c.read(resolveEmergencyQrTokenUseCaseProvider), isA<ResolveEmergencyQrTokenUseCase>());
    expect(c.read(revokeEmergencyQrTokenUseCaseProvider), isA<RevokeEmergencyQrTokenUseCase>());
    expect(c.read(rotatePermanentQrUseCaseProvider), isA<RotatePermanentQrUseCase>());
  });

  test('ports the app must bind fail loudly when it does not', () {
    final c = ProviderContainer(retry: noProviderRetry);
    addTearDown(c.dispose);
    expect(() => c.read(profileIdentityReaderProvider), throwsA(anything));
    expect(() => c.read(emergencySnapshotReaderProvider), throwsA(anything));
  });
}
