import 'dart:convert';
import 'dart:typed_data';

import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:family_link/family_link.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Failure paths, corrupt stored state and the module's providers. Synthetic
/// data only.
const _me = UserId.value('00000000-0000-0000-0000-000000000001');
const _them = '00000000-0000-0000-0000-000000000002';
const _id = '00000000-0000-0000-0000-0000000000a1';
const _down = ApiException(code: 'network_error', isOffline: true);

class _Card implements OwnEmergencyCardReader {
  @override
  Future<EmergencyCardPayload?> read() async => const EmergencyCardPayload(name: 'Test Owner');
}

/// The shared fake, with single calls made to fail.
class _Api extends FakeFamilyLinksApi {
  bool keysDown = false;
  bool cardDown = false;

  @override
  Future<void> putKeys(String id, FamilyLinkKeyRequest request, {CancelToken? cancelToken}) =>
      keysDown ? Future.error(_down) : super.putKeys(id, request);

  @override
  Future<void> putCard(String id, PutSealedCardRequest request, {CancelToken? cancelToken}) =>
      cardDown ? Future.error(_down) : super.putCard(id, request);
}

/// A card whose plaintext is whatever the test says, to seal unreadable ones.
class _RawCard extends EmergencyCardPayload {
  const _RawCard(this.raw);
  final String raw;
  @override
  String encode() => raw;
}

FamilyLinkResponse _response({String status = 'linked', String direction = 'outgoing', String? key}) =>
    FamilyLinkResponse(
      id: _id,
      relation: 'friend',
      status: status,
      direction: direction,
      createdAt: DateTime.utc(2026),
      otherAccountId: _them,
      otherPublicKey: key,
    );

FamilyLink _link({FamilyLinkStatus status = FamilyLinkStatus.linked, String? otherName}) => FamilyLink(
      id: _id,
      relation: LinkRelation.friend,
      status: status,
      direction: LinkDirection.outgoing,
      createdAt: DateTime.utc(2026),
      otherAccountId: _them,
      otherDisplayName: otherName,
    );

