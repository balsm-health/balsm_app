import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prescriptions/prescriptions.dart';

/// The data source and use case as the app wires them. Synthetic data only.
void main() {
  late AppDatabase db;
  late HealthProfileId self;
  late ProviderContainer container;
  const user = UserId.value('u-1');
  const a = PrescriptionId.value('a');
  const b = PrescriptionId.value('b');

  Prescription rx(PrescriptionId id, {String? source = 'self', DateTime? issued}) => Prescription(
        id: id,
        userId: user,
        clinician: 'Test clinician',
        source: source,
        issuedAt: issued ?? DateTime.utc(2026),
        createdAt: DateTime.utc(2026),
      );

  ProviderContainer make(HealthProfileId? profile) {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentProfileIdProvider.overrideWithValue(profile),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  PrescriptionsDataSource ds() => container.read(prescriptionsDataSourceProvider);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    self = await db.ensureSelfHealthProfile(user);
    container = make(self);
  });
  tearDown(() => db.close());

  test('bulk writes, then reads by key', () async {
    await ds().putBulk({a: rx(a), b: rx(b)});
    expect((await ds().findMany([a, const PrescriptionId.value('none'), b])).map((r) => r.id), [a, b]);
    expect(await ds().exists(a), isTrue);
    expect(await ds().exists(const PrescriptionId.value('none')), isFalse);
  });

  test('deleteMany, clear and clearAll remove rows', () async {
    await ds().putBulk({a: rx(a), b: rx(b)});
    await ds().deleteMany([a]);
    expect((await ds().findAll()).map((r) => r.id), [b]);
    await ds().clear();
    expect(await ds().findAll(), isEmpty);
    await ds().put(a, rx(a));
    await ds().clearAll();
    expect(await ds().findAll(), isEmpty);
  });

  test('watchers follow writes and deletes', () async {
    final all = <List<PrescriptionId>>[];
    final one = <PrescriptionId?>[];
    final subAll = ds().watchAll().listen((rows) => all.add([...rows.map((r) => r.id)]));
    final subOne = ds().watch(a).listen((r) => one.add(r?.id));
    await pumpEventQueue();
    await ds().put(a, rx(a));
    await pumpEventQueue();
    await ds().delete(a);
    await pumpEventQueue();
    expect(all, [
      isEmpty,
      [a],
      isEmpty,
    ]);
    expect(one, [null, a, null]);
    await subAll.cancel();
    await subOne.cancel();
  });

  test('signed out: nothing to read or watch, clear does nothing', () async {
    await ds().put(a, rx(a));
    final signedOut = make(null).read(prescriptionsDataSourceProvider);
    expect(await signedOut.find(a), isNull);
    expect(await signedOut.watch(a).first, isNull);
    expect(await signedOut.watchAll().first, isEmpty);
    await signedOut.clear();
    expect(await ds().findAll(), hasLength(1));
  });

  test('the list provider shows the active profile, newest first', () async {
    await ds().putBulk({a: rx(a), b: rx(b, issued: DateTime.utc(2026, 2))});
    container.listen(prescriptionListProvider, (_, __) {});
    final rows = await container.read(prescriptionListProvider.future);
    expect(rows.map((r) => r.id), [b, a]);
  });

  test('the list provider is empty when signed out', () async {
    final signedOut = make(null)..listen(prescriptionListProvider, (_, __) {});
    expect(await signedOut.read(prescriptionListProvider.future), isEmpty);
  });

  test('a patient-entered prescription can be deleted', () async {
    await ds().put(a, rx(a));
    await container.read(deletePrescriptionUseCaseProvider)(rx(a));
    expect(await ds().findAll(), isEmpty);
  });

  test('a clinic-issued prescription cannot', () async {
    await ds().put(a, rx(a, source: 'clinic'));
    await expectLater(
      container.read(deletePrescriptionUseCaseProvider)(rx(a, source: 'clinic')),
      throwsA(isA<PrescriptionNotDeletableException>()),
    );
    expect(await ds().findAll(), hasLength(1));
  });
}
