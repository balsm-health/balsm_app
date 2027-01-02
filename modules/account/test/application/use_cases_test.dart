import 'package:account/account.dart';
import 'package:account/src/presentation/failure_text.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Api extends Mock implements AccountApi {}

/// A device-only account whose secure storage cannot be written.
class _ModeStorage extends FakeSecureStorage {
  @override
  Future<String?> readToken(String key) async => key == kAccountModeKey ? AccountMode.deviceOnly.wire : null;

  @override
  Future<void> writeToken(String key, String value) async => throw Exception('disk full');
}

class _DenyAll implements DeniedCountriesPort {
  @override
  Future<bool> isDenied(String countryCode) async => true;
}

const _user = UserId.value('00000000-0000-0000-0000-0000000000a1');
const _offline = ApiException(code: 'network_error', isOffline: true);
ApiException _status(int code) => ApiException(code: 'x', statusCode: code);

/// Status code to the failure type it must map to.
final _common = <(ApiException, Type)>[
  (_offline, OfflineFailure),
  (_status(401), UnauthorizedFailure),
  (_status(403), UnauthorizedFailure),
  (_status(400), ValidationFailure),
  (_status(422), ValidationFailure),
  (_status(500), NetworkFailure),
];

void main() {
  late _Api api;
  late FakeSecureStorage storage;
  late AccountProfileUseCase profile;
  late AppDatabase db;
  late DriftAccountDetails details;

  setUpAll(() {
    registerFallbackValue(const UpdateProfileRequest());
    registerFallbackValue(const ChangeCountryRequest(countryCode: 'EG'));
    registerFallbackValue(const ChangeLanguageRequest(preferredLanguage: 'en'));
    registerFallbackValue(const ClaimHandleRequest(handle: 'abc'));
  });

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    api = _Api();
    storage = FakeSecureStorage();
    await storage.writeToken('balsm.user_id', 'off-1');
    details = DriftAccountDetails(db);
    profile = AccountProfileUseCase(api, storage, details);
  });

  Future<void> goDeviceOnly() => storage.writeToken(kAccountModeKey, AccountMode.deviceOnly.wire);

  group('device-only profile', () {
    setUp(goDeviceOnly);

    test('a new account loads an empty profile, not null', () async {
      expect((await profile.load())!.firstName, isNull);
      expect(await profile.localDetails(), isNull);
      verifyNever(() => api.getSelf());
    });

    test('saves, keeps unchanged fields, clears on empty, joins the name', () async {
      await profile.update(
        const UpdateProfileInput(
          firstName: 'Test',
          lastName: 'Person',
          handle: 'test_handle',
          bio: 'bio',
          nationality: 'XX',
          phone: '000',
          nationalId: 'id-000',
          dateOfBirth: '1900-01-01',
          gender: Gender.female,
        ),
      );
      var saved = (await profile.localDetails())!;
      expect(saved.displayName, 'Test Person');
      expect(saved.gender, Gender.female);
      expect(saved.handle, 'test_handle');

      expect((await profile.update(const UpdateProfileInput(bio: ''))).isSuccess, isTrue);
      saved = (await profile.load())!;
      expect(saved.bio, isNull);
      expect(saved.firstName, 'Test');
      expect(saved.phone, '000');
      expect(saved.nationalId, 'id-000');
      verifyNever(() => api.updateProfile(any()));
    });

    test('a blank name has no display name', () async {
      await profile.update(const UpdateProfileInput(bio: 'b'));
      expect((await profile.localDetails())!.displayName, isNull);
    });

    test('an under-18 date of birth is refused and nothing is stored', () async {
      final r = await profile.update(UpdateProfileInput(dateOfBirth: '${DateTime.now().year - 5}-01-01'));
      expect(r.error, isA<ValidationFailure>());
      expect(await profile.localDetails(), isNull);
    });

    test('an unparsable date of birth is not treated as under 18', () async {
      expect((await profile.update(const UpdateProfileInput(dateOfBirth: 'unknown'))).isSuccess, isTrue);
    });
  });

  test('a storage write error is a StorageFailure', () async {
    final r = await AccountProfileUseCase(api, _ModeStorage(), details).update(const UpdateProfileInput(bio: 'x'));
    expect(r.error, isA<StorageFailure>());
  });

  group('details saved by an older version in secure storage', () {
    setUp(() async {
      await goDeviceOnly();
      await storage.writeToken(AccountProfileUseCase.kLocalProfileKey, '{"first_name":"Older","gender":"male"}');
    });

    test('are read', () async {
      expect((await profile.localDetails())!.firstName, 'Older');
    });

    test('are moved into the database', () async {
      await profile.localDetails();
      expect((await details.read('off-1'))!.firstName, 'Older');
    });

    test('leave secure storage once moved', () async {
      await profile.localDetails();
      expect(await storage.readToken(AccountProfileUseCase.kLocalProfileKey), isNull);
    });

    test('stay in secure storage when the database cannot take them', () async {
      await db.customStatement('DROP TABLE account_details');
      await expectLater(profile.localDetails(), throwsA(anything));
      expect(await storage.readToken(AccountProfileUseCase.kLocalProfileKey), isNotNull);
    });

    test('never replace newer ones', () async {
      await db.customStatement(
        "INSERT INTO account_details (user_id, first_name, updated_at) VALUES ('off-1', 'Newer', 1)",
      );
      expect((await profile.localDetails())!.firstName, 'Newer');
    });
  });

  group('publishLocal', () {
    test('does nothing with nothing saved', () async {
      expect((await profile.publishLocal()).isSuccess, isTrue);
      verifyNever(() => api.updateProfile(any()));
    });

    Future<void> seed() async {
      await goDeviceOnly();
      await profile.update(const UpdateProfileInput(firstName: 'Test', gender: Gender.male));
    }

    test('sends the details and forgets the local copy', () async {
      await seed();
      when(() => api.updateProfile(any())).thenAnswer((_) async {});
      expect((await profile.publishLocal()).isSuccess, isTrue);
      final sent = verify(() => api.updateProfile(captureAny())).captured.single as UpdateProfileRequest;
      expect(sent.firstName, 'Test');
      expect(sent.gender, Gender.male.name);
      expect(await profile.localDetails(), isNull);
    });

    test('keeps the local copy when sending fails', () async {
      await seed();
      when(() => api.updateProfile(any())).thenThrow(_offline);
      expect((await profile.publishLocal()).error, isA<OfflineFailure>());
      expect(await profile.localDetails(), isNotNull);
    });
  });

  group('online profile', () {
    test('load maps every field', () async {
      when(() => api.getSelf()).thenAnswer(
        (_) async => const AccountSelfResponse(
          id: 'id',
          handle: 'h_1',
          firstName: 'Test',
          gender: 'male',
          countryCode: 'EG',
          preferredLanguage: 'en',
        ),
      );
      final d = (await profile.load())!;
      expect((d.handle, d.firstName, d.gender), ('h_1', 'Test', Gender.male));
    });

    test('load is null when there is no account, and gender may be absent', () async {
      when(() => api.getSelf()).thenAnswer((_) async => null);
      expect(await profile.load(), isNull);
      when(() => api.getSelf()).thenAnswer(
        (_) async => const AccountSelfResponse(id: 'id', countryCode: 'EG', preferredLanguage: 'en'),
      );
      expect((await profile.load())!.gender, isNull);
    });

    for (final (error, type) in _common) {
      test('update maps ${error.statusCode} offline=${error.isOffline} to $type', () async {
        when(() => api.updateProfile(any())).thenThrow(error);
        final r = await profile.update(const UpdateProfileInput(bio: 'x'));
        expect(r.error.runtimeType, type);
      });
    }
  });

  group('change country', () {
    ChangeCountryUseCase make(EventBus bus, {DeniedCountriesPort? denied}) => ChangeCountryUseCase(
          api: api,
          deniedCountries: denied ?? ProviderContainer().read(deniedCountriesPortProvider),
          bus: bus,
        );
    Future<AppResult<String>> run(ChangeCountryUseCase u, String to) =>
        u.execute(userId: _user, oldCountry: 'eg', newCountry: to);

    test('sends the normalised code and publishes the change', () async {
      when(() => api.changeCountry(any())).thenAnswer((_) async {});
      final bus = FakeEventBus();
      expect((await run(make(bus), ' sa ')).value, 'SA');
      final event = bus.published.single as CountryChanged;
      expect((event.oldCountry, event.newCountry), ('EG', 'SA'));
    });

    test('rejects an empty and a denied country without calling the server', () async {
      expect((await run(make(EventBus()), ' ')).error, isA<ValidationFailure>());
      expect((await run(make(EventBus(), denied: _DenyAll()), 'SA')).error, isA<GeofenceFailure>());
      verifyNever(() => api.changeCountry(any()));
    });

    for (final (error, type) in _common) {
      test('maps ${error.statusCode} offline=${error.isOffline} to $type and publishes nothing', () async {
        when(() => api.changeCountry(any())).thenThrow(error);
        final bus = FakeEventBus();
        expect((await run(make(bus), 'SA')).error.runtimeType, type);
        expect(bus.published, isEmpty);
      });
    }
  });

  group('change language', () {
    Future<AppResult<String>> run(String to, EventBus bus) =>
        ChangeLanguageUseCase(api: api, bus: bus).execute(userId: _user, oldLanguage: 'en', newLanguage: to);

    test('publishes the change on success', () async {
      when(() => api.changeLanguage(any())).thenAnswer((_) async {});
      final bus = FakeEventBus();
      expect((await run('ar', bus)).value, 'ar');
      expect(bus.published.single, isA<LanguageChanged>());
    });

    test('rejects an unsupported language', () async {
      expect((await run('zz', EventBus())).error, isA<ValidationFailure>());
      verifyNever(() => api.changeLanguage(any()));
    });
  });

  group('claim handle', () {
    test('rejects a malformed handle without a request', () async {
      expect((await ClaimHandleUseCase(api).execute('No!')).error, isA<ValidationFailure>());
      verifyNever(() => api.claimHandle(any()));
    });

    test('returns the server handle, or the typed one', () async {
      when(() => api.claimHandle(any())).thenAnswer((_) async => const ClaimHandleResponse(handle: 'served'));
      expect((await ClaimHandleUseCase(api).execute(' typed ')).value, 'served');
      when(() => api.claimHandle(any())).thenAnswer((_) async => const ClaimHandleResponse());
      expect((await ClaimHandleUseCase(api).execute(' typed ')).value, 'typed');
    });

    for (final (error, type) in [..._common, (_status(409), ConflictFailure)]) {
      test('maps ${error.statusCode} offline=${error.isOffline} to $type', () async {
        when(() => api.claimHandle(any())).thenThrow(error);
        expect((await ClaimHandleUseCase(api).execute('typed')).error.runtimeType, type);
      });
    }
  });

  test('failure text localises offline and passes other messages through', () {
    expect(accountFailureText(const OfflineFailure()), accountStrings.current.account.offline);
    expect(accountFailureText(const ValidationFailure('own message')), 'own message');
  });

  test('locale-explicit strings load Arabic and ignore the region', () async {
    await accountStrings.loadFor(const Locale('ar'));
    expect(accountMessagesOf('ar-SA').account.language, 'اللغة');
    expect(accountMessagesOf('en_GB').account.language, 'Language');
  });

  test('providers build from the core ports', () {
    final c = ProviderContainer(
      overrides: [
        accountApiProvider.overrideWithValue(api),
        secureStorageProvider.overrideWithValue(storage),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(c.dispose);
    expect(c.read(accountProfileUseCaseProvider), isA<AccountProfileUseCase>());
    expect(c.read(changeCountryUseCaseProvider), isA<ChangeCountryUseCase>());
    expect(c.read(changeLanguageUseCaseProvider), isA<ChangeLanguageUseCase>());
    expect(c.read(claimHandleUseCaseProvider), isA<ClaimHandleUseCase>());
  });
}
