import 'dart:io';
import 'dart:isolate';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('backup_run_lock'));
  tearDown(() => dir.delete(recursive: true));

  test('another isolate of the same process cannot take a held lock', () async {
    final path = '${dir.path}/run.lock';
    final lock = BackupRunLock(File(path));
    expect(await lock.tryAcquire(), isTrue);

    expect(await Isolate.run(() => BackupRunLock(File(path)).tryAcquire()), isFalse);

    await lock.release();
    final later = await Isolate.run(() async {
      final other = BackupRunLock(File(path));
      final got = await other.tryAcquire();
      await other.release();
      return got;
    });
    expect(later, isTrue);
  });

  test('of two contenders for a stale lock only one wins', () async {
    final file = File('${dir.path}/run.lock')
      ..createSync()
      ..setLastModifiedSync(DateTime.now().subtract(const Duration(minutes: 10)));
    final a = BackupRunLock(file);
    final b = BackupRunLock(file);
    final got = await Future.wait([a.tryAcquire(), b.tryAcquire()]);
    expect(got.where((g) => g), hasLength(1));
    await a.release();
    await b.release();
  });
}
