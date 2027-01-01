/// The daily OS background backup: Android WorkManager periodic work, iOS
/// `BGProcessingTask`. The task id is also listed in Info.plist
/// (`BGTaskSchedulerPermittedIdentifiers`) and registered in AppDelegate.
library;

import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../flags.dart';
import '../own_sync/background_sync.dart';
import '../own_sync/own_sync_ports.dart';
import '../prefs.dart';
import '../vault/bind_file_store.dart';
import 'backup_wiring.dart';

const kBackupDailyTask = 'health.balsm.backup.daily';

/// A background run is skipped when a backup succeeded this recently: the
/// app's own triggers already covered the day, and skipping keeps it from
/// running beside a foreground run in another isolate.
const _recentEnough = Duration(hours: 12);

/// Schedules the daily background run when [enabled] (automatic backup is on)
/// or own-cloud sync is, and cancels it otherwise, so a phone with neither is
/// never woken for nothing. Call at launch and whenever the setting
/// changes. Safe to repeat: Android keeps the period it is in, iOS keeps the
/// time already asked for ([nextIosRun]). A run still re-checks the settings when it fires
/// ([runBackgroundBackup]).
/// [cellular]: backups may use mobile data, so the OS need not wait for Wi-Fi.
Future<void> registerBackupScheduler({required bool enabled, required bool cellular}) async {
  if (kIsWeb) return;
  final mobile = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
  if (!mobile) return;
  await Workmanager().initialize(backupCallbackDispatcher);
  final kv = await SharedPrefsKVDataSource.create();
  if (!enabled && !await OwnSyncPrefs(kv).isOn()) {
    await kv.delete(_kNextRun);
    return Workmanager().cancelByUniqueName(kBackupDailyTask);
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      await Workmanager().registerPeriodicTask(
        kBackupDailyTask,
        kBackupDailyTask,
        frequency: const Duration(hours: 24),
        constraints: Constraints(
          networkType: cellular ? NetworkType.connected : NetworkType.unmetered,
          requiresBatteryNotLow: true,
        ),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );
    case TargetPlatform.iOS:
      await _keepReadableWhenLocked();
      await _scheduleIosRun(kv);
    case TargetPlatform.fuchsia || TargetPlatform.linux || TargetPlatform.macOS || TargetPlatform.windows:
      return;
  }
}

/// iOS mostly starts the run while the device is locked, when it could not
/// read the database key (AppDelegate). Best effort: without it a run then
/// does nothing.
Future<void> _keepReadableWhenLocked() async {
  try {
    await const MethodChannel('balsm/disk').invokeMethod<void>('keepReadableWhenLocked');
  } on Object {
    // See above.
  }
}

/// iOS processing tasks are one-shot: each run (and each launch) asks for the
/// next one. The Wi-Fi rule is applied by the run itself, so any network will
/// do here.
Future<void> _scheduleIosRun(SharedPrefsKVDataSource kv) async {
  final now = DateTime.now();
  final at = nextIosRun(DateTime.tryParse(await kv.get<String>(_kNextRun) ?? ''), now);
  await kv.put(_kNextRun, at.toIso8601String());
  await Workmanager().registerProcessingTask(
    kBackupDailyTask,
    kBackupDailyTask,
    initialDelay: at.isAfter(now) ? at.difference(now) : Duration.zero,
    constraints: Constraints(networkType: NetworkType.connected),
  );
}

/// When the next iOS run was asked for; cleared once one starts.
const _kNextRun = 'backupNextRunAt';

/// The time already asked for ([scheduled]), even when it has passed (iOS has
/// not found a moment yet), else a day from [now]. Each request replaces the
/// last, so asking for "in 24 hours" at every launch would put the run off
/// forever for someone who opens the app daily.
@visibleForTesting
DateTime nextIosRun(DateTime? scheduled, DateTime now) {
  final latest = now.add(const Duration(hours: 24));
  // A time further off comes from a clock that was changed.
  return scheduled == null || scheduled.isAfter(latest) ? latest : scheduled;
}

/// How long unchanged data may go without a new backup: well inside the week
/// after which the app says the backup is old.
const _refreshAfter = Duration(days: 3);

/// Whether a background run has anything to do. One that is [owed] (waiting
/// for Wi-Fi, or cut short) always has; otherwise not when the last backup is
/// recent, nor when nothing was written since ([changedAt]).
@visibleForTesting
bool backgroundRunNeeded({
  required bool owed,
  required DateTime? last,
  required DateTime? changedAt,
  required DateTime now,
}) {
  if (owed || last == null) return true;
  final age = now.difference(last);
  if (age < _recentEnough) return false;
  return age >= _refreshAfter || changedAt == null || changedAt.isAfter(last);
}

