/// The daily OS background backup: Android WorkManager periodic work, iOS
/// `BGProcessingTask`. The task id is also listed in Info.plist
/// (`BGTaskSchedulerPermittedIdentifiers`) and registered in AppDelegate.
library;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../flags.dart';
import '../prefs.dart';
import '../vault/bind_file_store.dart';
import 'backup_wiring.dart';

const kBackupDailyTask = 'health.balsm.backup.daily';

/// A background run is skipped when a backup succeeded this recently: the
/// app's own triggers already covered the day, and skipping keeps it from
/// running beside a foreground run in another isolate.
const _recentEnough = Duration(hours: 12);

/// Schedules the daily background backup. Safe to call on every launch:
/// Android keeps existing work, iOS replaces the pending request. Whether a
/// run actually backs up is decided when it fires ([runBackgroundBackup]).
Future<void> registerBackupScheduler() async {
  if (kIsWeb) return;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      await Workmanager().initialize(backupCallbackDispatcher);
      await Workmanager().registerPeriodicTask(
        kBackupDailyTask,
        kBackupDailyTask,
        frequency: const Duration(hours: 24),
        constraints: Constraints(networkType: NetworkType.unmetered),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    case TargetPlatform.iOS:
      await Workmanager().initialize(backupCallbackDispatcher);
      await _scheduleIosRun();
    case TargetPlatform.fuchsia || TargetPlatform.linux || TargetPlatform.macOS || TargetPlatform.windows:
      return;
  }
}

/// iOS processing tasks are one-shot: each run (and each launch) asks for the
/// next one. The Wi-Fi rule is applied by the run itself, so any network will
/// do here.
Future<void> _scheduleIosRun() => Workmanager().registerProcessingTask(
      kBackupDailyTask,
      kBackupDailyTask,
      initialDelay: const Duration(hours: 24),
      constraints: Constraints(networkType: NetworkType.connected),
    );

/// Entry point of the background engine. Sets up only what a backup needs
/// (see [runBackgroundBackup]); the UI is never booted.
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    if (task != kBackupDailyTask) return true;
    try {
      await runBackgroundBackup();
    } on Object {
      // Nothing to report from here: the next trigger tries again.
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) await _scheduleIosRun();
    return true;
  });
}

/// One automatic backup outside the UI: prefs, flags (last known values),
/// keychain, database, vault and the backup engine, nothing else.
///
/// Skipped when backup is off (flag or setting), when the database key is
/// lost, when a restore is mid-swap (boot recovery belongs to the next app
/// launch, never here: the app may have the database open), or when a backup
/// succeeded within [_recentEnough].
///
/// Limits of the background engine: it has no telemetry backend, and on
/// Android it lacks the app's own channels (`balsm/disk`, Block Store), so
/// free space is unknown there and a key that exists only in Block Store
/// cannot be read (the run then fails and the app retries later).
Future<void> runBackgroundBackup() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlavorConfig.initFromEnvironment();
  final kv = await SharedPrefsKVDataSource.create();
  final prefs = PatientAppPrefs(kv);
  final flags = FeatureFlags(
    flags: AppFlags.all,
    sources: [StaticFlagSource.fromEnvironment()],
    store: kv,
    allowOverrides: FlavorConfig.current.serverSwitchingEnabled,
  );
  await flags.load();
  Future<BackupSettings> settings() => loadBackupSettings(flags: flags, prefs: prefs);
  if (!(await settings()).enabled) return;

  final keychain = SecureStorageWrapper();
  if (await keychain.readToken(RestoreEngine.stagingDbKeyStorageKey) != null) return;
  if (await checkDbKey() == DbKeyStatus.lost) return;
  final last = DateTime.tryParse(await keychain.readToken(BackupService.lastSuccessStorageKey) ?? '');
  if (last != null && DateTime.now().difference(last) < _recentEnough) return;

  final db = await AppDatabase.open();
  try {
    final locations = await BackupLocations.resolve();
    final vault = await createUserFileStore(activeUser: () => null, keychain: keychain);
    final device = await loadDeviceIdentity(prefs);
    final accounts = AppBackupAccountsReader(keychain: keychain);
    final service = BackupService(
      bus: EventBus(),
      engineFor: (t) => buildBackupEngine(
        t,
        db: db,
        vault: vault,
        keychain: keychain,
        accounts: accounts,
        device: device,
        locations: locations,
      ),
      status: SyncStatusNotifier(),
      analytics: const NoopAnalyticsLogger(),
      settings: settings,
      onWifi: onUnmeteredNetwork,
      local: keychain,
    );
    await service.flush();
    service.dispose();
  } finally {
    await db.close();
  }
}