void main() {
  late _Api api;
  late FakeSecureStorage storage;
  late SecureLinkLocalStore local;
  late SecureDeviceKeyStore keys;
  final sealer = EciesCardSealer();

  setUp(() {
    api = _Api();
    storage = FakeSecureStorage();
    local = SecureLinkLocalStore(storage: storage, accountId: _me.value);
    keys = SecureDeviceKeyStore(storage: storage, accountId: _me.value);
  });

  SetCardSharingUseCase sharing({String? owner = 'owner'}) => SetCardSharingUseCase(
        api: api,
        sealer: sealer,
        local: local,
        card: _Card(),
        ownerAccountId: () => owner,
      );

  Future<String> viewerKey() async => base64.encode(
        (await SecureDeviceKeyStore(storage: FakeSecureStorage(), accountId: 'viewer').ensure()).publicKey,
      );

  group('link failures', () {
    test('each transport error maps to the failure the screens branch on', () {
      AppFailure of(int status) => linkFailure(ApiException(code: 'x', statusCode: status));

      expect(of(401), isA<UnauthorizedFailure>());
      expect(of(404), isA<NotFoundFailure>());
      expect(of(409), isA<ConflictFailure>());
      expect(of(413), isA<ValidationFailure>());
      expect(of(422), isA<ValidationFailure>());
      expect(of(429).message, 'family_link_rate_limited');
      expect(of(500), isA<NetworkFailure>());
    });

    test('ending, declining and reading a card report an unreachable server', () async {
      api.failWith = _down;
      await local.write(_id, const LinkLocalState(cardSharing: true));
      final respond = RespondToFamilyLinkUseCase(api: api, keys: keys, local: local);

      expect((await EndFamilyLinkUseCase(api: api, local: local).unlink(_id)).error, isA<OfflineFailure>());
      expect((await respond.decline(_id)).error, isA<OfflineFailure>());
      expect((await respond.approve(_id)).error, isA<OfflineFailure>());
      expect((await sharing()(_link(), on: false)).error, isA<OfflineFailure>());
      expect(
        (await ReadSharedCardUseCase(api: api, sealer: sealer, keys: keys)(_link())).error,
        isA<OfflineFailure>(),
      );
      expect((await local.read(_id)).cardSharing, isTrue, reason: 'nothing is forgotten on failure');
    });

    test('a failed key upload is retried on the next pull', () async {
      api
        ..links[_id] = _response()
        ..keysDown = true;
      final refresh = RefreshFamilyLinksUseCase(api: api, keys: keys, local: local, sharing: sharing());

      expect((await refresh()).isSuccess, isTrue);
      expect((await local.read(_id)).uploadedKey, isNull);
      api.keysDown = false;
      await refresh();
      expect((await local.read(_id)).uploadedKey, isNotNull);
    });
  });

  group('sealing', () {
    test('signed out cannot seal', () async {
      expect((await sharing(owner: null)(_link(), on: true)).error, isA<UnauthorizedFailure>());
    });

    test('without a viewer key the switch is kept for the next pull', () async {
      api.links[_id] = _response();

      expect((await sharing()(_link(), on: true)).error, isA<NotFoundFailure>());
      expect((await local.read(_id)).cardSharing, isTrue);
    });

    test('a failed upload and a malformed viewer key are typed', () async {
      api
        ..links[_id] = _response(key: await viewerKey())
        ..cardDown = true;
      expect((await sharing()(_link(), on: true)).error, isA<OfflineFailure>());

      api.links[_id] = _response(key: '%%%');
      expect((await sharing()(_link(), on: true)).error, isA<ValidationFailure>());
    });

    test('the next version moves past the last one even if the clock went back', () async {
      api.links[_id] = _response(key: await viewerKey());
      const future = 9999999999999;
      await local.write(_id, const LinkLocalState(sealedVersion: future));

      await sharing()(_link(), on: true);

      expect(api.sentCards[_id]!.version, future + 1);
    });

    test('resealing does nothing while sharing is off', () async {
      expect((await sharing().resealIfStale(_link())).isSuccess, isTrue);
      expect(api.calls, isEmpty);
    });
  });

  group('opening', () {
    Future<AppResult<EmergencyCardPayload>> open(String plaintext) async {
      final viewer = await keys.ensure();
      final sealed = await sealer.seal(
        _RawCard(plaintext),
        viewerPublicKey: viewer.publicKey,
        linkId: _id,
        ownerAccountId: _them,
        version: 1,
      );
      return sealer.open(sealed, keyPair: viewer, linkId: _id, ownerAccountId: _them);
    }

    test('an unknown schema, a non-object and non-JSON plaintext are refused', () async {
      expect((await open('{"v":2}')).error.message, 'Unknown card schema');
      expect((await open('[]')).error.message, 'Unknown card schema');
      expect((await open('not json')).error.message, 'Corrupt sealed card');
    });

    test('short bytes or a broken key pair are refused', () async {
      final viewer = await keys.ensure();
      final short =
          SealedCard(version: 1, ephemeralPublicKey: Uint8List(32), nonce: Uint8List(12), ciphertext: Uint8List(1));
      final full =
          SealedCard(version: 1, ephemeralPublicKey: Uint8List(32), nonce: Uint8List(12), ciphertext: Uint8List(32));
      final broken = DeviceKeyPair(privateKey: Uint8List(3), publicKey: Uint8List(3));

      for (final (sealed, pair) in [(short, viewer), (full, broken)]) {
        final result = await sealer.open(sealed, keyPair: pair, linkId: _id, ownerAccountId: _them);
        expect(result.error, isA<ValidationFailure>());
      }
    });

    test('a card that is not base64 is refused', () async {
      api
        ..links[_id] = _response()
        ..cards[_id] = SealedCardResponse(
          version: 1,
          ephemeralPublicKey: '%',
          nonce: '%',
          ciphertext: '%',
          updatedAt: DateTime.utc(2026),
        );

      final result = await ReadSharedCardUseCase(api: api, sealer: sealer, keys: keys)(_link());

      expect(result.error.message, 'family_card_corrupt');
    });
  });

  group('stored state', () {
    const linksKey = 'balsm.family_link.links.';
    const deviceKey = 'balsm.family_link.device_key.';

    test('a corrupt link map reads as empty', () async {
      for (final raw in ['not json', '[]', '{"a":1}']) {
        await storage.writeToken('$linksKey${_me.value}', raw);
        expect(await local.readAll(), isEmpty, reason: raw);
      }
    });

    test('a corrupt or short device key is replaced by a new one', () async {
      for (final raw in ['not json', '[]', '{"sk":"AAAA","pk":"AAAA"}']) {
        await storage.writeToken('$deviceKey${_me.value}', raw);
        final pair = await SecureDeviceKeyStore(storage: storage, accountId: _me.value).ensure();
        expect(pair.privateKey, hasLength(32), reason: raw);
      }
    });

    test('the key pair is stored once and read back', () async {
      final first = await keys.ensure();
      final again = await SecureDeviceKeyStore(storage: storage, accountId: _me.value).ensure();
      expect(again.publicKey, first.publicKey);
    });
  });

  group('domain', () {
    test('a link knows what can be done with it and whose name to show', () {
      final pending = _link(status: FamilyLinkStatus.pending);
      final linked = _link(otherName: '  Server Name ');

      expect((pending.canCancel, pending.canRespond, pending.canUnlink), (true, false, false));
      expect((linked.canCancel, linked.canUnlink, linked.canShareCard), (false, true, true));
      expect(linked.displayName, 'Server Name');
      expect(pending.displayName, isEmpty);
      expect(pending.copyWith(scanned: const ScannedIdentity(name: ' Scanned ')).displayName, 'Scanned');
      expect(linked.copyWith(cardSharing: true).scanned, isNull);
      expect(const ScannedIdentity().dateOfBirthDay, isNull);
      expect(ScannedIdentity.fromJson({'name': 'T', 'dob': '2000-01-02'}).toJson(), {'name': 'T', 'dob': '2000-01-02'});
    });

    test('the lists are split by who must act, linked ones oldest first', () {
      FamilyLink at(String id, int year) => FamilyLink(
            id: id,
            relation: LinkRelation.other,
            status: FamilyLinkStatus.linked,
            direction: LinkDirection.incoming,
            createdAt: DateTime.utc(year),
          );
      final links = FamilyLinks(incoming: [at('new', 2026)], outgoing: [at('old', 2025)]);

      expect([for (final l in links.linked) l.id], ['old', 'new']);
      expect(links.awaitingMe, isEmpty);
      expect(links.waiting, isEmpty);
      expect(links.byId('new')!.id, 'new');
      expect(links.byId('none'), isNull);
    });

    test('an empty card reads with defaults and has a stable fingerprint', () async {
      final card = EmergencyCardPayload.tryFromJson({'v': 1})!;
      expect(card.allergies, isEmpty);
      expect(card.conditions, isEmpty);
      expect(card.contacts, isEmpty);
      expect(card.dateOfBirthDay, isNull);
      expect(const EmergencyCardPayload(dateOfBirth: '2000-01-02').dateOfBirthDay, DateTime(2000, 1, 2));
      expect(await card.fingerprint(), await const EmergencyCardPayload().fingerprint());
      expect(CardContact.fromJson({}).toJson(), {'name': '', 'phone': ''});
      expect(LinkRelation.fromWire('cousin'), LinkRelation.other);
      expect(LinkDirection.fromWire('INCOMING'), LinkDirection.incoming);
    });
  });

  group('providers', () {
    ProviderContainer container({UserId? signedIn = _me}) {
      final c = ProviderContainer(
        overrides: [
          familyLinksApiProvider.overrideWithValue(api),
          secureStorageProvider.overrideWithValue(storage),
          currentUserIdProvider.overrideWithValue(signedIn),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('signed out there are no links and refresh does not call the server', () async {
      final c = container(signedIn: null);

      expect((await c.read(familyLinksProvider.future)).linked, isEmpty);
      await c.read(familyLinksProvider.notifier).refresh();
      expect(api.calls, isEmpty);
      expect(await c.read(ownEmergencyCardReaderProvider).read(), isNull);
      expect(c.read(cardSealerProvider), isA<EciesCardSealer>());
    });

    test('every change pulls again; a failed pull keeps what was shown', () async {
      api
        ..knownJtis.add('jti')
        ..links['in'] = FamilyLinkResponse(
          id: 'in',
          relation: 'friend',
          status: 'pending',
          direction: 'incoming',
          createdAt: DateTime.utc(2026),
        )
        ..links['in2'] = FamilyLinkResponse(
          id: 'in2',
          relation: 'friend',
          status: 'pending',
          direction: 'incoming',
          createdAt: DateTime.utc(2026),
        );
      final c = container()..listen(familyLinksProvider, (_, __) {});
      await c.read(familyLinksProvider.future);
      final notifier = c.read(familyLinksProvider.notifier);
      FamilyLinks shown() => c.read(familyLinksProvider).value!;

      final requested = await notifier.request(jti: 'jti', relation: LinkRelation.son);
      expect(shown().waiting.single.id, requested.value);
      await notifier.cancel(requested.value);
      expect(shown().waiting, isEmpty);
      await notifier.decline('in2');
      await notifier.approve('in');
      expect(shown().linked.single.id, 'in');
      final shared = await notifier.setCardSharing(shown().byId('in')!, on: true);
      expect(shared.isFailure, isTrue, reason: 'the unbound card reader fails closed');
      await notifier.unlink('in');
      expect(shown().linked, isEmpty);

      api.failWith = _down;
      await notifier.refresh();
      expect(shown().incoming, hasLength(2));
    });

    test('the shared card is null for an unknown link and read for a linked one', () async {
      api.links[_id] = _response(direction: 'incoming');
      final c = container()..listen(familyLinksProvider, (_, __) {});
      await c.read(familyLinksProvider.future);
      c
        ..listen(sharedCardProvider(_id), (_, __) {})
        ..listen(sharedCardProvider('none'), (_, __) {});

      expect((await c.read(sharedCardProvider('none').future)).value, isNull);
      expect((await c.read(sharedCardProvider(_id).future)).value, isNull);
      expect(api.calls, contains('getCard $_id'));
    });
  });
}
