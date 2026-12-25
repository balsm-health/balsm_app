import 'dart:io';

import 'package:app/balsm_app/backup/backup_wiring.dart' show AppDatabaseHandle;
import 'package:core/core.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late void Function(String) savedPrint;
  final printed = <String>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('db_handle');
    savedPrint = driftRuntimeOptions.debugPrint;
    printed.clear();
    driftRuntimeOptions.debugPrint = printed.add;
  });
  tearDown(() {
    driftRuntimeOptions.debugPrint = savedPrint;
    dir.deleteSync(recursive: true);
  });

  Future<AppDatabase> open() async => AppDatabase(NativeDatabase(File('${dir.path}/app.db')));

  test('closeForRestore closes the old connection before a new one exists', () async {
    final handle = AppDatabaseHandle(await open(), open: open);
    final old = handle.current;
    await old.customSelect('SELECT 1').get();

    await handle.closeForRestore();

    expect(printed.where((l) => l.contains('multiple times')), isEmpty);
    expect(identical(handle.current, old), isFalse);
    await expectLater(old.customSelect('SELECT 1').get(), throwsA(anything));
    final row = await handle.current.customSelect('SELECT 1 AS one').getSingle();
    expect(row.read<int>('one'), 1);
    await handle.current.close();
  });
}
