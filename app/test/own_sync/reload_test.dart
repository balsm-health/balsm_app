import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:profile/profile.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';
import 'package:vaccinations/vaccinations.dart';

/// Sync writes what another phone sent straight into the tables. An open
/// screen has to show it once it is told. Invented data only.
void main() {
  const user = UserId.value('u-reload');
  const profile = HealthProfileId.value('hp-reload');
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement(
      "INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('hp-reload', 'u-reload', 1, '1')",
    );
    container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(user),
        currentProfileIdProvider.overrideWithValue(profile),
      ],
    );
  });
  tearDown(() {
    container.dispose();
    return db.close();
  });

  <String, (String, Provider<Object>, Stream<Iterable<Object?>> Function(Object source))>{
    'care team': (
      'INSERT INTO care_provider (id, health_profile_id, type, name, created_at) '
          "VALUES ('x', 'hp-reload', 'doctor', 'Invented Clinic', 1577836800000)",
      careProvidersDataSourceProvider,
      (s) => (s as CareProvidersDataSource).watchAll(),
    ),
    'allergies': (
      'INSERT INTO allergy (id, health_profile_id, name, severity, created_at) '
          "VALUES ('x', 'hp-reload', 'Test Pollen', 'mild', '1577836800000')",
      allergiesDataSourceProvider,
      (s) => (s as AllergiesDataSource).watchAll(),
    ),
    'conditions': (
      'INSERT INTO chronic_condition (id, health_profile_id, name, created_at) '
          "VALUES ('x', 'hp-reload', 'Test Condition', '1577836800000')",
      chronicConditionsDataSourceProvider,
      (s) => (s as ChronicConditionsDataSource).watchAll(),
    ),
    'check-ins': (
      "INSERT INTO check_in (id, health_profile_id, recorded_at, mood) VALUES ('x', 'hp-reload', '2020-06-01', 3)",
      checkInsDataSourceProvider,
      (s) => (s as CheckInsDataSource).watchAll(),
    ),
    'check-in photos': (
      'INSERT INTO health_record (id, user_id, health_profile_id, type, title, tags, source, taken_at, created_at) '
          "VALUES ('x', 'u-reload', 'hp-reload', 'report', 'Invented', '[]', 'check-in', '2020-06-01', '2020-06-01')",
      recordsDataSourceProvider,
      (s) => (s as RecordsDataSource).watchAll(),
    ),
    'medicines': (
      'INSERT INTO medications (id, user_id, health_profile_id, name, schedule_type, schedule_config, start_date) '
          "VALUES ('x', 'u-reload', 'hp-reload', 'Inventol', 'daily', '{\"times\":[\"08:00\"]}', '2020-06-01')",
      medicationsDataSourceProvider,
      (s) => (s as MedicationsDataSource).watchAll(),
    ),
    'growth': (
      'INSERT INTO growth_entry (id, health_profile_id, measured_on, weight_kg, created_at) '
          "VALUES ('x', 'hp-reload', '2020-06-01', 12, 1)",
      growthLogDataSourceProvider,
      (s) => (s as GrowthLogDataSource).watchAll(),
    ),
    'family members': (
      'INSERT INTO health_profile (id, user_id, is_self, kind, display_name, updated_at) '
          "VALUES ('x', 'u-reload', 0, 'dependent', 'Test Child', '1')",
      profileDataSourceProvider,
      (s) => (s as HealthProfilesDataSource).watchMembers().map((all) => all.skip(1)),
    ),
  }.forEach((name, source) {
    test('an open list of $name shows what sync wrote', () async {
      final (insert, provider, watch) = source;
      final list = StreamProvider((ref) => watch(ref.watch(provider)));
      container.listen(list, (_, __) {});
      await container.read(list.future);
      await db.customStatement(insert);
      container.read(dataRevisionProvider.notifier).dataChanged();
      expect(await container.read(list.future), hasLength(1));
    });
  });

  <String, Provider<Object>>{
    'emergency contacts': emergencyContactsDataSourceProvider,
    'family groups': memberGroupsDataSourceProvider,
    'vaccinations': vaccinationsDataSourceProvider,
    'pregnancies': pregnanciesDataSourceProvider,
  }.forEach((name, provider) {
    test('the source of $name starts again', () {
      final before = container.read(provider);
      container.read(dataRevisionProvider.notifier).dataChanged();
      expect(container.read(provider), isNot(same(before)));
    });
  });
}
