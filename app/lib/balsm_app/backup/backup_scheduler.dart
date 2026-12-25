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

/// Schedules the daily background backup when [enabled] (the flag is on and
/// the patient turned backup on), and cancels it otherwise, so a phone without
/// backup is never woken for nothing. Call at launch and whenever the setting
/// changes. Safe to repeat: Android keeps existing work, iOS replaces the
/// pending request. A run still re-checks the settings when it fires
/// ([runBackgroundBackup]).
Future<void> registerBackupScheduler({required bool enabled}) async {
  if (kIsWeb) return;
  final mobile = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
  if (!mobile) return;
  await Workmanager().initialize(backupCallbackDispatcher);
  if (!enabled) return Workmanager().cancelByUniqueName(kBackupDailyTask);
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      await Workmanager().registerPeriodicTask(
        kBackupDailyTask,
        kBackupDailyTask,
        frequency: const Duration(hours: 24),
        constraints: Constraints(networkType: NetworkType.unmetered),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    case TargetPlatform.iOS:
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
    var enabled = true;
    try {
      enabled = await runBackgroundBackup();
    } on Object {
      // Nothing to report from here: the next trigger tries again.
    }
    // Backup turned off since the task was scheduled: stop waking the phone.
    await registerBackupScheduler(enabled: enabled);
    return true;
  });
}

/// One automatic backup outside the UI: prefs, flags (last known values),
/// keychain, database, vault and the backup engine, nothing else.
///
/// Skipped when backup is off (flag or setting), when the database key is
/// lost, when a restore is mid-swap (boot recovery belongs to the next app
/// launch, never here: the app may have the database open) or is not settled
/// (its account still to set up, or files cut short), or when a backup
/// succeeded within [_recentEnough].
///
/// Limits of the background engine: it has no telemetry backend, and on
/// Android it lacks the app's own channels (`balsm/disk`, Block Store), so
/// free space is unknown there and a key that exists only in Block Store
/// cannot be read (the run then fails and the app retries later).
///
/// Returns whether automatic backups are still on (so the schedule can be
/// kept): false when backup is off or set to "Only when I tap Back up now".
Future<bool> runBackgroundBackup() async {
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
  final current = await settings();
  // Off, or "Only when I tap Back up now": stop waking the phone.
  if (!current.enabled || current.frequency == BackupFrequency.manual) return false;

  final keychain = SecureStorageWrapper();
  if (await keychain.readToken(RestoreEngine.stagingDbKeyStorageKey) != null) return true;
  if (await restoreUnsettled(prefs, keychain)) return true;
  if (await checkDbKey() == DbKeyStatus.lost) return true;
  final last = DateTime.tryParse(await keychain.readToken(BackupService.lastSuccessStorageKey) ?? '');
  if (last != null && DateTime.now().difference(last) < _recentEnough) return true;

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
      localOwners: () => localBackupOwners(db, vault),
      restorePending: () => restoreUnsettled(prefs, keychain),
    );
    await service.flush();
    service.dispose();
  } finally {
    await db.close();
  }
  return true;
}
