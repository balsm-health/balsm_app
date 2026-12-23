import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:profile/profile.dart';

/// Validation, limits, missing-profile and storage-failure paths of every
/// profile use case. Every entry is invented.
class MockProfiles extends Mock implements HealthProfilesDataSource {}

class MockAllergies extends Mock implements AllergiesDataSource {}

class MockConditions extends Mock implements ChronicConditionsDataSource {}

class MockContacts extends Mock implements EmergencyContactsDataSource {}

class MockProviders extends Mock implements CareProvidersDataSource {}

const user = UserId.value('u-edges');
const otherProfile = HealthProfileId.value('hp-nowhere');
final String long = 'x' * 101;

HealthProfile emptyProfile() => HealthProfile(
      id: const HealthProfileId.value('hp-edges'),
      userId: user,
      bloodType: null,
      allergies: const [],
      conditions: const [],
      emergencyContacts: const [],
      updatedAt: DateTime.utc(2026),
    );

void expectFailure<F extends AppFailure>(AppResult<Object?> r) => expect(r.error, isA<F>());

void main() {
  late AppDatabase db;
  late ProviderContainer c;

  setUpAll(() {
    registerFallbackValue(emptyProfile());
    registerFallbackValue(user);
    registerFallbackValue(otherProfile);
    registerFallbackValue(const AllergyId.value('f'));
    registerFallbackValue(const ChronicConditionId.value('f'));
    registerFallbackValue(const EmergencyContactId.value('f'));
    registerFallbackValue(const CareProviderId.value('f'));
    registerFallbackValue(
      CareProvider(
        id: const CareProviderId.value('f'),
        healthProfileId: otherProfile,
        type: CareProviderType.other,
        name: 'f',
        createdAt: DateTime.utc(2026),
      ),
    );
    registerFallbackValue(
      Allergy(
        id: const AllergyId.value('f'),
        healthProfileId: otherProfile,
        name: 'f',
        severity: 'mild',
        isControlledSubstance: false,
        createdAt: DateTime.utc(2026),
      ),
    );
  });

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [appDatabaseProvider.overrideWithValue(db), currentUserIdProvider.overrideWithValue(user)],
    );
  });
  tearDown(() async {
    c.dispose();
    await db.close();
  });

  Future<HealthProfile> self() async => (await c.read(profileDataSourceProvider).getProfile(user))!;

  CareProvider provider({String name = 'Test Clinic'}) => CareProvider(
        id: const CareProviderId.value('cp-edges'),
        healthProfileId: emptyProfile().id,
        type: CareProviderType.clinic,
        name: name,
        createdAt: DateTime.utc(2026),
      );

  group('first save creates the self profile', () {
    test('allergy', () async {
      final r = await c.read(addAllergyUseCaseProvider).execute(userId: user, name: 'Testant', severity: 'mild');
      expect(r.value.allergies.single.name, 'Testant');
    });

    test('condition', () async {
      final r = await c
          .read(addChronicConditionUseCaseProvider)
          .execute(userId: user, name: 'Testosis', icd10Code: ' e11 ', onsetYear: 2000);
      expect((r.value.conditions.single.icd10Code, r.value.conditions.single.onsetYear), ('e11', 2000));
    });

    test('emergency contact, with a blank relation stored as none', () async {
      final r = await c
          .read(addEmergencyContactUseCaseProvider)
          .execute(userId: user, name: 'Test Person', phone: '000', relation: '  ');
      expect(r.value.emergencyContacts.single.relation, isNull);
    });

    test('care provider', () async {
      await c
          .read(addCareProviderUseCaseProvider)
          .execute(userId: user, type: CareProviderType.doctor, name: 'Test Doctor', notes: 'n' * 600);
      final rows = await c.read(careProvidersDataSourceProvider).findAll(scope: (await self()).id);
      expect(rows.single.notes, hasLength(AddCareProviderUseCase.maxNotesLength));
    });

    test('imported contacts', () async {
      final r = await c.read(importCareContactsUseCaseProvider).execute(
        userId: user,
        contacts: [
          ImportedContact(id: '1', name: 'n' * 300, phones: const ['0000001']),
        ],
      );
      expect(r.value.single.name, hasLength(ImportCareContactsUseCase.maxFieldLength));
    });

    test('measurements', () async {
      final r = await c.read(updateHealthProfileUseCaseProvider).execute(userId: user, weightKg: 70, heightCm: 170);
      expect((r.value.weightKg, r.value.heightCm), (70, 170));
      expect((await self()).weightKg, 70);
    });
  });

  group('input is refused', () {
    test('allergy name and severity', () async {
      final add = c.read(addAllergyUseCaseProvider);
      for (final (name, severity) in [('  ', 'mild'), (long, 'mild'), ('Testant', 'deadly')]) {
        expectFailure<ValidationFailure>(await add.execute(userId: user, name: name, severity: severity));
      }
    });

    test('condition name', () async {
      final add = c.read(addChronicConditionUseCaseProvider);
      for (final name in [' ', long]) {
        expectFailure<ValidationFailure>(await add.execute(userId: user, name: name));
      }
    });

    test('condition code and onset year', () async {
      final add = c.read(addChronicConditionUseCaseProvider);
      expectFailure<ValidationFailure>(await add.execute(userId: user, name: 'a', icd10Code: 'x' * 11));
      for (final year in [1899, DateTime.now().year + 1]) {
        expectFailure<ValidationFailure>(await add.execute(userId: user, name: 'a', onsetYear: year));
      }
    });

    test('contact name and phone', () async {
      final add = c.read(addEmergencyContactUseCaseProvider);
      expectFailure<ValidationFailure>(await add.execute(userId: user, name: ' ', phone: '0'));
      expectFailure<ValidationFailure>(await add.execute(userId: user, name: 'Test', phone: ' '));
    });

    test('provider name', () async {
      expectFailure<ValidationFailure>(
        await c.read(addCareProviderUseCaseProvider).execute(userId: user, type: CareProviderType.other, name: ' '),
      );
      expectFailure<ValidationFailure>(
        await c
            .read(updateCareProviderUseCaseProvider)
            .execute(userId: user, provider: provider(), type: CareProviderType.other, name: ' '),
      );
    });

    test('weight and height outside their ranges, accepted on the bounds', () async {
      final update = c.read(updateHealthProfileUseCaseProvider);
      for (final (weight, height) in <(double?, double?)>[(0.9, null), (500.1, null), (null, 29.9), (null, 250.1)]) {
        expectFailure<ValidationFailure>(await update.execute(userId: user, weightKg: weight, heightCm: height));
      }
      for (final (weight, height) in [(1.0, 30.0), (500.0, 250.0)]) {
        expect((await update.execute(userId: user, weightKg: weight, heightCm: height)).isSuccess, isTrue);
      }
    });

    test('an empty import writes nothing', () async {
      final r = await c.read(importCareContactsUseCaseProvider).execute(userId: user, contacts: const []);
      expect(r.value, isEmpty);
      expect(await c.read(profileDataSourceProvider).getProfile(user), isNull);
    });

    test('an import of only blank names writes nothing', () async {
      final r = await c.read(importCareContactsUseCaseProvider).execute(
        userId: user,
        contacts: [ImportedContact(id: '1', name: ' ', phones: const [])],
      );
      expect(r.value, isEmpty);
    });
  });

  group('limits', () {
    test('allergies and providers stop at their caps', () async {
      final allergy = c.read(addAllergyUseCaseProvider);
      for (var i = 0; i < AddAllergyUseCase.maxAllergies; i++) {
        await allergy.execute(userId: user, name: 'a$i', severity: 'mild');
      }
      expectFailure<ValidationFailure>(await allergy.execute(userId: user, name: 'over', severity: 'mild'));

      final care = c.read(addCareProviderUseCaseProvider);
      for (var i = 0; i < AddCareProviderUseCase.maxProviders; i++) {
        await care.execute(userId: user, type: CareProviderType.other, name: 'p$i');
      }
      expectFailure<ValidationFailure>(await care.execute(userId: user, type: CareProviderType.other, name: 'over'));
      final imported = await c.read(importCareContactsUseCaseProvider).execute(
        userId: user,
        contacts: [
          ImportedContact(id: '1', name: 'Test', phones: const ['0000009']),
        ],
      );
      expect(imported.value, isEmpty);
    });

    test('a fourth emergency contact is refused', () async {
      final add = c.read(addEmergencyContactUseCaseProvider);
      for (var i = 0; i < AddEmergencyContactUseCase.maxContacts; i++) {
        await add.execute(userId: user, name: 'Test $i', phone: '$i');
      }
      expectFailure<ValidationFailure>(await add.execute(userId: user, name: 'over', phone: '9'));
    });
  });

  group('a profile that does not exist is not created', () {
    test('every member-scoped use case says not found', () async {
      <AppResult<Object?>>[
        await c
            .read(addAllergyUseCaseProvider)
            .execute(userId: user, profileId: otherProfile, name: 'a', severity: 'mild'),
        await c.read(addChronicConditionUseCaseProvider).execute(userId: user, profileId: otherProfile, name: 'a'),
        await c
            .read(addEmergencyContactUseCaseProvider)
            .execute(userId: user, profileId: otherProfile, name: 'a', phone: '0'),
        await c.read(updateHealthProfileUseCaseProvider).execute(userId: user, profileId: otherProfile, weightKg: 70),
        await c
            .read(removeAllergyUseCaseProvider)
            .execute(userId: user, profileId: otherProfile, allergyId: const AllergyId.value('a')),
        await c
            .read(removeChronicConditionUseCaseProvider)
            .execute(userId: user, profileId: otherProfile, conditionId: const ChronicConditionId.value('a')),
        await c
            .read(removeEmergencyContactUseCaseProvider)
            .execute(userId: user, profileId: otherProfile, contactId: const EmergencyContactId.value('a')),
        await c.read(saveMedicalSummaryUseCaseProvider).execute(
          userId: user,
          profileId: otherProfile,
          bloodType: null,
          allergies: const [],
          conditions: const [],
        ),
      ].forEach(expectFailure<NotFoundFailure>);
    });

    test('removing an unknown emergency contact says not found', () async {
      await c.read(updateHealthProfileUseCaseProvider).execute(userId: user, weightKg: 70);
      expectFailure<NotFoundFailure>(
        await c
            .read(removeEmergencyContactUseCaseProvider)
            .execute(userId: user, contactId: const EmergencyContactId.value('nope')),
      );
    });
  });

  group('removing', () {
    test('a condition, an allergy, a contact and a provider', () async {
      await c.read(addChronicConditionUseCaseProvider).execute(userId: user, name: 'Testosis');
      await c.read(addAllergyUseCaseProvider).execute(userId: user, name: 'Testant', severity: 'mild');
      await c.read(addEmergencyContactUseCaseProvider).execute(userId: user, name: 'Test', phone: '0');
      final added = await c
          .read(addCareProviderUseCaseProvider)
          .execute(userId: user, type: CareProviderType.lab, name: 'Test Lab');
      final before = await self();

      await c
          .read(removeChronicConditionUseCaseProvider)
          .execute(userId: user, conditionId: before.conditions.single.id);
      await c.read(removeAllergyUseCaseProvider).execute(userId: user, allergyId: before.allergies.single.id);
      await c
          .read(removeEmergencyContactUseCaseProvider)
          .execute(userId: user, contactId: before.emergencyContacts.single.id);
      expect(
        (await c.read(removeCareProviderUseCaseProvider).execute(userId: user, providerId: added.value.id)).isSuccess,
        isTrue,
      );

      final after = await self();
      expect([after.conditions, after.allergies, after.emergencyContacts], everyElement(isEmpty));
      expect(await c.read(careProvidersDataSourceProvider).findAll(scope: after.id), isEmpty);
    });
  });

  group('storage failures come back as StorageFailure, never thrown', () {
    late MockProfiles profiles;
    final bus = EventBus();

    setUp(() {
      profiles = MockProfiles();
      when(() => profiles.resolveProfile(any(), profileId: any(named: 'profileId'))).thenThrow(StateError('boom'));
      when(() => profiles.getProfile(any())).thenThrow(StateError('boom'));
    });

    test('every use case', () async {
      final allergies = MockAllergies();
      final conditions = MockConditions();
      final providers = MockProviders();
      when(() => providers.delete(any())).thenThrow(StateError('boom'));
      when(() => providers.put(any(), any(), scope: any(named: 'scope'))).thenThrow(StateError('boom'));

      final results = <AppResult<Object?>>[
        await AddAllergyUseCase(dao: profiles, allergies: allergies, eventBus: bus)
            .execute(userId: user, name: 'a', severity: 'mild'),
        await AddChronicConditionUseCase(dao: profiles, conditions: conditions, eventBus: bus)
            .execute(userId: user, name: 'a'),
        await AddEmergencyContactUseCase(dao: profiles, contacts: MockContacts(), eventBus: bus)
            .execute(userId: user, name: 'a', phone: '0'),
        await AddCareProviderUseCase(dao: profiles, providers: providers, eventBus: bus)
            .execute(userId: user, type: CareProviderType.other, name: 'a'),
        await ImportCareContactsUseCase(dao: profiles, providers: providers, eventBus: bus)
            .execute(userId: user, contacts: [ImportedContact(id: '1', name: 'a', phones: const [])]),
        await RemoveAllergyUseCase(dao: profiles, allergies: allergies, eventBus: bus)
            .execute(userId: user, allergyId: const AllergyId.value('a')),
        await RemoveChronicConditionUseCase(dao: profiles, conditions: conditions, eventBus: bus)
            .execute(userId: user, conditionId: const ChronicConditionId.value('a')),
        await RemoveEmergencyContactUseCase(dao: profiles, contacts: MockContacts(), eventBus: bus)
            .execute(userId: user, contactId: const EmergencyContactId.value('a')),
        await RemoveCareProviderUseCase(providers: providers, eventBus: bus)
            .execute(userId: user, providerId: const CareProviderId.value('a')),
        await UpdateCareProviderUseCase(providers: providers, eventBus: bus)
            .execute(userId: user, provider: provider(), type: CareProviderType.other, name: 'a'),
        await UpdateHealthProfileUseCase(dao: profiles, eventBus: bus).execute(userId: user, weightKg: 70),
        await c.read(saveMedicalSummaryUseCaseProvider).execute(
          userId: user,
          bloodType: null,
          allergies: [long],
          conditions: const [],
        ),
      ];

      results.take(results.length - 1).forEach(expectFailure<StorageFailure>);
      // The summary passes a refused child through.
      expectFailure<ValidationFailure>(results.last);
    });

    test('an allergy whose re-read finds nothing still returns it', () async {
      final allergies = MockAllergies();
      final reads = <HealthProfile?>[emptyProfile(), null];
      when(() => profiles.resolveProfile(any(), profileId: any(named: 'profileId')))
          .thenAnswer((_) async => reads.removeAt(0));
      when(() => allergies.put(any(), any(), scope: any(named: 'scope'))).thenAnswer((_) async {});

      final r = await AddAllergyUseCase(dao: profiles, allergies: allergies, eventBus: bus)
          .execute(userId: user, name: 'Testant', severity: 'severe');

      expect(r.value.allergies.single.severity, 'severe');
    });

    test('the summary reports a read failure and each failed step', () async {
      SaveMedicalSummaryUseCase summary(HealthProfilesDataSource dao) => SaveMedicalSummaryUseCase(
            dao: dao,
            update: UpdateHealthProfileUseCase(dao: profiles, eventBus: bus),
            addAllergy: AddAllergyUseCase(dao: profiles, allergies: MockAllergies(), eventBus: bus),
            removeAllergy: RemoveAllergyUseCase(dao: profiles, allergies: MockAllergies(), eventBus: bus),
            addCondition: AddChronicConditionUseCase(dao: profiles, conditions: MockConditions(), eventBus: bus),
            removeCondition: RemoveChronicConditionUseCase(dao: profiles, conditions: MockConditions(), eventBus: bus),
          );
      Future<AppResult<void>> run(
        HealthProfilesDataSource dao, {
        BloodType? blood,
        List<String> allergies = const [],
        List<String> conditions = const [],
      }) =>
          summary(dao).execute(userId: user, bloodType: blood, allergies: allergies, conditions: conditions);

      expectFailure<StorageFailure>(await run(profiles));

      HealthProfile holding({bool allergy = false, bool condition = false}) => emptyProfile().copyWith(
            allergies: [
              if (allergy)
                Allergy(
                  id: const AllergyId.value('a'),
                  healthProfileId: emptyProfile().id,
                  name: 'old',
                  severity: 'mild',
                  isControlledSubstance: false,
                  createdAt: DateTime.utc(2026),
                ),
            ],
            conditions: [
              if (condition)
                ChronicCondition(
                  id: const ChronicConditionId.value('c'),
                  healthProfileId: emptyProfile().id,
                  name: 'old',
                  createdAt: DateTime.utc(2026),
                ),
            ],
          );
      MockProfiles reading(HealthProfile p) {
        final dao = MockProfiles();
        when(() => dao.resolveProfile(any(), profileId: any(named: 'profileId'))).thenAnswer((_) async => p);
        return dao;
      }

      expectFailure<StorageFailure>(await run(reading(holding()), blood: BloodType.aNegative));
      expectFailure<StorageFailure>(await run(reading(holding(allergy: true))));
      expectFailure<StorageFailure>(await run(reading(holding()), allergies: ['new']));
      expectFailure<StorageFailure>(await run(reading(holding(condition: true))));
      expectFailure<StorageFailure>(await run(reading(holding()), conditions: ['new']));
    });
  });
}
