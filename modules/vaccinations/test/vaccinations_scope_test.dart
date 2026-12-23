import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vaccinations/vaccinations.dart';

/// The rest of the scoped data-source contract and the module's providers.
/// Synthetic ids and vaccine names only.
void main() {
  const user = UserId.value('u-scope');
  const child = HealthProfileId.value('hp-scope-child');
  const a = VaccinationRecordId.value('a');
  const b = VaccinationRecordId.value('b');
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureSelfHealthProfile(user);
    await db.customStatement('INSERT INTO health_profile (id, user_id, is_self, kind, updated_at) '
        "VALUES ('${child.value}', '${user.value}', 0, 'dependent', 0)");
  });
  tearDown(() => db.close());

  VaccinationRecord dose(VaccinationRecordId id) => VaccinationRecord(
        id: id,
        vaccine: 'Test Vaccine',
        doseNumber: 1,
        administeredOn: DateTime.utc(2026),
        createdAt: DateTime.utc(2026),
      );

  DriftVaccinationsDataSource source({HealthProfileId? profile = child}) =>
      DriftVaccinationsDataSource(db: db, activeProfile: () => profile, activeUser: () => user);

  test('bulk write and keyed reads', () async {
    final ds = source();
    await ds.putBulk({a: dose(a), b: dose(b)});

    expect(await ds.exists(a), isTrue);
    expect([
      for (final r in await ds.findMany([b])) r.id,
    ], [
      b,
    ]);
    expect((await ds.watch(a).first)!.id, a);
    await ds.deleteMany(const []);
    expect(await ds.findAll(), hasLength(2));
  });

  test('with no active profile reads are empty and clear is a no-op', () async {
    await source().put(a, dose(a));
    final ds = source(profile: null);

    expect(await ds.find(a), isNull);
    expect(await ds.findAll(), isEmpty);
    expect(await ds.watch(a).first, isNull);
    expect(await ds.watchAll().first, isEmpty);
    await ds.clear();
    expect(await source().exists(a), isTrue);
  });

  test('an undecodable row and a failed write are typed', () async {
    await db.customStatement('INSERT INTO vaccination_record '
        '(id, health_profile_id, vaccine, dose_number, administered_on, created_at) '
        "VALUES ('bad', '${child.value}', 'x', 1, 'not-a-day', 0)");
    await expectLater(source().findAll(), throwsA(isA<StorageDecodeException>()));

    await db.customStatement('DROP TABLE vaccination_record');
    await expectLater(source().put(a, dose(a)), throwsA(isA<StorageWriteException>()));
  });

  test('an edit in a closed profile is a StorageFailure', () async {
    final ds = source();
    await ds.put(a, dose(a));
    await db.customStatement("UPDATE health_profile SET status = 'closed' WHERE id = '${child.value}'");

    final result = await UpdateVaccinationUseCase(ds)(
      id: a,
      vaccine: 'Test Vaccine',
      doseNumber: 2,
      administeredOn: DateTime(2026),
      now: DateTime(2026, 11),
    );
    expect(result.error, isA<StorageFailure>());
  });

  ProviderContainer container({UserId? signedIn = user}) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(signedIn),
        currentProfileIdProvider.overrideWithValue(child),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('signed out, the watched log is empty', () async {
    final c = container(signedIn: null)..listen(vaccinationsProvider(child), (_, __) {});
    expect(await c.read(vaccinationsProvider(child).future), isEmpty);
  });

  test('the use cases write to the log the screen watches', () async {
    final c = container()..listen(vaccinationsProvider(child), (_, __) {});
    final added = await c.read(recordVaccinationUseCaseProvider)(
      vaccine: 'Test Vaccine',
      doseNumber: 1,
      administeredOn: DateTime(2026),
      now: DateTime(2026, 11),
    );
    await c.read(updateVaccinationUseCaseProvider)(
      id: added.value.id,
      vaccine: 'Edited Vaccine',
      doseNumber: 1,
      administeredOn: DateTime(2026),
      now: DateTime(2026, 11),
    );
    await pumpEventQueue();
    expect(c.read(vaccinationsProvider(child)).value!.single.vaccine, 'Edited Vaccine');

    await c.read(deleteVaccinationUseCaseProvider)(added.value.id);
    await pumpEventQueue();
    expect(c.read(vaccinationsProvider(child)).value, isEmpty);
  });
}
