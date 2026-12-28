import 'package:auth/auth.dart' show OfflineAccountService;
import 'package:core/core.dart';

import '../backup/backup_wiring.dart';
import '../flags.dart';
import '../prefs.dart';
import '../vault/bind_file_store.dart';
import 'adult_agreement.dart';
import 'own_sync_owed.dart';
import 'own_sync_ports.dart';
import 'own_sync_runner.dart';
import 'own_sync_wiring.dart';

/// One run of own-cloud sync outside the UI, as part of the daily background
/// task. Skipped when sync is off (flag or choice), nobody is signed in, a
/// restore is under way or not settled, or the database cannot be opened.
/// What stops it is found again, and said, the next time the app is open.
Future<void> runBackgroundSync() async {
  final kv = await SharedPrefsKVDataSource.create();
  if (!await OwnSyncPrefs(kv).isOn()) return;
  final flags = FeatureFlags(
    flags: AppFlags.all,
    sources: [StaticFlagSource.fromEnvironment()],
    store: kv,
    allowOverrides: FlavorConfig.current.serverSwitchingEnabled,
  );
  await flags.load();
  final keychain = SecureStorageWrapper();
  final userId = await keychain.readToken(OfflineAccountService.kUserId);
  if (!ownSyncOn(flags) || userId == null || userId.isEmpty) return;
  if (await keychain.readToken(RestoreEngine.stagingDbKeyStorageKey) != null) return;
  if (await checkDbKey() == DbKeyStatus.lost) return;
  final ports = buildOwnSyncPorts(
    prefs: PatientAppPrefs(kv),
    kv: kv,
    keychain: keychain,
    files: await createUserFileStore(activeUser: () => UserId.value(userId), keychain: keychain),
    locations: await BackupLocations.resolve(),
  );
  final db = await AppDatabase.open();
  try {
    await OwnSyncOwed(ports, db).retryAlone();
    final engine = ownSyncEngineFor(db, userId: userId, allowed: () => ownSyncOn(flags), files: ports.filePlace);
    await OwnSyncRunner(db: db, engine: engine, ports: ports, userId: userId).run();
  } finally {
    await db.close();
  }
}
