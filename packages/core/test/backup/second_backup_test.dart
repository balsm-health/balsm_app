import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

// The fake throws what a store throws.
// ignore_for_file: only_throw_errors

class _Engine implements BackupEngine {
  final runs = <Set<String>>[];
  final next = <Object>[];
  final passwords = <String?>[];
  final deleted = <String>[];
  int storedDeletes = 0;
  bool? isTakenOverDeleted;
  final keptHistory = <bool>[];
  Future<void> Function()? onRun;
  @override
  Future<bool> revokeRecoveryKey() async => isRevokeWritten;
  bool isRevokeWritten = true;
  final keysChanged = <bool>[];

  @override
  Future<BackupRunResult> run({
    required bool passwordRequired,
    Set<String> purgeAccounts = const {},
    bool takeOver = false,
    bool beforeRestore = false,
    int? keepGeneration,
    bool keepHistory = false,
    bool isSecond = false,
    bool keysChanged = false,
    String? account,
    Future<Set<String>> Function()? otherAccounts,
  }) async {
    runs.add(purgeAccounts);
    keptHistory.add(keepHistory);
    this.keysChanged.add(keysChanged);
    await onRun?.call();
    return switch (next.isEmpty ? _done : next.removeAt(0)) {
      final BackupRunResult r => r,
      final e => throw e,
    };
  }

  @override
  Future<String?> backupId() async => 'b1';
  @override
  Future<bool> checkPassword(String password) async => password == 'right';
  @override
  Future<void> removePassword(String current) async =>
      await checkPassword(current) ? passwords.add('removed') : throw const BackupDecryptException('wrong');
  @override
  Future<void> setPassword(String? password) async => next.isEmpty ? passwords.add(password) : throw next.removeAt(0);
  @override
  Future<void> deleteCopy(String backupId, {required bool forgetKey, bool evenIfTakenOver = false}) async =>
      next.isEmpty ? deleted.add('$backupId $forgetKey') : throw next.removeAt(0);
  @override
  Future<bool> deleteStoredBackup({bool evenIfTakenOver = false}) async {
    storedDeletes++;
    isTakenOverDeleted = evenIfTakenOver;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _done = BackupCompleted(DateTime(2026, 12, 28), 1000, 1, backupId: 'b1');
const _down = SocketException('down');

/// "Also back up here": the same backup in a second cloud.
void main() {
  late _Engine icloud;
  late _Engine drive;
  late BackupSettings settings;
  late SyncStatusNotifier status;
  late SyncStatusNotifier second;
  late FakeSecureStorage local;
  late BackupService service;
  late bool isRestorePending;

  const both = BackupSettings(enabled: true, target: BackupTarget.icloud, second: BackupTarget.drive);

  Future<bool> isOwed() async => await local.readToken(BackupService.owedStorageKey) == '1';

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    icloud = _Engine();
    drive = _Engine();
    settings = both;
    isRestorePending = false;
    status = SyncStatusNotifier();
    second = SyncStatusNotifier();
    local = FakeSecureStorage();
    service = BackupService(
      bus: EventBus(),
      engineFor: (t) => t == BackupTarget.icloud ? icloud : drive,
      status: status,
      secondStatus: second,
      analytics: const NoopAnalyticsLogger(),
      settings: () async => settings,
      onWifi: () async => true,
      onMobileData: () async => false,
      local: local,
      localOwners: () async => {'u1', 'u2'},
      hasCloudCopy: () async => true,
      restorePending: () async => isRestorePending,
      onlineStream: const Stream.empty(),
      keySyncs: () async => true,
    );
  });

