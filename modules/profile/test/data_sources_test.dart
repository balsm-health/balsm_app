import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:profile/profile.dart';

/// The generic data-source contract of the profile's drift stores. Every row
/// is invented.
void main() {
  const user = UserId.value('u-sources');
  late AppDatabase db;
  late HealthProfileId self;
  HealthProfileId? active;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    self = await db.ensureSelfHealthProfile(user);
    active = self;
  });
  tearDown(() => db.close());

  Allergy allergy(String id) => Allergy(
        id: AllergyId.value(id),
        healthProfileId: self,
        name: id,
        severity: 'mild',
        isControlledSubstance: true,
        createdAt: DateTime.utc(2026),
      );

  ChronicCondition condition(String id, {String? code, int? year}) => ChronicCondition(
        id: ChronicConditionId.value(id),
        healthProfileId: self,
        name: id,
        icd10Code: code,
        onsetYear: year,
        createdAt: DateTime.utc(2026),
      );

  EmergencyContact contact(String id, {String? relation, bool primary = false}) => EmergencyContact(
        id: EmergencyContactId.value(id),
        healthProfileId: self,
        name: id,
        phone: '000',
        relation: relation,
        isPrimary: primary,
        createdAt: DateTime.utc(2026),
      );

  CareProvider provider(String id) => CareProvider(
        id: CareProviderId.value(id),
        healthProfileId: self,
        type: CareProviderType.doctor,
        name: id,
        createdAt: DateTime.utc(2026),
      );

  /// The whole contract, identical for the four profile-scoped stores.
  Future<void> contract<K extends UniqueId, V>({
    required ScopedDataSource<K, V, HealthProfileId> source,
    required (K, V) a,
    required (K, V) b,
    required K missing,
  }) async {
    final watchable = source as WatchableScopedDataSource<K, V, HealthProfileId>;
    await source.putBulk({a.$1: a.$2, b.$1: b.$2});

    expect(await source.findAll(), hasLength(2));
    expect(await source.find(a.$1), isNotNull);
    expect(await source.find(missing), isNull);
    expect(await source.findMany([b.$1]), hasLength(1));
    expect(await source.findMany(<K>[]), isEmpty);
    expect(await source.exists(a.$1), isTrue);
    expect(await source.exists(missing), isFalse);
    expect(await watchable.watch(a.$1).first, isNotNull);
    expect(await watchable.watch(missing).first, isNull);
    expect(await watchable.watchAll().first, hasLength(2));

    active = null;
    expect(await source.findAll(), isEmpty);
    expect(await watchable.watchAll().first, isEmpty);
    await source.clear();
    expect(await source.findAll(scope: self), hasLength(2), reason: 'clear with nobody signed in removes nothing');
    active = self;

    await source.deleteMany([a.$1]);
    expect(await source.findAll(), hasLength(1));
    await source.clear();
    expect(await source.findAll(), isEmpty);
    await source.put(a.$1, a.$2);
    await source.clearAll();
    expect(await source.findAll(), isEmpty);
  }

  Future<void> refusesWithoutProfile<K extends UniqueId, V>(ScopedDataSource<K, V, HealthProfileId> source, K k, V v) {
    active = null;
    return expectLater(source.put(k, v), throwsA(isA<NoActiveProfileException>()));
  }

  test('allergies', () async {
    final source = DriftAllergiesDataSource(db: db, activeProfile: () => active);
    final a = allergy('a');
    final b = allergy('b');
    await contract(source: source, a: (a.id, a), b: (b.id, b), missing: const AllergyId.value('none'));
    await source.put(a.id, a);
    final read = (await source.find(a.id))!;
    expect((read.name, read.severity, read.isControlledSubstance), ('a', 'mild', true));
    await refusesWithoutProfile(source, a.id, a);
  });

  test('chronic conditions keep optional code and year', () async {
    final source = DriftChronicConditionsDataSource(db: db, activeProfile: () => active);
    final a = condition('a', code: 'E11', year: 2001);
    final b = condition('b');
    await contract(source: source, a: (a.id, a), b: (b.id, b), missing: const ChronicConditionId.value('none'));
    await source.putBulk({a.id: a, b.id: b});
    final read = await source.findAll();
    expect(read.map((c) => (c.icd10Code, c.onsetYear)), containsAll([('E11', 2001), (null, null)]));
    await refusesWithoutProfile(source, a.id, a);
  });

  test('emergency contacts list the primary one first', () async {
    final source = DriftEmergencyContactsDataSource(db: db, activeProfile: () => active);
    final a = contact('a');
    final b = contact('b', relation: 'friend', primary: true);
    await contract(source: source, a: (a.id, a), b: (b.id, b), missing: const EmergencyContactId.value('none'));
    await source.putBulk({a.id: a, b.id: b});
    final read = await source.findAll();
    expect(read.map((c) => (c.name, c.relation, c.isPrimary)), [('b', 'friend', true), ('a', null, false)]);
    await refusesWithoutProfile(source, a.id, a);
  });

  test('care providers', () async {
    final source = DriftCareProvidersDataSource(db: db, activeProfile: () => active);
    final a = provider('a');
    final b = provider('b');
    await contract(source: source, a: (a.id, a), b: (b.id, b), missing: const CareProviderId.value('none'));
  });

  test('care provider files are listed and watched', () async {
    final source = DriftCareProvidersDataSource(db: db, activeProfile: () => active);
    final a = provider('a');
    await source.put(a.id, a);
    await source.putFile(a.id, 'vault/one');
    await source.putLink(a.id, 'https://example.test/x');
    const expected = [CareProviderFile.file('vault/one'), CareProviderFile.link('https://example.test/x')];
    expect(await source.findFiles(a.id), expected);
    expect(await source.watchFiles(a.id).first, expected);
  });

  test('health profiles: many, existence, bulk, removal and watching', () async {
    UserId? signedIn = user;
    final source = DriftProfileDataSource(db: db, activeUser: () => signedIn);
    final member = HealthProfile.createMember(
      id: const HealthProfileId.value('hp-m'),
      userId: user,
      kind: ProfileKind.dependent,
      displayName: 'Test Member',
      now: DateTime.utc(2026),
      dateOfBirth: DateTime.utc(2019),
      sex: Sex.female,
    ).value;
    await source.createMember(member);

    expect(await source.findMany([self, member.id, const HealthProfileId.value('none')]), hasLength(2));
    expect(await source.exists(member.id), isTrue);
    expect((await source.watch(member.id).first)!.displayName, 'Test Member');
    expect(await source.watchAll().first, hasLength(2));
    expect(await source.watchMembers().first, hasLength(2));
    await source.putBulk({member.id: member});

    signedIn = null;
    expect(await source.findAll(), isEmpty);
    expect(await source.find(self), isNull);
    expect(await source.exists(self), isFalse);
    expect(await source.watch(self).first, isNull);
    expect(await source.watchAll().first, isEmpty);
    expect(await source.watchMembers().first, isEmpty);
    await source.clear();
    await expectLater(source.delete(self), throwsA(isA<NoActiveUserException>()));
    signedIn = user;

    await source.deleteMany([member.id]);
    expect(await source.findAll(), hasLength(1));
    await source.clear();
    expect(await source.findAll(), isEmpty);
    await db.ensureSelfHealthProfile(user);
    await source.clearAll();
    expect(await source.findAll(), isEmpty);
  });

  test('a member whose id is taken is refused', () async {
    final source = DriftProfileDataSource(db: db, activeUser: () => user);
    final member = HealthProfile.createMember(
      id: self,
      userId: user,
      kind: ProfileKind.dependent,
      displayName: 'Test Member',
      now: DateTime.utc(2026),
      dateOfBirth: DateTime.utc(2019),
      sex: Sex.female,
    ).value;
    await expectLater(source.createMember(member), throwsA(isA<StorageWriteException>()));
  });

  test('the providers are bound to the signed-in account and its profile', () async {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(user),
        currentProfileIdProvider.overrideWithValue(self),
      ],
    );
    addTearDown(c.dispose);
    await c.read(allergiesDataSourceProvider).put(const AllergyId.value('a'), allergy('a'));
    await c.read(chronicConditionsDataSourceProvider).put(const ChronicConditionId.value('c'), condition('c'));
    await c.read(emergencyContactsDataSourceProvider).put(const EmergencyContactId.value('e'), contact('e'));
    await c.read(careProvidersDataSourceProvider).put(const CareProviderId.value('p'), provider('p'));

    final profile = (await c.read(profileDataSourceProvider).getProfile(user))!;
    expect((profile.allergies.length, profile.conditions.length, profile.emergencyContacts.length), (1, 1, 1));
    expect(await c.read(careProvidersDataSourceProvider).findAll(), hasLength(1));
    expect(await c.read(profileDataSourceProvider).findAll(), hasLength(1), reason: 'reads the signed-in account');
    await c.read(careProvidersDataSourceProvider).delete(const CareProviderId.value('p'));
    expect(await c.read(careProvidersDataSourceProvider).findAll(), isEmpty);
    expect(() => c.read(careTeamSyncServiceProvider), throwsA(anything));
    expect(c.read(careTeamSyncStatusProvider), isNotNull);
  });
}
