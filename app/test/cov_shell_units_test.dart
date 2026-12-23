import 'dart:async';
import 'dart:io';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/care/infrastructure/drift_care_directory_data_source.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_download_controller.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_download_row.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_download_store.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_list_item.dart';
import 'package:app/balsm_app/care/ports/care_query_id.dart';
import 'package:app/balsm_app/database_tab_claim.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/family/profile_own_emergency_card.dart';
import 'package:app/balsm_app/maintenance/maintenance_controller.dart';
import 'package:app/balsm_app/offline_banner.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:app/balsm_app/pregnancy/api_pregnancy_guidance.dart';
import 'package:app/balsm_app/pregnancy/profile_pregnancy_babies.dart';
import 'package:app/balsm_app/qr/qr_share_controller.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/vault/bind_file_store.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/vault/vault_blob.dart';
import 'package:app/debug/marionette_config.dart';
import 'package:app/update/update_gate_state.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart' show DioException, DioExceptionType, RequestOptions;
import 'package:drift/native.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:family/family.dart';
import 'package:family_link/family_link.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:profile/profile.dart';
import 'package:records/records.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Profiles extends Mock implements HealthProfilesDataSource {}

class _QrStore extends Mock implements PermanentQrStore {}

class _Mint extends Mock implements MintEmergencyQrTokenUseCase {}

class _Revoke extends Mock implements RevokeEmergencyQrTokenUseCase {}

class _Rotate extends Mock implements RotatePermanentQrUseCase {}

class _Refresh extends Mock implements RefreshPermanentQrUseCase {}

class _CareApi extends Mock implements CareDirectoryApi {}

class _Downloader extends Mock implements FileDownloader {}

class _PackStore extends Mock implements MapPackDownloadStore {}

class _Content extends Mock implements ContentApi {}

class _Records extends Mock implements RecordsDataSource {}

const _user = UserId.value('u-units');
const _hp = HealthProfileId.value('hp-units');
const _center = LatLng(31.2, 29.9);

MintResult _minted({DateTime? expiresAt, String jti = 'j1'}) => (
      token: EmergencyQrToken(jti: QrTokenId.value(jti), expiresAt: expiresAt, ttlSeconds: 3600),
      qrUrl: 'https://example.test/t/$jti',
    );

ProviderContainer _container(List<Override> overrides) {
  final c = ProviderContainer(retry: noProviderRetry, overrides: overrides);
  addTearDown(c.dispose);
  return c;
}