  tearDown(() {
    service.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  test('a run writes to both', () async {
    await service.flush(manual: true);
    expect((icloud.runs.length, drive.runs.length), (1, 1));
  });

  test('without a second cloud only one is written', () async {
    settings = const BackupSettings(enabled: true, target: BackupTarget.icloud);
    await service.flush(manual: true);
    expect(drive.runs, isEmpty);
  });

  test('when the first cloud fails the second is still written', () async {
    icloud.next.add(const BackupStoreQuotaException());
    await service.flush(manual: true);
    expect(second.current.state, SyncState.synced);
  });

  test('trouble in the second cloud says nothing about the first', () async {
    drive.next.add(const BackupStoreQuotaException());
    await service.flush(manual: true);
    expect((status.current.state, second.current.state), (SyncState.synced, SyncState.quotaFull));
  });

  test('no connection to the second: tried again later', () async {
    drive.next.add(_down);
    await service.flush(manual: true);
    expect(await isOwed(), isTrue);
  });

  test('a full second cloud is not tried again by itself', () async {
    drive.next.add(const BackupStoreQuotaException());
    await service.flush(manual: true);
    expect(await isOwed(), isFalse);
  });

  test('the first being owed is not forgotten when the second goes through', () async {
    icloud.next.add(_down);
    await service.flush(manual: true);
    expect(await isOwed(), isTrue);
  });

  test("the second's last backup outlives a failed run", () async {
    await service.flush(manual: true);
    drive.next.add(const BackupStoreQuotaException());
    await service.flush(manual: true);
    expect((second.current.lastSyncedAt, await service.secondBackupBytes()), (DateTime(2026, 12, 28), 1000));
  });

  test('its status is shown again after a restart', () async {
    drive.next.add(const BackupStoreQuotaException());
    await service.flush(manual: true);
    second.current = const SyncStatus();
    await service.hydrateStatus();
    expect(second.current.state, SyncState.quotaFull);
  });

  group('a deleted account', () {
    test('is left out of both', () async {
      await service.onAccountDeleted('u2');
      await service.flush(manual: true);
      expect([
        icloud.runs.last,
        drive.runs.last,
      ], [
        {'u2'},
        {'u2'},
      ]);
    });

    test('stays owed until it is out of both', () async {
      drive.next.addAll([_down, _down, _down]);
      await service.onAccountDeleted('u2');
      await service.flush(manual: true);
      expect(await local.readToken('balsm.backup.pending_purge'), contains('"erased":[]'));
    });

    test('is confirmed once it is', () async {
      await service.onAccountDeleted('u2');
      await service.flush(manual: true);
      expect(await local.readToken('balsm.backup.pending_purge'), contains('"erased":["u2"]'));
    });
  });

  group('stopping the second', () {
    test('deletes that copy and keeps the key', () async {
      await service.flush(manual: true);
      await service.stopSecond(() async {});
      expect([
        drive.deleted,
        icloud.deleted,
      ], [
        ['b1 false'],
        isEmpty,
      ]);
    });

    test('is not saved when the copy could not be deleted', () async {
      await service.flush(manual: true);
      drive.next.add(_down);
      var isSaved = false;
      await expectLater(service.stopSecond(() async => isSaved = true), throwsA(isA<SocketException>()));
      expect(isSaved, isFalse);
    });

    test("leaves another phone's copy alone", () async {
      await service.flush(manual: true);
      drive.next.add(BackupOwnedElsewhere('iPhone', DateTime(2026, 12)));
      await service.flush(manual: true);
      await service.stopSecond(() async {});
      expect(drive.deleted, isEmpty);
    });
  });

  group('the second becoming the only one', () {
    Future<void> promote() =>
        service.promoteSecond(() async => settings = const BackupSettings(enabled: true, target: BackupTarget.drive));

    test('keeps the date of its own last backup', () async {
      await service.flush(manual: true);
      await promote();
      expect((status.current.state, status.current.lastSyncedAt), (SyncState.synced, DateTime(2026, 12, 28)));
    });

    test('never says it is backed up when it was not', () async {
      drive.next.addAll([const BackupStoreQuotaException(), _down, _down]);
      await service.flush(manual: true);
      await promote();
      expect(status.current.lastSyncedAt, isNull);
    });
  });

  group('a copy an older phone left in the second cloud', () {
    setUp(() async {
      drive.next.add(BackupOwnedElsewhere('iPhone', DateTime(2026, 12)));
      await service.flush(manual: true);
    });

    test('is not touched without asking', () => expect(drive.storedDeletes, 0));

    test('is deleted once agreed, though another device made it', () async {
      await service.replaceSecond();
      expect(drive.isTakenOverDeleted, isTrue);
    });

    test('is replaced once agreed', () async {
      await service.replaceSecond();
      expect((drive.storedDeletes, second.current.state), (1, SyncState.synced));
    });

    test('is not deleted while the first has no whole backup', () async {
      status.set(SyncState.error);
      await service.replaceSecond();
      expect(drive.storedDeletes, 0);
    });
  });

  group('removing the password', () {
    setUp(() => service.flush(manual: true));

    test('removes it from the main copy and writes the second one again', () async {
      await service.removePassword('right');
      expect([
        icloud.passwords,
        drive.keysChanged,
      ], [
        ['removed'],
        [false, true],
      ]);
    });

    test('goes through when the second cannot be reached', () async {
      drive.next.add(_down);
      await service.removePassword('right');
      expect(icloud.passwords, ['removed']);
    });

    test('says that the old one still opens the second copy then', () async {
      drive.next.add(_down);
      await service.removePassword('right');
      expect(await service.keysOwed(), isTrue);
    });

    test('says nothing is left to do once the second copy is written', () async {
      await service.removePassword('right');
      expect(await service.keysOwed(), isFalse);
    });

    test('changes nothing with a wrong one', () async {
      await expectLater(service.removePassword('wrong'), throwsA(isA<BackupDecryptException>()));
      expect(icloud.passwords, isEmpty);
    });
  });

  group('found in review:', () {
    const recovery = BackupEngine.recoveryKeyStorageKey;

    test('a new password is set although the second cloud cannot be reached', () async {
      await service.flush(manual: true);
      drive.next.add(_down);
      await service.setPassword('new');
      expect(icloud.passwords, ['new']);
    });

    test('and is owed to the second copy then', () async {
      await service.flush(manual: true);
      drive.next.addAll(List.filled(4, const BackupStoreQuotaException()));
      await service.setPassword('new');
      expect((await isOwed(), await service.keysOwed()), (true, true));
    });

    test('and reaches it at the next chance, whatever the frequency', () async {
      settings = const BackupSettings(
        enabled: true,
        target: BackupTarget.icloud,
        second: BackupTarget.drive,
        frequency: BackupFrequency.manual,
      );
      await service.flush(manual: true);
      drive.next.add(_down);
      await service.setPassword('new');
      await service.runIfOwed();
      expect(await service.keysOwed(), isFalse);
    });

    test('a removed recovery key the main copy did not take is owed', () async {
      icloud.isRevokeWritten = false;
      icloud.next.add(_down);
      await service.revokeRecoveryKey();
      expect((await isOwed(), await service.keysOwed()), (true, true));
    });

    test('and is gone with the next backup', () async {
      icloud.isRevokeWritten = false;
      await service.revokeRecoveryKey();
      expect(await service.keysOwed(), isFalse);
    });

    test('an old main cloud out of reach does not cost the history on every run', () async {
      await service.flush(manual: true);
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive);
      await service.onAccountDeleted('u2');
      icloud.next.addAll(List.filled(8, _down));
      await service.flush(manual: true);
      await service.flush(manual: true);
      expect(drive.keptHistory.last, isTrue);
    });

    group('saving this phone before a replace while an erasure is owed', () {
      setUp(() async {
        await service.flush(manual: true);
        icloud.next.addAll(List.filled(8, _down));
        await service.onAccountDeleted('u2');
        await service.flush(manual: true);
        icloud.next.clear();
        drive.deleted.clear();
        await service.saveBeforeReplace();
      });

      test('leaves the copies of the second cloud alone', () => expect(drive.deleted, isEmpty));

      test('still owes the erasure', () async => expect(await isOwed(), isTrue));
    });

    test('data put back by an incomplete restore is saved before it is replaced', () async {
      await local.writeToken(RestoreEngine.rolledBackStorageKey, '1');
      isRestorePending = true;
      expect(await service.saveBeforeReplace(), isTrue);
    });

    test('nothing is saved while a restore is in the middle', () async {
      isRestorePending = true;
      expect(await service.saveBeforeReplace(), isFalse);
    });

    test('a removed recovery key is owed to a full second cloud', () async {
      await service.flush(manual: true);
      drive.next.addAll(List.filled(4, const BackupStoreQuotaException()));
      await service.revokeRecoveryKey();
      await service.flush(manual: true);
      expect(await isOwed(), isTrue);
    });

    test('a full second cloud costs the main one its history once, not on every run', () async {
      await service.flush(manual: true);
      drive.next.addAll(List.filled(8, const BackupStoreQuotaException()));
      await service.onAccountDeleted('u2');
      await service.flush(manual: true);
      await service.flush(manual: true);
      expect(icloud.keptHistory.last, isTrue);
    });

    test("another phone's copy there does not make this one forget its recovery key", () async {
      await local.writeToken(recovery, 'mine');
      drive
        ..next.add(BackupOwnedElsewhere('iPhone', DateTime(2026, 12)))
        ..onRun = () => local.deleteToken(recovery);
      await service.flush(manual: true);
      expect(await local.readToken(recovery), 'mine');
    });

    test("another phone's copy is not taken for this phone's", () async {
      drive.next.add(BackupOwnedElsewhere('iPhone', DateTime(2026, 12)));
      await service.flush(manual: true);
      expect(await local.readToken('balsm.backup.copies'), isNot(contains('drive')));
    });

    test('what a first run cut short left behind is deleted on stopping', () async {
      drive.next.add(const BackupStoreQuotaException());
      await service.flush(manual: true);
      await service.stopSecond(() async {});
      expect(drive.deleted, ['b1 false']);
    });

    test('after moving, a new second backup does not start with an old date', () async {
      await service.flush(manual: true);
      await service.switchTarget(BackupTarget.drive, deleteOld: false);
      settings = const BackupSettings(enabled: true, target: BackupTarget.drive, second: BackupTarget.icloud);
      icloud.next.add(const BackupStoreQuotaException());
      await service.flush(manual: true);
      expect(second.current.lastSyncedAt, isNull);
    });
  });
}
