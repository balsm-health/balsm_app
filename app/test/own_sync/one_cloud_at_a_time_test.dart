import 'package:app/balsm_app/own_sync/own_sync_choices.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// The medical profile, with personal details and settings, syncs to one of
/// the patient's clouds at a time. Invented data only.
void main() {
  late MemorySyncStore inDrive;
  late MemorySyncStore inICloud;
  late SyncPhone a;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var time = DateTime.utc(2026, 5);
    DateTime now() => time = time.add(const Duration(milliseconds: 10));
    inDrive = MemorySyncStore(now: now);
    inICloud = MemorySyncStore(now: now, account: 'apple');
    a = await SyncPhone.create(inDrive, icloud: inICloud);
    await a.turnOn();
    await a.controller.turnOn(icloud, password: 'invented-password');
  });

  List<SyncSelection> places(SyncPhone phone, SyncKind kind) =>
      [drive, icloud].map((c) => OwnSyncChoices(phone.sync).inCloud(c, kind)).toList();
  const on = SyncSelection.on;
  const off = SyncSelection.off;

  test('it goes to the cloud that is chosen', () async {
    await a.controller.choose({drive: true}, [SyncKind.medical]);
    expect(places(a, SyncKind.medical), [on, off]);
  });

  test('another cloud takes it over', () async {
    await a.controller.choose({drive: true}, [SyncKind.medical]);
    await a.controller.choose({icloud: true}, [SyncKind.medical]);
    expect(places(a, SyncKind.medical), [off, on]);
  });

  test('chosen for both, it goes to one', () async {
    await a.controller.choose({drive: true, icloud: true}, [SyncKind.medical, SyncKind.care]);
    expect(places(a, SyncKind.medical).where((s) => s == on), hasLength(1));
  });

  test('what is chosen with it goes to both', () async {
    await a.controller.choose({drive: true, icloud: true}, [SyncKind.medical, SyncKind.care]);
    expect(places(a, SyncKind.care), [on, on]);
  });

  test('"Sync all" to a second cloud leaves it where it is', () async {
    await a.controller.choose({icloud: true}, [SyncKind.medical]);
    await a.controller.choose({drive: true}, [SyncKind.medical, SyncKind.care]);
    expect(places(a, SyncKind.medical), [off, on]);
  });

  test('it can be turned off', () async {
    await a.controller.choose({drive: true}, [SyncKind.medical]);
    await a.controller.choose({drive: false}, [SyncKind.medical]);
    expect(places(a, SyncKind.medical), [off, off]);
  });

  test('two devices that each chose another cloud end in the one chosen last', () async {
    final android = await SyncPhone.create(inDrive, name: 'c');
    await android.joinWith();
    await a.controller.choose({icloud: true}, [SyncKind.medical]);
    // Android has no iCloud, and cannot see that it is there already.
    await android.controller.choose({drive: true}, [SyncKind.medical]);
    await a.controller.syncNow();
    expect(places(a, SyncKind.medical), [on, off]);
  });

  test("one person's own choice is in one cloud as well", () async {
    await a.controller.choose({drive: true}, [SyncKind.medical]);
    await a.controller.choose({icloud: true}, [SyncKind.medical], profiles: {SyncPolicy.selfProfile});
    final self = OwnSyncChoices(a.sync, profiles: const {SyncPolicy.selfProfile});
    expect([drive, icloud].map((c) => self.inCloud(c, SyncKind.medical)), [off, on]);
  });
}
