import 'package:auth/auth.dart' show OfflineAccountService;
import 'package:core/core.dart';
import 'package:core/own_sync.dart' show syncedCopiesInUse;

import '../backup/backup_wiring.dart';
import '../flags.dart';
import '../prefs.dart';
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
    locations: await BackupLocations.resolve(),
  );
  final db = await AppDatabase.open();
  try {
    await OwnSyncOwed(ports).retry(inUse: await syncedCopiesInUse(db));
    final engine = ownSyncEngineFor(db, userId: userId, allowed: () => ownSyncOn(flags));
    await OwnSyncRunner(engine: engine, ports: ports, userId: userId).run();
  } finally {
    await db.close();
  }
}
