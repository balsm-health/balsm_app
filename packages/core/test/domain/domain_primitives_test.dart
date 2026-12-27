// Constructors are called without const on purpose, so that they run.
// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables, prefer_const_constructors_in_immutables
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

String _message() => 'm'.substring(0);

void main() {
  group('AppFailure', () {
    test('toString names the failure and carries its message', () {
      final failures = <AppFailure, String>{
        ValidationFailure(_message(), code: 'c'): 'ValidationFailure: m',
        NotFoundFailure(): 'NotFoundFailure: Not found',
        ConflictFailure(): 'ConflictFailure: Conflict',
        UnauthorizedFailure(): 'UnauthorizedFailure: Unauthorized',
        ReauthRequiredFailure(_message(), methods: ['otp']): 'ReauthRequiredFailure: m',
        NetworkFailure(): 'NetworkFailure: Network error',
        StorageFailure(): 'StorageFailure: Storage error',
        AgeGateFailure(): 'AgeGateFailure: Must be 18 or older',
        GeofenceFailure(): 'GeofenceFailure: Service not available in your region',
        OfflineFailure(): 'OfflineFailure: No connection',
      };
      for (final MapEntry(:key, :value) in failures.entries) {
        expect('$key', value);
      }
    });
  });

  group('AppResult', () {
    test('a success exposes its value and folds to the success branch', () {
      final result = AppResult.success(3);
      expect(result.isSuccess, isTrue);
      expect(result.isFailure, isFalse);
      expect(result.value, 3);
      expect(result.fold((v) => 'ok $v', (f) => 'no'), 'ok 3');
      expect(AppSuccess(1).data, 1);
      expect(() => result.error, throwsA(isA<TypeError>()));
    });

    test('a failure exposes its error and folds to the failure branch', () {
      final failure = StorageFailure();
      final result = AppResult.failure<int>(failure);
      expect(result.isFailure, isTrue);
      expect(result.isSuccess, isFalse);
      expect(result.error, same(failure));
      expect(result.fold((v) => 'ok', (f) => f.message), 'Storage error');
      expect(() => result.value, throwsA(isA<TypeError>()));
      expect(AppFailureResult<int>(failure).failure, same(failure));
    });
  });

  test('isPlausibleEmail needs one @ and a dotted domain, ignoring outer spaces', () {
    expect(isPlausibleEmail(' a@b.co '), isTrue);
    for (final bad in ['', 'a', 'a@b', 'a@@b.co', 'a b@c.co']) {
      expect(isPlausibleEmail(bad), isFalse, reason: bad);
    }
  });

  test('nameIssue accepts letters in any script and reports the rest', () {
    for (final good in ['', '  ', 'Ab Cd', 'أ ب', "O'x-y.", 'é']) {
      expect(nameIssue(good), isNull, reason: good);
    }
    expect(nameIssue('a1'), NameIssue.badCharacters);
    expect(nameIssue('.a'), NameIssue.badCharacters);
    expect(nameIssue('a' * kMaxPersonNameLength), isNull);
    expect(nameIssue('a' * (kMaxPersonNameLength + 1)), NameIssue.tooLong);
  });

  test('events serialise their name and fields', () {
    final country = CountryChanged(userId: UserId.value('u'), oldCountry: 'EG', newCountry: 'SA');
    expect(country.eventName, 'country_changed');
    expect(country.toJson(), {'userId': 'u', 'oldCountry': 'EG', 'newCountry': 'SA'});
    final language = LanguageChanged(userId: UserId.value('u'), oldLanguage: 'en', newLanguage: 'ar');
    expect(language.eventName, 'language_changed');
    expect(language.toJson(), {'userId': 'u', 'oldLanguage': 'en', 'newLanguage': 'ar'});
    expect(SessionExpired().eventName, 'session_expired');
    expect(SessionExpired().toJson(), isEmpty);
  });

  group('ids', () {
    test('each typed id generates its prefix and round-trips', () {
      final ids = <String, UniqueId>{
        'entity': EntityId.uuid(),
        'hp': HealthProfileId.uuid(),
        'grp': MemberGroupId.uuid(),
        'preg': PregnancyId.uuid(),
        'usr': UserId.uuid(),
      };
      for (final MapEntry(:key, :value) in ids.entries) {
        expect(value.prefix, key);
        expect(value.isLocal, isTrue);
        expect(value.isNotEmpty, isTrue);
      }
    });

    test('fromString keeps a value and passes null through', () {
      final parsers = <UniqueId? Function(String?)>[
        EntityId.fromString,
        HealthProfileId.fromString,
        MemberGroupId.fromString,
        PregnancyId.fromString,
        UserId.fromString,
        UniqueId.fromString,
      ];
      for (final parse in parsers) {
        expect(parse(null), isNull);
        expect(parse('x')!.value, 'x');
      }
    });

    test('empty ids are empty', () {
      for (final id in <UniqueId>[
        EntityId.empty(),
        HealthProfileId.empty(),
        MemberGroupId.empty(),
        PregnancyId.empty(),
        UserId.empty(),
        UniqueId.empty(),
      ]) {
        expect(id.isEmpty, isTrue);
      }
    });

    test('json round trip keeps every field and omits a blank prefix', () {
      final id = UniqueId.uuidv7('pre');
      final back = UniqueId.fromJson(id.toJson());
      expect(back, id);
      expect((back.prefix, back.isLocal, back.type), ('pre', true, UniqueId.key_uuid_v7));
      expect(id.storeKey(), contains('"value":"${id.value}"'));
      expect('$id', id.value);

      final bare = UniqueId.fromJson({'value': 'v'});
      expect((bare.prefix, bare.isLocal, bare.type), ('', false, UniqueId.key_uuid_v7));
      expect(bare.toJson().containsKey('prefix'), isFalse);
    });

    test('a timestamp id is a local ISO time', () {
      final id = UniqueId.timestamp('t');
      expect(id.type, UniqueId.key_timestamp);
      expect(DateTime.tryParse(id.value), isNotNull);
    });
  });

  group('UuidV7', () {
    test('carries the time it was made and round-trips as text and bytes', () {
      final before = DateTime.now().toUtc().subtract(const Duration(seconds: 5));
      final id = UuidV7.generate();
      expect(id.timestamp.isAfter(before), isTrue);
      final parsed = UuidV7.fromString('$id');
      expect(parsed, id);
      expect(parsed.hashCode, id.hashCode);
      expect(parsed.toBytes(), id.toBytes());
      expect(UuidV7.fromString('01890a5d-ac96-774b-bcce-b302099a8057').timestamp.year, 2023);
    });
  });

  test('Iso8601Timestamp compares by instant', () {
    final t = Iso8601Timestamp.fromString('2024-01-02T03:04:05.000Z');
    final same = Iso8601Timestamp.fromDateTime(DateTime.utc(2024, 1, 2, 3, 4, 5));
    expect(t, same);
    expect(t.hashCode, same.hashCode);
    expect('$t', '2024-01-02T03:04:05.000Z');
    expect(t.toDateTime().isUtc, isTrue);
    expect(Iso8601Timestamp.now(), isNot(t));
  });

  group('wire enums', () {
    test('BloodType', () {
      expect(BloodType.tryParse(null), isNull);
      expect(BloodType.tryParse('zz'), isNull);
      expect(BloodType.tryParse('A+'), BloodType.aPositive);
      expect(BloodType.bombay.label, 'Oh (Bombay)');
      expect(BloodType.oNegative.label, 'O-');
    });

    test('FamilyLinkStatus', () {
      expect(FamilyLinkStatus.tryFromWire(' Linked '), FamilyLinkStatus.linked);
      expect(FamilyLinkStatus.tryFromWire(null), isNull);
      expect(FamilyLinkStatus.values.where((s) => s.isOpen), [FamilyLinkStatus.linked, FamilyLinkStatus.pending]);
      expect(FamilyLinkStatus.declined.wire, 'declined');
    });

    test('Gender, Sex, ProfileKind and ProfileStatus default safely', () {
      expect(Gender.fromString(' FEMALE'), Gender.female);
      expect(Gender.fromString('male'), Gender.male);
      expect(Gender.fromString(null), Gender.other);
      expect(Sex.tryFromWire('male'), Sex.male);
      expect(Sex.tryFromWire('x'), isNull);
      expect(Sex.female.wire, 'female');
      expect(ProfileKind.fromWire('self'), ProfileKind.self);
      expect(ProfileKind.fromWire(null), ProfileKind.dependent);
      expect(ProfileKind.prenatal.wire, 'prenatal');
      expect(ProfileStatus.fromWire('closed'), ProfileStatus.closed);
      expect(ProfileStatus.fromWire('?'), ProfileStatus.active);
      expect(ProfileStatus.active.wire, 'active');
    });

    test('AccountMode reads anything unknown as online', () {
      expect(AccountMode.fromWire(AccountMode.deviceOnly.wire), AccountMode.deviceOnly);
      expect(AccountMode.fromWire(null), AccountMode.online);
      expect('${DeviceOnlyAccountException()}', 'DeviceOnlyAccountException');
    });
  });

  group('CountryCode', () {
    test('a known country has metadata, an unlisted one neutral defaults', () {
      final eg = CountryCode.fromCode(' eg ');
      expect(eg.isKnown, isTrue);
      expect((eg.englishName, eg.englishDemonym, eg.dialCode), ('Egypt', 'Egyptian', '+20'));
      expect(eg.currency, CurrencyCode.egp);
      expect(eg.defaultTimezone, isNot('UTC'));
      expect(eg.emergencyNumber, '123');

      final unlisted = CountryCode.fromCode('xx');
      expect(unlisted.isKnown, isFalse);
      expect((unlisted.englishName, unlisted.englishDemonym), ('XX', 'XX'));
      expect((unlisted.dialCode, unlisted.emergencyNumber, unlisted.defaultTimezone), ('', '', 'UTC'));
      expect(unlisted.currency, CurrencyCode.usd);
      expect('$unlisted', 'XX');
    });

    test('malformed input is refused', () {
      expect(() => CountryCode.fromCode('E1'), throwsArgumentError);
      expect(CountryCode.tryFromCode('EGY'), isNull);
      expect(CountryCode.tryFromCode('xx')!.value, 'XX');
    });
  });

  test('CurrencyCode resolves known codes, accepts other ISO shapes and refuses the rest', () {
    expect(CurrencyCode(' kwd ').minorUnitsPerMajor, 1000);
    final other = CurrencyCode('zzz');
    expect((other.value, other.symbol, other.minorUnitDigits, '$other'), ('ZZZ', 'ZZZ', 2, 'ZZZ'));
    expect(other, CurrencyCode('ZZZ'));
    expect(() => CurrencyCode('z1z'), throwsArgumentError);
  });

  test('Money adds in one currency and refuses to mix', () {
    final a = Money.fromMajor(1.25, CurrencyCode.usd);
    final b = Money(currency: CurrencyCode.usd, minorUnits: 75);
    expect((a + b).minorUnits, 200);
    expect((a - b).amount, 0.5);
    expect('$a', 'USD 1.25');
    expect(() => a + Money(currency: CurrencyCode.eur, minorUnits: 1), throwsArgumentError);
    expect(a, isNot(b));
  });

  test('Nationality compares by country', () {
    final n = Nationality.ofCode('eg');
    expect(n, Nationality(CountryCode.fromCode('EG')));
    expect('$n', 'Nationality(EG)');
  });

  group('LanguageCode', () {
    test('supported languages resolve to the curated instances', () {
      expect(LanguageCode.fromCode('AR '), same(LanguageCode.ar));
      expect(LanguageCode.ar.listSeparator, '، ');
      expect(LanguageCode.en.listSeparator, ', ');
      expect(LanguageCode.en.toTag(), 'en');
      expect(LanguageCode.en.toTag(''), 'en');
      expect(LanguageCode.en.toTag('gb'), 'en-GB');
    });

    test('another ISO code gets a direction; junk is refused', () {
      final fa = LanguageCode.fromCode('fa');
      expect((fa.value, fa.nativeName, fa.isRtl, fa.isFullySupported), ('fa', 'fa', true, false));
      expect('${LanguageCode.fromCode('fr')}', 'fr');
      expect(() => LanguageCode.fromCode('f1'), throwsArgumentError);
    });

    test('resolveUi prefers the saved choice, then the device, then Arabic', () {
      expect(LanguageCode.resolveUi(saved: 'en', deviceTags: ['ar']), LanguageCode.en);
      expect(LanguageCode.resolveUi(saved: 'fr', deviceTags: ['de', 'en_US']), LanguageCode.en);
      expect(LanguageCode.resolveUi(), LanguageCode.ar);
    });
  });

  group('PhoneNumber', () {
    final eg = CountryCode.fromCode('EG');
    String? error(String raw) {
      final result = PhoneNumber.create(country: eg, raw: raw);
      return result.fold((_) => null, (f) => f.message);
    }

    test('create rejects empty, short and long numbers with a code', () {
      expect(PhoneNumber.create(country: eg, raw: '+20 111 1111').value.nationalNumber, '1111111');
      expect(error(''), 'phone.empty');
      expect(error('abc'), 'phone.empty');
      expect(error('111'), 'phone.too_short');
      expect(error('1' * 16), 'phone.too_long');
    });

    test('tryParse finds the country by dial code and formats', () {
      final phone = PhoneNumber.tryParse('+20 0111 1111')!;
      expect(phone.country, eg);
      expect(phone.nationalNumber, '1111111');
      expect(phone.display(), '+20 111 111 1');
      expect('$phone', '+201111111');
      expect(phone, PhoneNumber.create(country: eg, raw: '1111111').value);
      expect(PhoneNumber.tryParse('abc'), isNull);
      expect(PhoneNumber.tryParse('000'), isNull);
    });
  });

  test('Tag falls back to the Arabic value, then the key', () {
    final tag = Tag('k', values: {LanguageCode.ar: 'ك'});
    expect(tag.valueOf(LanguageCode.en), 'ك');
    expect(tag.valueOf(LanguageCode.ar), 'ك');
    expect(tag.valueOf(LanguageCode.en, LanguageCode.en), 'k');
    expect(tag.firstWhere((l, _) => l == LanguageCode.ar), 'ك');
    expect(tag.firstWhere((l, _) => l == LanguageCode.en), isNull);
    final twin = Tag('k', values: {LanguageCode.ar: 'ك'});
    expect(tag, twin);
    expect(tag.hashCode, twin.hashCode);
  });

  test('value objects and BaseEnum compare by type and value', () {
    expect(_Status('a').matchAny([_Status('a')]), isTrue);
    expect(_Status('a').matchAny([_Status('b')]), isFalse);
    expect(_Id(1), _Id(1));
    expect(
      Money(currency: CurrencyCode.usd, minorUnits: 1).hashCode,
      Money(currency: CurrencyCode.usd, minorUnits: 1).hashCode,
    );
    expect('x'.mapNotNull((v) => '$v!'), 'x!');
    expect((null as String?).mapNotNull((v) => v), isNull);
  });

  test('provenance rejects unknown wire values and compares by content', () {
    expect(() => ProvenanceActorKind.fromWire('x'), throwsFormatException);
    expect(() => ProvenanceAction.fromWire('x'), throwsFormatException);
    final at = DateTime.utc(2024);
    final actor = ProvenanceActor.other(ProvenanceActorKind.doctor, displayName: 'n');
    final event = ProvenanceEvent(id: 'e', actor: actor, action: ProvenanceAction.added, at: at);
    final twin = ProvenanceEvent(id: 'e', actor: actor, action: ProvenanceAction.added, at: at);
    expect(event, twin);
    expect(event.hashCode, twin.hashCode);
    expect(actor.hashCode, ProvenanceActor.other(ProvenanceActorKind.doctor, displayName: ' n ').hashCode);
    expect(EntryHistory([event]).hashCode, EntryHistory([twin]).hashCode);
    expect(EntryHistory([event]), EntryHistory([twin]));
    expect(EntryHistory([event]), isNot(EntryHistory.none));
    expect(EntryHistory.none.isEmpty, isTrue);
  });
}

class _Status extends BaseEnum<String, _Status> {
  _Status(super.value);
}

class _Id extends Id<int> {
  _Id(super.value);
}