/// When the database was last written: its file or its write-ahead log.
DateTime? _changedAt(File db) {
  final stats = [db, File('${db.path}-wal')].map((f) => f.statSync());
  final times = stats.where((s) => s.type != FileSystemEntityType.notFound).map((s) => s.modified);
  return times.isEmpty ? null : times.reduce((a, b) => a.isAfter(b) ? a : b);
}

/// How long one background run may take. The system ends longer ones by
/// force (Android after 10 minutes), and counts them against the app. What was
/// uploaded by then stays, so the next run goes on from there.
@visibleForTesting
const kBackgroundRunLimit = Duration(minutes: 9);

/// Entry point of the background engine. Sets up only what a backup and a
/// sync need (see [runBackgroundBackup] and [runBackgroundSync]); the UI is
/// never booted.
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    if (task != kBackupDailyTask) return true;
    var enabled = true;
    var cellular = false;
    final errors = BackgroundErrorLogger();
    try {
      final kv = await SharedPrefsKVDataSource.create();
      await kv.delete(_kNextRun);
      cellular = await PatientAppPrefs(kv).backupCellular();
      // iOS runs a request once: ask for the next one first, in case this run
      // is ended by force.
      if (defaultTargetPlatform == TargetPlatform.iOS) await _scheduleIosRun(kv);
    } on Object {
      // Nothing to report from here: the next trigger tries again.
    }
    Future<void> work() async {
      try {
        enabled = await runBackgroundBackup(analytics: errors);
      } on Object catch (e, st) {
        BackupTelemetry(errors).unexpected(BackupStage.background, e, st);
      }
      try {
        // Even when the backup failed.
        await runBackgroundSync();
      } on Object {
        // The same.
      }
    }

    await work().timeout(kBackgroundRunLimit, onTimeout: () {});
    await errors.flush();
    // Backup turned off since the task was scheduled: stop waking the phone.
    await registerBackupScheduler(enabled: enabled, cellular: cellular);
    return true;
  });
}

/// One automatic backup outside the UI: prefs, flags (last known values),
/// keychain, database, vault and the backup engine, nothing else.
///
/// Skipped when backup is off (flag or setting, or it is another account's
/// than the one signed in), when the database key is
/// lost, when a restore is mid-swap (boot recovery belongs to the next app
/// launch, never here: the app may have the database open) or is not settled
/// (its account still to set up, or files cut short), or when a backup
/// succeeded within [_recentEnough].
///
/// Limits of the background engine: unexpected failures go to [analytics]
/// (crash reporting) but product events go nowhere. On Android it lacks the
/// app's own channels (`balsm/disk`, Block Store), so free space is unknown
/// there and a key that exists only in Block Store cannot be read (the run
/// then fails and the app retries later).
///
/// Returns whether automatic backups are still on (so the schedule can be
/// kept): false when backup is off or set to "Only when I tap Back up now".
Future<bool> runBackgroundBackup({AnalyticsLogger analytics = const NoopAnalyticsLogger()}) async {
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
  final keychain = SecureStorageWrapper();
  Future<BackupSettings> settings() => loadBackupSettings(flags: flags, prefs: prefs, keychain: keychain);
  final current = await settings();
  // Off, or "Only when I tap Back up now": stop waking the phone.
  if (!current.enabled || current.frequency == BackupFrequency.manual) return false;

  if (await keychain.readToken(RestoreEngine.stagingDbKeyStorageKey) != null) return true;
  if (await restoreUnsettled(prefs, keychain)) return true;
  if (await checkDbKey() == DbKeyStatus.lost) return true;
  final last = DateTime.tryParse(await keychain.readToken(BackupService.lastSuccessStorageKey) ?? '');
  final locations = await BackupLocations.resolve();
  final needed = backgroundRunNeeded(
    owed: await keychain.readToken(BackupService.owedStorageKey) == '1',
    last: last,
    changedAt: _changedAt(locations.dbFile),
    now: DateTime.now(),
  );
  if (!needed) return true;

  final db = await AppDatabase.open();
  try {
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
      analytics: analytics,
      settings: settings,
      onWifi: onUnmeteredNetwork,
      local: keychain,
      localOwners: () => localBackupOwners(db, vault),
      restorePending: () => restoreUnsettled(prefs, keychain),
      currentAccount: () => currentBackupAccount(keychain),
    );
    await service.flush();
    service.dispose();
  } finally {
    await db.close();
  }
  return true;
}
