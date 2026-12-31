import 'package:app/balsm_app/auth/go_online_controller.dart';
import 'package:app/balsm_app/backup/backup_wiring.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryKV implements KeyValueDataSource {
  final store = <String, Object?>{};
  @override
  Future<T?> get<T>(String key) async => store[key] as T?;
  @override
  Future<void> put<T>(String key, T value) async => store[key] = value;
  @override
  Future<bool> exists(String key) async => store.containsKey(key);
  @override
  Future<void> delete(String key) async => store.remove(key);
  @override
  Future<void> clear() async => store.clear();
}

void main() {
  late PatientAppPrefs prefs;
  late FakeSecureStorage keychain;

  setUp(() {
    prefs = PatientAppPrefs(_MemoryKV());
    keychain = FakeSecureStorage();
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<FeatureFlags> flagsWith({required bool cloudBackup}) async {
    final flags = FeatureFlags(
      flags: AppFlags.all,
      sources: [
        StaticFlagSource({'cloud_backup': cloudBackup}),
      ],
    );
    await flags.refresh();
    return flags;
  }

  group('currentBackupAccount', () {
    setUp(() async {
      await keychain.writeToken(GoOnlineController.kLocalId, 'device-id');
      await keychain.writeToken(GoOnlineController.kUserId, 'server-id');
    });

    test('is the id the data is still under while a device-only account goes online', () async {
      await keychain.writeToken(kAccountModeKey, AccountMode.deviceOnly.wire);
      expect(await currentBackupAccount(keychain), 'device-id');
    });

    test('is the account signed in when an earlier try to go online was left', () async {
      await keychain.writeToken(kAccountModeKey, AccountMode.online.wire);
      expect(await currentBackupAccount(keychain), 'server-id');
    });
  });

  group('loadBackupSettings', () {
    test('flag off: disabled even when the patient turned backup on', () async {
      await prefs.setBackupEnabled(true);
      final s = await loadBackupSettings(flags: await flagsWith(cloudBackup: false), prefs: prefs, keychain: keychain);
      expect(s.enabled, isFalse);
    });

    test('flag on: follows the patient settings', () async {
      final flags = await flagsWith(cloudBackup: true);
      expect((await loadBackupSettings(flags: flags, prefs: prefs, keychain: keychain)).enabled, isFalse);
      await prefs.setBackupEnabled(true);
      await prefs.setBackupCellular(true);
      await prefs.setBackupTarget(BackupTarget.drive);
      final s = await loadBackupSettings(flags: flags, prefs: prefs, keychain: keychain);
      expect(s.enabled, isTrue);
      expect(s.cellular, isTrue);
      expect(s.target, BackupTarget.drive);
    });

    test('the flag is registered with the app', () {
      expect(AppFlags.all, contains(AppFlags.cloudBackup));
      expect(AppFlags.cloudBackup.key, 'cloud_backup');
      expect(AppFlags.cloudBackup.fallback, isFalse);
    });
  });

  group('a backup that is one account’s', () {
    Future<BackupSettings> settingsFor(Map<String, String> tokens) async {
      await prefs.setBackupEnabled(true);
      await prefs.setBackupTarget(BackupTarget.icloud);
      await prefs.setBackupSecond(BackupTarget.drive);
      await Future.forEach(tokens.entries, (e) => keychain.writeToken(e.key, e.value));
      return loadBackupSettings(flags: await flagsWith(cloudBackup: true), prefs: prefs, keychain: keychain);
    }

    const ann = {BackupOwner.storageKey: 'ann'};

    test('is on for them', () async {
      expect((await settingsFor({...ann, 'balsm.user_id': 'ann'})).enabled, isTrue);
    });

    test('is on with nobody signed in', () async => expect((await settingsFor(ann)).enabled, isTrue));

    test('is off for someone else', () async {
      expect((await settingsFor({...ann, 'balsm.user_id': 'ben'})).enabled, isFalse);
    });

    test('has no second cloud for someone else', () async {
      expect((await settingsFor({...ann, 'balsm.user_id': 'ben'})).second, isNull);
    });

    test('is on while the account is going online under another id', () async {
      final s = await settingsFor({
        ...ann,
        'balsm.user_id': 'server-id',
        'balsm.offline.local_id': 'ann',
        kAccountModeKey: AccountMode.deviceOnly.wire,
      });
      expect(s.enabled, isTrue);
    });

    test('names the account while it is going online under another id', () async {
      await settingsFor({
        ...ann,
        'balsm.user_id': 'server-id',
        'balsm.offline.local_id': 'ann',
        kAccountModeKey: AccountMode.deviceOnly.wire,
      });
      final accounts = await AppBackupAccountsReader(keychain: keychain).accounts();
      expect(accounts.map((a) => a.id), ['ann']);
    });

    test('is not among what someone else can restore as their own', () async {
      await settingsFor({...ann, 'balsm.user_id': 'ben'});
      await BackupKeyVault(local: keychain).write(VaultedKey('b1', Uint8List(32)));
      final container = ProviderContainer(overrides: [secureStorageProvider.overrideWithValue(keychain)]);
      addTearDown(container.dispose);
      expect(await container.read(keptBackupIdProvider)(), isNull);
    });
  });

  group('backup prefs', () {
    test('defaults: off, Wi-Fi only, no consent, iCloud on iPhone and Drive on Android', () async {
      expect(await prefs.backupEnabled(), isFalse);
      expect(await prefs.backupCellular(), isFalse);
      expect(await prefs.backupConsentAt(), isNull);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(await prefs.backupTarget(), BackupTarget.icloud);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(await prefs.backupTarget(), BackupTarget.drive);
    });

    test('consent time round-trips in UTC', () async {
      final at = DateTime.utc(2026, 12, 6, 10, 30);
      await prefs.setBackupConsentAt(at);
      expect(await prefs.backupConsentAt(), at);
    });

    test('the install id is random, then stable', () async {
      final first = await prefs.backupInstallId();
      expect(first, isNotEmpty);
      expect(await prefs.backupInstallId(), first);
      expect(await PatientAppPrefs(_MemoryKV()).backupInstallId(), isNot(first));
    });
  });

  group('AppBackupAccountsReader', () {
    late FakeSecureStorage keychain;

    setUp(() => keychain = FakeSecureStorage());

    test('no account: an empty list', () async {
      expect(await AppBackupAccountsReader(keychain: keychain).accounts(), isEmpty);
    });

    test('a device-only account carries its email and provider', () async {
      await keychain.writeToken('balsm.user_id', 'u1');
      await keychain.writeToken(kAccountModeKey, AccountMode.deviceOnly.wire);
      await keychain.writeToken('balsm.offline.email', 'a@b.c');
      final list = await AppBackupAccountsReader(keychain: keychain, displayName: (_) async => 'Mona').accounts();
      final a = list.single;
      expect(a.id, 'u1');
      expect(a.type, 'device_only');
      expect(a.displayName, 'Mona');
      expect(a.email, 'a@b.c');
      expect(a.provider, 'device');
    });

    test('a server account; the last known name is used when the lookup fails', () async {
      await keychain.writeToken('balsm.user_id', 'u2');
      await keychain.writeToken(kAccountModeKey, AccountMode.online.wire);
      await AppBackupAccountsReader(keychain: keychain, displayName: (_) async => 'Omar').accounts();

      final offline = await AppBackupAccountsReader(
        keychain: keychain,
        displayName: (_) async => throw Exception('offline'),
      ).accounts();
      expect(offline.single.type, 'server');
      expect(offline.single.displayName, 'Omar');
      expect(offline.single.email, isNull);
      // The background task has no lookup at all.
      expect((await AppBackupAccountsReader(keychain: keychain).accounts()).single.displayName, 'Omar');
    });

    test('a server account carries the email and provider it signed in with', () async {
      await keychain.writeToken('balsm.user_id', 'u2');
      await keychain.writeToken(kAccountModeKey, AccountMode.online.wire);
      await AppBackupAccountsReader.rememberSignIn(keychain, userId: 'u2', email: 'o@b.c', provider: 'google');
      final a = (await AppBackupAccountsReader(keychain: keychain).accounts()).single;
      expect(a.email, 'o@b.c');
      expect(a.provider, 'google');
      expect(a.displayName, 'o@b.c', reason: 'no name known yet: the email stands in');
    });

    test("another account's sign-in details are never used", () async {
      await keychain.writeToken('balsm.user_id', 'u3');
      await AppBackupAccountsReader.rememberSignIn(keychain, userId: 'u2', email: 'o@b.c', provider: 'google');
      final a = (await AppBackupAccountsReader(keychain: keychain).accounts()).single;
      expect(a.email, isNull);
      expect(a.provider, isNull);
    });

    test("another account's cached name is never used", () async {
      await keychain.writeToken('balsm.user_id', 'u2');
      await AppBackupAccountsReader(keychain: keychain, displayName: (_) async => 'Omar').accounts();
      await keychain.writeToken('balsm.user_id', 'u3');
      expect((await AppBackupAccountsReader(keychain: keychain).accounts()).single.displayName, '');
    });
  });

  group('restoreUnsettled', () {
    test('a restored account still to set up, or files cut short, hold backups off', () async {
      final keychain = FakeSecureStorage();
      expect(await restoreUnsettled(prefs, keychain), isFalse);

      await prefs.setBackupRestoredAccountPending(true);
      expect(await restoreUnsettled(prefs, keychain), isTrue);

      await prefs.setBackupRestoredAccountPending(false);
      await keychain.writeToken(RestoreEngine.restoreIncompleteStorageKey, 'b1');
      expect(await restoreUnsettled(prefs, keychain), isTrue);
    });
  });
}
