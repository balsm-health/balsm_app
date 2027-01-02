import 'dart:typed_data';

import 'package:app/balsm_app/flags.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// Files that no record uses any more, as the app looks for them.
void main() {
  late DateTime now;
  late SyncPhone phone;

  setUp(() async {
    now = DateTime.utc(2020, 6);
    phone = await SyncPhone.create(MemorySyncStore(now: () => now));
    await phone.files.save('left.pdf', Uint8List.fromList([1]));
  });

  Future<void> onDay(int day) {
    now = DateTime.utc(2020, 6).add(Duration(days: day));
    return phone.controller.tidyFiles();
  }

  Future<List<String>> files() async => (await phone.files.listAll()).map((f) => f.fileName).toList();

  test('one is deleted after the waiting time, with sync never turned on', () async {
    await Future.forEach([0, 1, 2, 3, 30], onDay);
    expect(await files(), isEmpty);
  });

  test('is not looked for twice on one day', () async {
    await onDay(0);
    await phone.sql('DELETE FROM own_sync_left_file');
    await onDay(0);
    expect(await phone.count('own_sync_left_file'), 0);
  });

  test('is not looked for while a restore is unsettled', () async {
    phone.isRestoring = true;
    await onDay(0);
    expect(await phone.count('own_sync_left_file'), 0);
  });

  test('is looked for the next time when a restore was in the way', () async {
    phone.isRestoring = true;
    await onDay(0);
    phone.isRestoring = false;
    await onDay(0);
    expect(await phone.count('own_sync_left_file'), 1);
  });

  test('is not looked for with the flag off', () async {
    await phone.flags.setOverride(AppFlags.ownCloudSync, false);
    await onDay(0);
    expect(await phone.count('own_sync_left_file'), 0);
  });
}
