import 'dart:io';
import 'dart:isolate';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('backup_run_lock');
    file = File('${dir.path}/run.lock');
  });
  tearDown(() => dir.delete(recursive: true));

  void ageLock() => file.setLastModifiedSync(DateTime.now().subtract(const Duration(minutes: 10)));

  test('another isolate of the same process cannot take a held lock', () async {
    final path = file.path;
    final lock = BackupRunLock(file);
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

  test('waiting for a lock gets it once it is let go', () async {
    final holder = BackupRunLock(file);
    await holder.tryAcquire();
    final waiting = BackupRunLock(file).acquire(every: const Duration(milliseconds: 5));
    await holder.release();
    expect(await waiting, isTrue);
  });

  test('waiting for a lock ends when patience does', () async {
    await BackupRunLock(file).tryAcquire();
    final got = BackupRunLock(file).acquire(
      patience: const Duration(milliseconds: 20),
      every: const Duration(milliseconds: 5),
    );
    expect(await got, isFalse);
  });

  test('a holder whose stale lock was taken over does not delete the new holder', () async {
    final a = BackupRunLock(file);
    expect(await a.tryAcquire(), isTrue);
    ageLock();
    final b = BackupRunLock(file);
    expect(await b.tryAcquire(), isTrue);
    final bToken = file.readAsStringSync();

    expect(await a.stillHeld(), isFalse);
    await a.release();

    expect(file.existsSync(), isTrue);
    expect(file.readAsStringSync(), bToken);
    expect(await b.stillHeld(), isTrue);
    await b.release();
    expect(file.existsSync(), isFalse);
  });

  test('a lock refreshed between the staleness check and the take-over is put back, and the contender backs off',
      () async {
    final a = BackupRunLock(file);
    expect(await a.tryAcquire(), isTrue);
    ageLock();
    final b = BackupRunLock(file)
      // A's heartbeat lands after B decided the lock was stale.
      ..beforeTakeover = () async => file.setLastModifiedSync(DateTime.now());

    expect(await b.tryAcquire(), isFalse);
    expect(await a.stillHeld(), isTrue);
    expect(dir.listSync().map((e) => e.path), [file.path], reason: 'no stray aside file');
    await a.release();
  });

  test('of two contenders for a stale lock only one wins', () async {
    file.createSync();
    ageLock();
    final a = BackupRunLock(file);
    final b = BackupRunLock(file);
    final got = await Future.wait([a.tryAcquire(), b.tryAcquire()]);
    expect(got.where((g) => g), hasLength(1));
    expect(await a.stillHeld() != await b.stillHeld(), isTrue);
    await a.release();
    await b.release();
  });
}