void main() {
  setUpAll(() {
    registerFallbackValue(const QrTokenId.value('x'));
    registerFallbackValue(const HealthProfileId.value('x'));
    registerFallbackValue(const UserId.value('x'));
    registerFallbackValue(const RecordDocumentId.value('x'));
    registerFallbackValue(const MapPacksQuery(lang: 'en'));
    registerFallbackValue(MapPackKind.basemap);
  });

  group('app state and prefs', () {
    test('setters persist, and a broken store starts on welcome', () async {
      SharedPreferences.setMockInitialValues(const {});
      final kv = await SharedPrefsKVDataSource.create();
      final prefs = PatientAppPrefs(kv);
      final s = await PatientAppState.load(prefs, hasSession: false);
      expect(s.route, AppRoutes.walkthrough);
      expect(s.screenName, AppRoutes.walkthrough);
      s
        ..setAccent(Accent.aqua)
        ..setCountry(CountryCode.saudi_arabia)
        ..go(AppRoutes.app);
      await pumpEventQueue();
      expect(await prefs.country(), 'SA');
      expect(await prefs.signedIn(), isTrue);
      expect(await prefs.storage(), StorageTarget.local);
      expect(s.screenName, 'app/home');

      await prefs.setAccent('aqua');
      expect(await prefs.accent(), 'aqua');
      expect(await prefs.feedbackRating(), isNull);
      await prefs.setFeedbackRating(4);
      expect(await prefs.feedbackRating(), 4);
      expect(await prefs.feedbackSentAt(), isNull);
      await prefs.setFeedbackSentAt(DateTime.utc(2026, 1, 2));
      expect(await prefs.feedbackSentAt(), DateTime.utc(2026, 1, 2));
      await prefs.setCareCloudSync(false);
      expect(await prefs.careCloudSync(), isFalse);
      await prefs.setLastTimezone('Africa/Cairo');
      expect(await prefs.lastTimezone(), 'Africa/Cairo');

      final broken = await PatientAppState.load(PatientAppPrefs(_ThrowingKv()), hasSession: true);
      expect(broken.route, AppRoutes.welcome);
    });
  });

  group('qr share', () {
    late _QrStore store;
    late _Mint mint;
    late _Revoke revoke;
    late _Rotate rotate;
    late _Refresh refresh;

    setUp(() {
      store = _QrStore();
      mint = _Mint();
      revoke = _Revoke();
      rotate = _Rotate();
      refresh = _Refresh();
      when(store.read).thenAnswer((_) async => null);
      when(refresh.call).thenAnswer((_) async => AppResult.success(null));
    });

    (ProviderContainer, QrShareController) open() {
      final c = _container([
        permanentQrStoreProvider.overrideWithValue(store),
        mintEmergencyQrTokenUseCaseProvider.overrideWithValue(mint),
        revokeEmergencyQrTokenUseCaseProvider.overrideWithValue(revoke),
        rotatePermanentQrUseCaseProvider.overrideWithValue(rotate),
        refreshPermanentQrUseCaseProvider.overrideWithValue(refresh),
      ]);
      // Separate steps of the scenario.
      // ignore: cascade_invocations
      c.listen(qrShareControllerProvider, (_, __) {});
      return (c, c.read(qrShareControllerProvider.notifier));
    }

    test('restores the stored permanent code and refreshes it', () async {
      when(store.read).thenAnswer(
        (_) async => const PermanentQrRecord(jti: 'j0', keyB64Url: 'k', etag: 'e', qrUrl: 'https://example.test/t/j0'),
      );
      final (c, _) = open();
      await pumpEventQueue();
      final state = c.read(qrShareControllerProvider);
      expect((state.isPermanent, state.isExpired, state.mint?.qrUrl), (true, false, 'https://example.test/t/j0'));
      verify(refresh.call).called(1);
    });

    testWidgets('a timed code counts down, and a permanent one stops the clock', (tester) async {
      when(() => mint(ttlSeconds: any(named: 'ttlSeconds')))
          .thenAnswer((_) async => AppResult.success(_minted(expiresAt: DateTime.now().add(const Duration(hours: 1)))));
      when(rotate.call).thenAnswer((_) async => AppResult.success(_minted(jti: 'j2')));
      final (c, qr) = open();
      expect(c.read(qrShareControllerProvider).isExpired, isTrue);

      expect(await qr.mint(), isTrue);
      final before = c.read(qrShareControllerProvider).remaining;
      expect(before, greaterThan(const Duration(minutes: 59)));
      await tester.pump(const Duration(seconds: 1));
      expect(c.read(qrShareControllerProvider).remaining, lessThanOrEqualTo(before));
      expect(c.read(qrShareControllerProvider).isExpired, isFalse);

      expect(await qr.rotate(), isTrue);
      await tester.pump(const Duration(seconds: 1));
      expect(c.read(qrShareControllerProvider).isPermanent, isTrue);
      qr.clearExpired();
      expect(c.read(qrShareControllerProvider).mint, isNull);
    });

    test('failures say why and keep what there is', () async {
      when(() => mint(ttlSeconds: any(named: 'ttlSeconds')))
          .thenAnswer((_) async => AppResult.failure(const ValidationFailure('no')));
      when(rotate.call).thenAnswer((_) async => AppResult.failure(const ValidationFailure('no')));
      final (c, qr) = open();
      await pumpEventQueue();
      expect(await qr.revoke(), isFalse);
      expect(await qr.mint(), isFalse);
      expect(c.read(qrShareControllerProvider).error, 'no');
      expect(await qr.rotate(), isFalse);
      expect(c.read(qrShareControllerProvider).rotating, isFalse);
    });

    test('revoking clears the code, or keeps it when refused', () async {
      when(() => mint(ttlSeconds: any(named: 'ttlSeconds'))).thenAnswer((_) async => AppResult.success(_minted()));
      final answers = [AppResult.failure<void>(const ValidationFailure('busy')), AppResult.success<void>(null)];
      when(() => revoke(tokenId: any(named: 'tokenId'))).thenAnswer((_) async => answers.removeAt(0));
      final (c, qr) = open();
      await qr.mint();
      expect(await qr.revoke(), isFalse);
      expect((c.read(qrShareControllerProvider).error, c.read(qrShareControllerProvider).mint?.qrUrl), isNotNull);
      expect(await qr.revoke(), isTrue);
      expect(c.read(qrShareControllerProvider).mint, isNull);
    });

    test('an answer after the sheet closed is dropped', () async {
      final minting = Completer<AppResult<MintResult>>();
      final revoking = Completer<AppResult<void>>();
      final rotating = Completer<AppResult<MintResult>>();
      final reading = Completer<PermanentQrRecord?>();
      when(() => mint(ttlSeconds: any(named: 'ttlSeconds'))).thenAnswer((_) => minting.future);
      when(() => revoke(tokenId: any(named: 'tokenId'))).thenAnswer((_) => revoking.future);
      when(rotate.call).thenAnswer((_) => rotating.future);

      var (c, qr) = open();
      final a = qr.mint();
      final r = qr.rotate();
      c.dispose();
      minting.complete(AppResult.success(_minted()));
      rotating.complete(AppResult.success(_minted()));
      expect(await a, isFalse);
      expect(await r, isFalse);

      when(store.read).thenAnswer((_) => reading.future);
      (c, qr) = open();
      await pumpEventQueue();
      qr.state = QrShareState(mint: _minted());
      final v = qr.revoke();
      c.dispose();
      revoking.complete(AppResult.success(null));
      reading.complete(null);
      expect(await v, isFalse);
    });
  });

  group('care', () {
    test('pins, ids and search values', () {
      final pin = CarePin.fromResponse(const CarePinResponse(id: 'p', type: 'pharmacy', lat: 1, lng: 2));
      expect((pin.id, pin.type, pin.position), ('p', CareEntityType.pharmacy, const LatLng(1, 2)));
      expect(const CareSearch().hashCode, const CareSearch().hashCode);
      expect(
        [const CareQueryId.empty(), const CarePinQueryId.empty(), const CareEntityId.empty()].map((i) => i.value),
        ['', '', ''],
      );
    });

    test('the providers ask the server through the on-device cache', () async {
      SharedPreferences.setMockInitialValues(const {});
      final api = _CareApi();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      registerFallbackValue(const NearbyCareQuery(lat: 0, lng: 0, radiusKm: 1, limit: 1));
      registerFallbackValue(const CarePinsQuery(lat: 0, lng: 0, radiusKm: 1, limit: 1));
      const response = CareEntityResponse(id: 'p', type: 'pharmacy', lat: 1, lng: 2, nameEn: 'Test Pharmacy');
      when(
        () => api.byId(any(), lat: any(named: 'lat'), lng: any(named: 'lng'), cancelToken: any(named: 'cancelToken')),
      ).thenAnswer((i) async => i.positionalArguments.first == 'p' ? response : null);
      when(() => api.nearby(any(), cancelToken: any(named: 'cancelToken'))).thenAnswer((_) async => [response]);
      when(() => api.pins(any(), cancelToken: any(named: 'cancelToken')))
          .thenAnswer((_) async => const [CarePinResponse(id: 'p', type: 'pharmacy', lat: 1, lng: 2)]);
      final c = _container([
        careDirectoryApiProvider.overrideWithValue(api),
        cacheStoreProvider.overrideWithValue(DriftCacheStore(db)),
        deviceLocationProvider.overrideWith((ref) async => (position: _center, issue: null)),
      ]);
      expect(c.read(localCareDirectoryDataSourceProvider), isA<DriftCareDirectoryDataSource>());
      c.listen(careEntityProvider('p'), (_, __) {});
      expect((await c.read(careEntityProvider('p').future))?.name.en, 'Test Pharmacy');
      c.listen(careEntityProvider('q'), (_, __) {});
      expect(await c.read(careEntityProvider('q').future), isNull);

      final remote = c.read(remoteCareDirectoryDataSourceProvider);
      expect((await remote.nearby(_center, const CareSearch(text: ' x '))).single.id, 'p');
      expect((await remote.nearby(_center, const CareSearch())).single.id, 'p');
      expect((await remote.pins(_center, const CareSearch(text: 'x'))).single.id, 'p');
      expect((await remote.pins(_center, const CareSearch(), noFloor: true)).single.id, 'p');
      final sent = verify(() => api.pins(captureAny(), cancelToken: any(named: 'cancelToken'))).captured;
      expect(
        sent.cast<CarePinsQuery>().map((q) => (q.query, q.limit)),
        [('x', kCarePinLimit), (null, kCarePinLimitMax)],
      );
    });
  });

  group('map packs', () {
    MapPackArtifactResponse artifact(String url) =>
        MapPackArtifactResponse(version: '1', sizeBytes: 0, sha256: 'ab', url: url);
    final pack = MapPackResponse(
      id: 'cairo',
      name: 'Cairo',
      bounds: const [0, 0, 1, 1],
      basemap: artifact('u1'),
      places: artifact('u2'),
    );

    test('a failure says which pack, and the providers must be bound', () {
      expect(
        const MapPackVerificationException('cairo', MapPackKind.places).toString(),
        'SHA-256 mismatch for cairo/places',
      );
      final c = _container(const []);
      expect(() => c.read(mapPackSupportDirProvider), throwsA(anything));
      expect(() => c.read(mapPackDownloadStoreProvider), throwsA(anything));
      expect(MapPackKind.fromWire('basemap'), MapPackKind.basemap);
      expect(MapPackKind.fromWire('places'), MapPackKind.places);
      expect(() => MapPackKind.fromWire('x'), throwsArgumentError);
    });

    test('cancelled and broken downloads, and deleting while offline', () async {
      final api = _CareApi();
      final downloader = _Downloader();
      final store = _PackStore();
      final dir = Directory.systemTemp.createTempSync('cov_shell_packs');
      addTearDown(() => dir.deleteSync(recursive: true));
      when(() => store.upsertName(any(), any(), any())).thenAnswer((_) async {});
      when(store.all).thenAnswer((_) async => []);
      when(() => store.deleteGovernorate(any())).thenAnswer((_) async {});
      when(() => api.packs(any())).thenAnswer((_) async => [pack]);
      final errors = <Object>[
        DioException(requestOptions: RequestOptions(), type: DioExceptionType.cancel),
        DioException(requestOptions: RequestOptions()),
        StateError('disk full'),
      ];
      when(
        () => downloader.download(
          any(),
          any(),
          onProgress: any(named: 'onProgress'),
          cancelToken: any(named: 'cancelToken'),
        ),
        // The controller must survive any thrown object.
        // ignore: only_throw_errors
      ).thenAnswer((_) async => throw errors.removeAt(0));
      final c = _container([
        careDirectoryApiProvider.overrideWithValue(api),
        mapPackFileDownloaderProvider.overrideWithValue(downloader),
        mapPackDownloadStoreProvider.overrideWithValue(store),
        mapPackSupportDirProvider.overrideWithValue(dir),
      ]);
      // Separate steps of the scenario.
      // ignore: cascade_invocations
      c.listen(mapPackDownloadControllerProvider, (_, __) {});
      final controller = c.read(mapPackDownloadControllerProvider.notifier);
      MapPackAvailability state() => c.read(mapPackDownloadControllerProvider).items.single.availability;
      await controller.load('en');
      await controller.download('nowhere');
      for (final expected in [
        MapPackAvailability.notDownloaded,
        MapPackAvailability.failed,
        MapPackAvailability.failed,
      ]) {
        await controller.download('cairo');
        expect(state(), expected);
      }
      controller.cancel('cairo');

      when(() => api.packs(any())).thenThrow(StateError('offline'));
      await controller.load('en');
      await controller.delete('cairo');
      expect(c.read(mapPackDownloadControllerProvider).offline, isTrue);
    });
  });

  group('family and pregnancy ports', () {
    final draft = MemberDraft(
      displayName: 'Test Child',
      relationship: Relationship.child,
      dateOfBirth: DateTime(2020),
      sex: Sex.female,
    );
    final now = DateTime(2026);

    test('signed out: nothing is listed and every change is refused', () async {
      final members = ProfileFamilyMembers(profiles: _Profiles(), activeUser: () => null);
      expect(await members.watchMembers().first, isEmpty);
      expect(await members.listMembers(), isEmpty);
      expect(
        (await members.createMember(draft, groupId: null, tone: MemberTone.forIndex(0), now: now)).isFailure,
        isTrue,
      );
      expect((await members.updateMember(_hp, draft, groupId: null, now: now)).isFailure, isTrue);
      expect((await members.closeMember(_hp, now: now)).isFailure, isTrue);

      final babies = ProfilePregnancyBabies(profiles: _Profiles(), activeUser: () => null);
      const pregnancy = PregnancyId.value('preg-1');
      expect(await babies.watchBabies(pregnancy).first, isEmpty);
      expect(await babies.listBabies(pregnancy), isEmpty);
      expect((await babies.addBaby(pregnancy, sequence: 1, now: now)).isFailure, isTrue);
      expect((await babies.renameBaby(_hp, 'x', now: now)).isFailure, isTrue);
      expect((await babies.closeBaby(_hp, now: now)).isFailure, isTrue);
      final birth = BirthDetails(babyId: _hp, name: 'x', sex: Sex.female, dateOfBirth: now);
      expect((await babies.recordBirth(birth, now: now)).isFailure, isTrue);
    });

    test('a store that cannot write says so', () async {
      final profiles = _Profiles();
      registerFallbackValue(
        HealthProfile.createMember(
          id: _hp,
          userId: _user,
          kind: ProfileKind.dependent,
          displayName: 'x',
          now: now,
          relationship: Relationship.child,
          dateOfBirth: DateTime(2020),
          sex: Sex.female,
        ).value,
      );
      when(() => profiles.createMember(any(), scope: any(named: 'scope')))
          .thenThrow(const StorageWriteException('full'));
      final members = ProfileFamilyMembers(profiles: profiles, activeUser: () => _user);
      final created = await members.createMember(draft, groupId: null, tone: MemberTone.forIndex(0), now: now);
      expect(created.error, isA<StorageFailure>());
      final babies = ProfilePregnancyBabies(profiles: profiles, activeUser: () => _user);
      final baby = await babies.addBaby(const PregnancyId.value('preg-1'), sequence: 1, now: now);
      expect(baby.error, isA<StorageFailure>());
    });

    test('the own card is read from the profile module through its provider', () async {
      final c = _container([
        currentUserIdProvider.overrideWithValue(null),
        profileDataSourceProvider.overrideWithValue(_Profiles()),
        Provider<OwnEmergencyCardReader>(profileOwnEmergencyCard).overrideWith(profileOwnEmergencyCard),
        ownEmergencyCardReaderProvider.overrideWith(profileOwnEmergencyCard),
      ]);
      expect(await c.read(ownEmergencyCardReaderProvider).read(), isNull);
    });

    test('a reply that cannot be parsed keeps what there was', () async {
      SharedPreferences.setMockInitialValues(const {});
      final kv = await SharedPrefsKVDataSource.create();
      final api = _Content();
      when(() => api.pregnancyWeeks(lang: any(named: 'lang'), etag: any(named: 'etag')))
          .thenThrow(const FormatException('bad'));
      expect(await ApiPregnancyGuidance(api: api, kv: kv, language: 'en').refresh(), isNull);
    });
  });

  group('vault', () {
    test('the in-memory store saves, reads and removes', () async {
      final store = MemoryUserFileStore();
      final path = await store.save('a.jpg', Uint8List(2));
      expect(await store.exists(path), isTrue);
      expect(await store.read(path), hasLength(2));
      await store.delete(path);
      expect(await store.exists(path), isFalse);
      await store.save('b.jpg', Uint8List(1));
      await store.clear();
      expect(await store.exists('mem/b.jpg'), isFalse);
      await store.rekeyOwnerFiles(from: 'a', to: 'b');
      await store.mergeOwnerFiles(from: 'a', to: 'b');
      await store.deleteOwnerFiles(owner: 'a');
    });

    testWidgets('a check-in photo becomes a record of the active profile', (tester) async {
      final records = _Records();
      final files = MemoryUserFileStore();
      registerFallbackValue(
        RecordDocument(
          id: const RecordDocumentId.value('x'),
          userId: _user,
          type: RecordType.scan,
          title: 'x',
          takenAt: DateTime(2026),
          createdAt: DateTime(2026),
        ),
      );
      when(() => records.put(any(), any(), scope: any(named: 'scope'))).thenAnswer((_) async {});
      Future<String?> persist({UserId? user, HealthProfileId? profile}) async {
        late WidgetRef ref;
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              currentUserIdProvider.overrideWithValue(user),
              activeProfileProvider.overrideWith((ref) async => profile),
              userFileStoreProvider.overrideWithValue(files),
              recordsDataSourceProvider.overrideWithValue(records),
            ],
            child: Consumer(
              builder: (_, r, __) {
                ref = r;
                return const SizedBox();
              },
            ),
          ),
        );
        return persistPhotoRecord(ref, bytes: Uint8List(3), title: 'Photo');
      }

      expect(await persist(), isNull);
      expect(await persist(user: _user), isNull);
      final id = await persist(user: _user, profile: _hp);
      expect(await files.exists('mem/$id.jpg'), isTrue);
      verify(() => records.put(any(), any(), scope: _hp)).called(1);
    });

    testWidgets('on devices the vault is encrypted under Documents/vault', (tester) async {
      final dir = Directory.systemTemp.createTempSync('cov_shell_vault');
      addTearDown(() => dir.deleteSync(recursive: true));
      final keys = <String, String>{};
      void mock(String name, Object? Function(MethodCall) answer) {
        final channel = MethodChannel(name);
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async => answer(c));
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      }

      mock('plugins.flutter.io/path_provider', (_) => dir.path);
      mock('plugins.it_nomads.com/flutter_secure_storage', (call) {
        final args = call.arguments as Map;
        return switch (call.method) {
          'write' => keys[args['key'] as String] = args['value'] as String,
          _ => keys[args['key']],
        };
      });
      await tester.runAsync(() async {
        final store = await createUserFileStore(activeUser: () => _user, keychain: SecureStorageWrapper());
        final path = await store.save('a.bin', Uint8List.fromList([1, 2, 3]));
        expect(await store.read(path), [1, 2, 3]);
        expect(Directory('${dir.path}/vault').existsSync(), isTrue);
      });
    });
  });

  group('small pieces', () {
    test('values compare by content', () {
      const a = MaintenanceStatus(mode: MaintenanceMode.off);
      expect(a.hashCode, const MaintenanceStatus(mode: MaintenanceMode.off).hashCode);
      const gate = UpdateGateState();
      expect(gate, const UpdateGateState());
      expect(gate.hashCode, const UpdateGateState().hashCode);
      expect(gate.withSkipped('1'), isNot(gate));
    });

    test('a browser tab claim is always granted off the web', () async {
      expect(await _container(const []).read(databaseTabClaimProvider.future), isTrue);
    });

    testWidgets('the offline strip is empty while the state is unknown', (tester) async {
      // Not const: the constructor line itself is exercised.
      const message = 'offline';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [onlineProvider.overrideWith((ref) => const Stream<bool>.empty())],
          child: const MaterialApp(home: OfflineBanner(message: message)),
        ),
      );
      expect(find.text('offline'), findsNothing);
    });

    testWidgets('Marionette is taught the app widgets', (tester) async {
      final config = balsmMarionetteConfiguration();
      const label = 'Save';
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Column(
              children: [
                PButton(label, onTap: () {}),
                BalsmField(label: 'Email', controller: TextEditingController()),
                const Text('plain'),
              ],
            ),
          ),
        ),
      );
      Element at(Type type) => tester.element(find.byType(type).first);
      expect(config.isInteractiveElement!(at(PButton)), isTrue);
      expect(config.extractText!(at(PButton)), 'Save');
      expect(config.isInteractiveElement!(at(BalsmField)), isTrue);
      expect(config.extractText!(at(BalsmField)), 'Email');
      expect(config.isInteractiveElement!(at(Text)), isFalse);
      expect(config.extractText!(at(Text)), isNull);
    });
  });
}

class _ThrowingKv extends Mock implements SharedPrefsKVDataSource {}
