import 'dart:io';

import 'package:app/balsm_app/screens/restore_flow.dart' show reopenAppDatabaseProvider, restoredDataProvider;
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medications/medications.dart';
import 'package:mocktail/mocktail.dart';

class _Files extends Mock implements UserFileStore {}

/// A restore swaps the database under the open screens (row 18 of the
/// cloud-backup device run): the Meds list must show the restored rows
/// without a relaunch. Invented names only.
void main() {
  const me = UserId.value('u-me');
  const other = UserId.value('u-backup');

  late Directory dir;
  late List<AppDatabase> opened;
  late AppDatabase current;
  late ProviderContainer container;

  AppDatabase open(String name) {
    final db = AppDatabase(NativeDatabase(File('${dir.path}/$name.db')));
    opened.add(db);
    return db;
  }

  Medication med(UserId owner) => Medication(
        id: const MedicationId.value('med-restored'),
        userId: owner,
        name: 'Testamol',
        scheduleType: ScheduleType.daily,
        scheduleConfig: const ScheduleConfig(times: ['08:00']),
        startDate: DateTime(2026, 11),
      );

  /// The backup's database file: [owner]'s self profile with one medication.
  Future<void> seedBackup(UserId owner) async {
    final db = open('restored');
    final profile = await db.ensureSelfHealthProfile(owner);
    await DriftMedicationsDataSource(db, () => profile).put(med(owner).id, med(owner));
    await db.close();
  }

  /// What a restore does: the engine closes the database and moves the
  /// backup's file in its place; the flow then invalidates the provider.
  void swap() {
    current = open('restored');
    container.invalidate(appDatabaseProvider);
  }

  /// The Meds screen's list, once the active profile has settled.
  Future<List<String>> names() async {
    await container.read(activeProfileProvider.future);
    await pumpEventQueue();
    return (await container.read(medicationListProvider.future)).map((m) => m.name).toList();
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('restore_refresh');
    opened = [];
    current = open('before');
    final files = _Files();
    when(() => files.mergeOwnerFiles(from: any(named: 'from'), to: any(named: 'to'))).thenAnswer((_) async {});
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWith((ref) => current),
        currentUserIdProvider.overrideWithValue(me),
        userFileStoreProvider.overrideWithValue(files),
        // The app's handle: a fresh connection to the same file.
        reopenAppDatabaseProvider.overrideWithValue(() async => current = open('restored')),
      ],
    )
      // The Meds screen is open throughout.
      ..listen(medicationListProvider, (_, __) {});
  });

  tearDown(() async {
    container.dispose();
    await Future.wait(opened.map((db) => db.close()));
    dir.deleteSync(recursive: true);
  });

  test('a backup of this account: the open list shows its medications', () async {
    await seedBackup(me);
    expect(await names(), isEmpty);

    swap();

    expect(await names(), ['Testamol']);
  });

  test('a backup of another account kept in this one: the open list shows its medications', () async {
    await seedBackup(other);
    expect(await names(), isEmpty);

    swap();
    // "This isn't the account in your backup" waits for the patient; the
    // open screens already read the restored database meanwhile.
    expect(await names(), isEmpty);
    await container.read(restoredDataProvider).keep(from: other.value, to: me.value, intoExisting: true);

    expect(await names(), ['Testamol']);
    // One self profile: the restored one folded into this account's.
    final selves = await current.customSelect(
      'SELECT id FROM health_profile WHERE user_id = ? AND is_self = 1',
      variables: [Variable.withString(me.value)],
    ).get();
    expect(selves, hasLength(1));
  });
}
