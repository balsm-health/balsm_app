import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'backup_format.dart';
import 'i18n/i18n.dart';
import 'screens/backup_protect_screen.dart';
import 'screens/recovery_key_screen.dart';
import 'widgets/backup_connect_sheet.dart';
import 'widgets/backup_password_sheet.dart';
import 'widgets/backup_ui.dart';

/// Route name of the restore flow. The flow lives in the app, which registers
/// a route under this name wherever these screens are hosted.
const kBackupRestoreRoute = 'account.backup.restore';

/// Opens the restore flow (which also finishes a restore cut short).
void openBackupRestore(BuildContext context) => GoRouter.maybeOf(context)?.pushNamed(kBackupRestoreRoute);

/// The patient's answer to "Use mobile data?"; no answer waits for Wi-Fi.
enum _MobileData { once, always }

/// What the user does with a backup that is paused because the phone's data
/// was removed.
enum _Replace { restore, replace }

/// The backup flows shared by the storage sheet and the backup settings
/// screen: turning backup on and off, moving it between clouds, the password
/// and deleting it. Each asks what it must, calls [BackupService] and keeps
/// [BackupPrefs] in step; none of them throws.
///
/// [m] is the copy for the dialogs, so the caller picks the language.
class BackupActions {
  /// Everything a flow needs from Riverpod is resolved here, once: the
  /// flows outlive the widget that started them (a sheet dismissed mid-run),
  /// and a disposed `ref` must not cost a password or a setting.
  ///
  /// [onBusy] is called when a flow is past its questions and starts work
  /// (true when it moves an existing backup), so a view can show progress.
  BackupActions(
    this.context,
    WidgetRef ref,
    this.m, {
    void Function(BuildContext)? onRestore,
    this.onBusy,
  })  : _openRestore = onRestore ?? openBackupRestore,
        _service = ref.read(backupServiceProvider),
        _prefs = ref.read(backupPrefsProvider),
        _telemetry = BackupTelemetry(ref.read(analyticsLoggerProvider)),
        _status = ref.read(syncStatusProvider.notifier),
        _container = ProviderScope.containerOf(context, listen: false),
        _messenger = ScaffoldMessenger.maybeOf(context);

  final BuildContext context;
  final Messages m;
  final void Function(BuildContext) _openRestore;
  final void Function({required bool migrating})? onBusy;
  final BackupService _service;
  final BackupPrefs _prefs;
  final BackupTelemetry _telemetry;
  final SyncStatusNotifier _status;

  /// For refreshing providers after a flow ends: the widget's `ref` may be
  /// gone by then, the app's container is not.
  final ProviderContainer _container;

  /// Taken now: the row that starts a flow can be gone when it ends (turning
  /// backup off removes Delete backup), and the result must still be said.
  final ScaffoldMessengerState? _messenger;

  String targetName(BackupTarget t) => backupTargetName(m, t);

  /// Every cloud that holds a backup, by name.
  String get backupPlaces => switch (_prefs.second) {
        null => targetName(_prefs.target),
        final second => m.bothClouds(targetName(_prefs.target), targetName(second)),
      };

  void _say(String text) {
    final messenger = _messenger;
    if (messenger == null || !messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Turns backup on with [target]. A paused backup is only replaced after
  /// the user was offered the restore. The cloud must then be reachable
  /// ([connectBackupCloud]: signed in to iCloud, or Google Drive allowed; the
  /// other cloud can be picked there instead), and how it is locked comes next
  /// ([chooseBackupProtection]); leaving either leaves backup as it was
  /// (nothing saved). Returns whether backup is now on; the first run
  /// continues in the background.
  Future<bool> turnOn(BackupTarget target) async {
    final service = _service;
    final wasPaused = await service.isPaused();
    if (!context.mounted) return false;
    if (wasPaused && (!await confirmReplacePaused() || !context.mounted)) return false;
    final cloud = await connectBackupCloud(context, m: m, service: service, target: target);
    if (cloud == null || !context.mounted) return false;
    final protection = await chooseBackupProtection(context, m: m, service: service);
    if (protection == null || !context.mounted) return false;
    final password = protection.password;
    final prefs = _prefs;
    onBusy?.call(migrating: false);
    try {
      // Another account's backup stays as it is; this one gets its own.
      await service.claim();
    } on Object {
      _say(m.backupFailed);
      return false;
    }
    final before = prefs.target;
    await prefs.setTarget(cloud);
    // Before backup is on: it never runs without the lock the patient chose.
    if (password != null && !await _saveFirstPassword(service, password, before: before, wasPaused: wasPaused)) {
      return false;
    }
    await prefs.setEnabled(true);
    _telemetry.event(ProductEvent.backupEnabled, props: {'target': cloud.name}, key: true);
    final now = await mayUseMobileData();
    // The first run can take minutes: it goes on in the background and the
    // status and progress providers report it.
    unawaited(_firstRun(service, resume: wasPaused && password == null, now: now));
    // "Moving between iPhone and Android?": the key is made for the backup
    // just turned on.
    if (protection.recoveryKey && context.mounted) unawaited(openRecoveryKey(context));
    return true;
  }

  /// Saves the chosen password. When it cannot be, the cloud and the pause go
  /// back as they were, backup stays off, and the patient is told.
  Future<bool> _saveFirstPassword(
    BackupService service,
    String password, {
    required BackupTarget before,
    required bool wasPaused,
  }) async {
    try {
      // First: a password cannot be set on a backup that is not this phone's.
      if (wasPaused) await service.liftPause();
      await service.setPassword(password);
      await _prefs.setPasswordSet(true);
      return true;
    } on Object {
      try {
        if (wasPaused) await service.pauseAutomatic();
        await _prefs.setTarget(before);
      } on Object {
        // Backup is off either way.
      }
      _say(m.firstPasswordFailed);
      return false;
    }
  }

  Future<void> _firstRun(BackupService service, {required bool resume, required bool now}) async {
    try {
      if (resume) await service.liftPause();
      await service.flush(manual: now);
    } on Object {
      _say(m.backupFailed);
    }
  }

  /// Moves backup from the current target to [to]. Asks whether to delete the
  /// old copy; the target changes only once the new copy is complete.
  Future<void> switchTarget(BackupTarget to) async {
    final prefs = _prefs;
    final from = prefs.target;
    if (from == to) return;
    final service = _service;
    final needsPassword = await service.passwordRequired() && !prefs.passwordSet;
    if (!context.mounted) return;
    final deleteOld = await _askMove(from, to, askPassword: needsPassword);
    if (deleteOld == null || !context.mounted) return;
    if (!await _connect(to) || !context.mounted) return;
    // The backup key is shared by every target (the same backup carries on
    // in [to]), so a password set now, while the old target is current, wraps
    // the key the new copy is written with too.
    if (needsPassword) {
      final password = await showBackupPasswordSheet(context, required: true, m: m);
      if (password == null || !context.mounted) return;
      await service.setPassword(password);
      await prefs.setPasswordSet(true);
    }
    if (!await mayUseMobileData()) return;
    onBusy?.call(migrating: true);
    try {
      final result = await service.switchTarget(to, deleteOld: deleteOld);
      if (!result.switched) return _say(m.switchFailed);
      await prefs.setTarget(to);
      _telemetry.event(ProductEvent.backupCloudSwitched, props: {'target': to.name});
      if (result.oldDeletedForErasure) _say(m.erasedOld(targetName(from)));
    } on Object catch (e, st) {
      _telemetry.unexpected(BackupStage.switchCloud, e, st);
      _say(m.switchFailed);
    }
  }

  /// "Also back up here": [to] gets every backup too, from now on.
  Future<void> alsoBackUpTo(BackupTarget to) async {
    final prefs = _prefs;
    if (!prefs.enabled || prefs.target == to) return;
    if (!await _connect(to) || !context.mounted) return;
    final manual = await mayUseMobileData();
    await prefs.setSecond(to);
    _telemetry.event(ProductEvent.backupSecondEnabled, props: {'target': to.name});
    try {
      await _service.flush(manual: manual);
    } on Object {
      _say(m.backupFailed);
    }
  }

  /// "Stop backing up here" for the second backup, whose copy is deleted.
  /// Returns whether it was. [stopsSync]: from Disconnect, which ends sync too.
  Future<bool> stopSecond({bool stopsSync = false}) async {
    final prefs = _prefs;
    final second = prefs.second;
    if (second == null) return false;
    final hasMain = _status.current.lastSyncedAt != null;
    final ok = await _askSecond(
      name: 'backup/stop_second',
      title: m.stopHereTitle(targetName(second)),
      lines: [
        (LucideIcons.trash2, m.stopHereLineDelete(targetName(second))),
        (
          hasMain ? LucideIcons.cloud : LucideIcons.triangleAlert,
          hasMain ? m.stopHereLineMain(targetName(prefs.target)) : m.stopHereLineNoMain(targetName(prefs.target)),
        ),
        if (stopsSync) (LucideIcons.refreshCw, m.disconnectLineSync),
        (LucideIcons.smartphone, m.deleteLinePhone),
      ],
      confirm: stopsSync ? m.cloudDisconnect : m.stopHere,
    );
    if (!ok) return false;
    try {
      await _service.stopSecond(() => prefs.setSecond(null));
      _telemetry.event(ProductEvent.backupSecondDisabled, props: {'target': second.name});
      return true;
    } on Object catch (e, st) {
      _telemetry.unexpected(BackupStage.erase, e, st);
      _say(m.stopHereFailed(targetName(second)));
      return false;
    }
  }

  /// Agreed, the copy an older phone left in the second cloud is replaced.
  Future<void> replaceSecond() async {
    final second = _prefs.second;
    if (second == null) return;
    final ok = await _askSecond(
      name: 'backup/replace_second',
      title: m.secondReplaceTitle(targetName(second)),
      lines: [(LucideIcons.trash2, m.secondReplaceLine), (LucideIcons.triangleAlert, m.secondReplaceWarn)],
      confirm: m.secondReplace,
    );
    if (!ok) return;
    try {
      await _service.replaceSecond();
    } on Object {
      _say(m.backupFailed);
    }
  }

  Future<bool> _askSecond({
    required String name,
    required String title,
    required List<(IconData, String)> lines,
    required String confirm,
  }) async =>
      await _sheet<bool>(
        name,
        (ctx) => BackupSheetFrame(
          title: title,
          closeLabel: m.close,
          children: [
            ...lines.map((l) => BackupIconLine(icon: l.$1, text: l.$2)),
            const SizedBox(height: 6),
            _Button(
              id: 'backup.secondConfirm',
              label: confirm,
              variant: BtnVariant.danger,
              onTap: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 8),
            _Button(
              id: 'backup.secondCancel',
              label: m.cancel,
              variant: BtnVariant.ghost,
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ) ??
      false;

  /// Asks Google Drive's permission again (it was never granted, or was
  /// revoked), then backs up.
  Future<void> connectDrive() async {
    if (!await _connect(BackupTarget.drive)) return;
    try {
      await _service.flush(manual: await mayUseMobileData());
    } on Object {
      _say(m.backupFailed);
    }
  }

  /// [BackupService.connect], telling the user when it did not happen.
  Future<bool> _connect(BackupTarget target) async {
    final ok = await _service.connect(target);
    if (!ok) _say(target == BackupTarget.icloud ? m.outIcloudUnchanged : m.driveNotConnected);
    return ok;
  }

  /// "Turn off backup?" (`BkSettings` sheet `stop`): one sheet asks what
  /// happens to the copy in the cloud, keeping it by default; then backup
  /// stops and, when chosen, that copy is deleted. Nothing on the phone is
  /// touched. While signed out of the cloud its copy cannot be deleted from
  /// here, so this is [disconnect]: backup stops and any copy there stays.
  Future<void> turnOff() async {
    if (BackupService.signedOut(_status.current)) {
      await disconnect();
      return;
    }
    final prefs = _prefs;
    final where = backupPlaces;
    final at = _status.current.lastSyncedAt;
    final choice = await _sheet<_StopChoice>(
      'backup/stop',
      (_) => _StopSheet(m: m, where: where, lastDate: at == null ? null : formatBackupDate(m, at)),
    );
    if (choice == null) return;
    await prefs.setEnabled(false);
    _logDisabled(choice == _StopChoice.delete ? ProductBackupStop.delete : ProductBackupStop.keep);
    if (choice == _StopChoice.delete) await _deleteBackup(where);
  }

  /// "Disconnect `<cloud>`?" for the cloud that holds the backup: backup stops,
  /// the last backup stays there (restorable, deletable later), anything
  /// syncing to it stops, and this phone keeps everything. The same as
  /// stopping without deleting: nothing in the cloud is deleted. When nothing
  /// was ever backed up, it says that instead of "your last backup stays".
  /// Returns
  /// whether it was disconnected.
  Future<bool> disconnect() async {
    final prefs = _prefs;
    final target = prefs.target;
    final where = targetName(target);
    final second = prefs.second;
    final copyThere = _status.current.lastSyncedAt != null || prefs.hasKeptBackup;
    final ok = await _sheet<bool>(
      'backup/disconnect',
      (ctx) => BackupSheetFrame(
        title: m.disconnectTitle(where),
        closeLabel: m.close,
        icon: BackupCloudIcon(target: target, size: 32),
        children: [
          BackupIconLine(
            icon: LucideIcons.cloudOff,
            text: second != null
                ? m.disconnectLineSecond(targetName(second), where)
                : copyThere
                    ? m.disconnectLineBackup(where)
                    : m.disconnectLineNothing(where),
          ),
          BackupIconLine(icon: LucideIcons.refreshCw, text: m.disconnectLineSync),
          BackupIconLine(icon: LucideIcons.smartphone, text: m.deleteLinePhone),
          const SizedBox(height: 6),
          _Button(
            id: 'backup.disconnectConfirm',
            label: m.cloudDisconnect,
            variant: BtnVariant.danger,
            onTap: () => Navigator.pop(ctx, true),
          ),
          const SizedBox(height: 8),
          _Button(
            id: 'backup.disconnectCancel',
            label: m.cancel,
            variant: BtnVariant.ghost,
            onTap: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    if (second == null) {
      await prefs.setEnabled(false);
      _logDisabled(ProductBackupStop.disconnect);
    } else {
      // The backup goes on in the other cloud.
      await _service.promoteSecond(() => prefs.setTarget(second));
      _telemetry.event(ProductEvent.backupCloudSwitched, props: {'target': second.name});
    }
    return true;
  }

  /// Confirms, then stops backing up and deletes the backup in the current
  /// target (`BkSettings` sheet `delete`). Backup is turned off first, so no
  /// run writes a fresh copy behind the delete. The data on the phone is
  /// untouched.
  Future<void> deleteBackup() async {
    final where = backupPlaces;
    final ok = await _sheet<bool>('backup/delete', (_) => _DeleteSheet(m: m, where: where));
    if (ok != true) return;
    await _prefs.setEnabled(false);
    _logDisabled(ProductBackupStop.delete);
    await _deleteBackup(where);
  }

  void _logDisabled(String how) =>
      _telemetry.event(ProductEvent.backupDisabled, props: {'target': _prefs.target.name, 'action': how});

  /// "What's in your backup" (`BkWhatsIn`): what a backup holds and what it
  /// never does. Copy only; nothing is read.
  Future<void> showWhatsIn() => _sheet<void>(
        'backup/whats_in',
        (ctx) => BackupSheetFrame(
          title: m.whatsInTitle,
          closeLabel: m.close,
          children: [
            _Eyebrow(m.whatsInYes),
            BackupScopeLine(text: m.whatsInProfiles, included: true),
            BackupScopeLine(text: m.whatsInMeds, included: true),
            BackupScopeLine(text: m.whatsInRecords, included: true),
            BackupScopeLine(text: m.whatsInFiles, included: true),
            BackupScopeLine(text: m.whatsInLanguage, included: true),
            const SizedBox(height: 12),
            _Eyebrow(m.whatsInNo),
            BackupScopeLine(text: m.whatsInPhoneSettings, included: false),
            BackupScopeLine(text: m.whatsInMaps, included: false),
            const SizedBox(height: 12),
            BackupNote(icon: LucideIcons.userRoundX, body: m.whatsInDeleted),
            const SizedBox(height: 16),
            _Button(id: 'backup.whatsInDone', label: m.gotIt, onTap: () => Navigator.pop(ctx)),
          ],
        ),
      );

  Future<void> _deleteBackup(String where) async {
    try {
      await _service.deleteBackup();
      await _forgetBackup();
      _say(m.deleteBackupDone);
    } on BackupLeftToOtherDeviceException {
      await _forgetBackup();
      _say(m.statusOwnedElsewhere);
    } on Object catch (e, st) {
      _telemetry
        ..unexpected(BackupStage.erase, e, st)
        ..event(
          ProductEvent.backupFailed,
          props: {'target': _prefs.target.name, 'error_class': backupErrorClass(e)},
        );
      _say(m.deleteBackupFailed(where));
    }
  }

  /// Nothing of this phone's is kept in the cloud any more: the hub's "backup
  /// kept" and its Restore row go now, not at the next launch.
  Future<void> _forgetBackup() async {
    await _prefs.setPasswordSet(false);
    _prefs.setHasKeptBackup(false);
  }

  /// "Remove the recovery key?": the key the patient saved stops working, and
  /// the backup then opens only with the password or the synced backup key.
  /// Returns whether it was removed.
  Future<bool> removeRecoveryKey() async {
    final sure = await _sheet<bool>(
      'backup/remove_recovery_key',
      (ctx) => BackupSheetFrame(
        title: m.recoveryKeyRemoveTitle,
        closeLabel: m.close,
        children: [
          _Body(m.recoveryKeyRemoveBody),
          const SizedBox(height: 4),
          _Button(
            id: 'backup.recoveryKeyRemoveConfirm',
            label: m.recoveryKeyRemoveConfirm,
            variant: BtnVariant.danger,
            onTap: () => Navigator.pop(ctx, true),
          ),
          const SizedBox(height: 8),
          _Button(
            id: 'backup.recoveryKeyRemoveKeep',
            label: m.recoveryKeyRemoveKeep,
            variant: BtnVariant.ghost,
            onTap: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
    if (sure != true) return false;
    try {
      await _service.revokeRecoveryKey();
      _container.invalidate(recoveryKeyStatusProvider);
      _say(await _service.keysOwed() ? m.keysOwed : m.recoveryKeyRemoved);
      return true;
    } on Object {
      _say(m.backupFailed);
      return false;
    }
  }

  /// "Automatic backup": how often backups run on their own.
  Future<void> chooseFrequency() async {
    final picked = await _sheet<BackupFrequency>(
      'backup/frequency',
      (ctx) => BackupSheetFrame(
        title: m.freqTitle,
        closeLabel: m.close,
        children: [
          Semantics(
            label: m.freqTitle,
            container: true,
            explicitChildNodes: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: BackupFrequency.values.indexed
                  .map(
                    (e) => _FrequencyOption(
                      id: 'backup.frequency.${e.$2.name}',
                      label: backupFrequencyName(m, e.$2),
                      selected: _prefs.frequency == e.$2,
                      last: e.$1 == BackupFrequency.values.length - 1,
                      onTap: () => Navigator.pop(ctx, e.$2),
                    ),
                  )
                  .toList(),
            ),
          ),
          // The design's "We usually back up at night while your phone is
          // charging" is not how this app schedules runs, so it is not said.
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 12),
            child: Text(
              m.freqNote(kWifiToken),
              style: const TextStyle(fontSize: FontSizes.meta, height: 1.5, color: AppColors.textTertiary),
            ),
          ),
        ],
      ),
    );
    if (picked == null || picked == _prefs.frequency) return;
    await _prefs.setFrequency(picked);
  }

  /// Sets or changes the backup password, or (with [remove]) removes it
  /// once the current one is typed (`BkSettings` sheet `rmpw`).
  Future<void> setPassword({required bool remove}) async {
    final prefs = _prefs;
    if (remove) {
      final removed = await _sheet<bool>(
        'backup/remove_password',
        (ctx) => _RemovePasswordSheet(m: m, service: _service),
      );
      if (removed != true) return;
      await prefs.setPasswordSet(false);
      _say(await _service.keysOwed() ? m.keysOwed : m.passwordRemoved);
      return;
    }
    final required = await _service.passwordRequired();
    if (!context.mounted) return;
    final password = await showBackupPasswordSheet(
      context,
      required: required,
      m: m,
      change: prefs.passwordSet,
    );
    if (password == null || !context.mounted) return;
    try {
      await _service.setPassword(password);
      await prefs.setPasswordSet(true);
      _say(await _service.keysOwed() ? m.keysOwed : m.passwordSaved);
    } on Object {
      _say(m.backupFailed);
    }
    _refreshKeyState();
  }

  void _refreshKeyState() => _container
    ..invalidate(backupKeySyncsProvider)
    ..invalidate(backupPasswordRequiredProvider);

  /// After another phone took the backup over ("Back up from this phone?",
  /// `BkSettings` sheet `take`): offers to restore that phone's backup here
  /// first, else leaves its backup alone and starts this phone's own. The
  /// design's copy says the other backup is replaced; the service never does
  /// that, so the sheet says what really happens.
  Future<void> backUpSeparately() async {
    final where = targetName(_prefs.target);
    final choice = await _sheet<bool>(
      'backup/take',
      (ctx) => BackupSheetFrame(
        title: m.takeTitle,
        closeLabel: m.close,
        children: [
          _Body(m.takeBody(where)),
          BackupNote(icon: LucideIcons.triangleAlert, tone: BackupTone.warn, body: m.takeNote),
          const SizedBox(height: 16),
          _Button(
            id: 'backup.takeRestoreFirst',
            label: m.takeRestoreFirst,
            variant: BtnVariant.secondary,
            onTap: () => Navigator.pop(ctx, false),
          ),
          const SizedBox(height: 8),
          _Button(id: 'backup.takeConfirm', label: m.takeConfirm, onTap: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    if (!choice) return _openRestore(context);
    try {
      await _service.backUpSeparately();
    } on Object {
      _say(m.backupFailed);
    }
  }

  /// Whether a backup may run on the connection there is. On mobile data that
  /// backups may not use, asks: this time, always (turns the setting on), or
  /// wait for Wi-Fi, which is also what closing the sheet means. [body]: what
  /// uses it, when it is not a backup.
  Future<bool> mayUseMobileData({Accent? accent, String? body}) async {
    if (!await _service.wouldUseMobileData()) return true;
    if (!context.mounted) return false;
    final choice = await showAppSheet<_MobileData>(
      context,
      name: 'backup/mobile_data',
      builder: (ctx) => AccentScope(
        accent: accent ?? AccentScope.of(context),
        child: BackupSheetFrame(
          title: m.mobileAskTitle,
          closeLabel: m.close,
          children: [
            _Body(body ?? m.mobileAskBody),
            const SizedBox(height: 16),
            _Button(
              id: 'backup.mobileOnce',
              label: m.mobileAskOnce,
              onTap: () => Navigator.pop(ctx, _MobileData.once),
            ),
            const SizedBox(height: 8),
            _Button(
              id: 'backup.mobileAlways',
              label: m.mobileAskAlways,
              variant: BtnVariant.secondary,
              onTap: () => Navigator.pop(ctx, _MobileData.always),
            ),
            const SizedBox(height: 8),
            _Button(
              id: 'backup.mobileWait',
              label: m.mobileAskWait,
              variant: BtnVariant.secondary,
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
    if (choice == _MobileData.always) await _prefs.setCellular(true);
    return choice != null;
  }

  /// The "Back up over mobile data" setting; allowing it runs a waiting backup.
  Future<void> setMobileData(bool allowed) async {
    await _prefs.setCellular(allowed);
    if (allowed) await _service.runIfOwed();
  }

  /// Backs up now and reports what really happened: complete only when a run
  /// finished, otherwise the state it ended in.
  Future<void> backUpNow() async {
    // Declined on mobile data: left waiting for Wi-Fi, which the status says.
    if (!await mayUseMobileData()) return _service.flush();
    final started = DateTime.now().subtract(const Duration(seconds: 1));
    _say(m.backingUp);
    try {
      await _service.flush(manual: true);
    } on Object {
      return _say(m.backupFailed);
    }
    final status = _status.current;
    final done = status.state == SyncState.synced && (status.lastSyncedAt?.isAfter(started) ?? false);
    _say(
      done ? m.backupComplete : backupStatusLine(m, status, targetName: targetName(_prefs.target)) ?? m.backupNotRun,
    );
  }

  /// Asks before this phone's data replaces a paused backup. True: replace
  /// it. "Restore" opens the restore flow and, like closing, is false.
  /// [accent]: for a caller whose [context] is above the app's [AccentScope].
  Future<bool> confirmReplacePaused({Accent? accent}) async {
    final choice = await _askReplace(accent);
    if (choice == _Replace.restore && context.mounted) _openRestore(context);
    return choice == _Replace.replace;
  }

  /// "Back up this device instead" on a paused backup: once confirmed, lifts
  /// the pause and backs up straight away; the status card reports the run.
  Future<void> replacePaused() async {
    if (!await confirmReplacePaused()) return;
    final now = await mayUseMobileData();
    _say(m.backingUp);
    try {
      await _service.liftPause();
      await _service.flush(manual: now);
    } on Object {
      _say(m.backupFailed);
    }
  }

  Future<_Replace?> _askReplace(Accent? accent) async {
    final at = _status.current.lastSyncedAt;
    return showAppSheet<_Replace>(
      context,
      name: 'backup/replace_confirm',
      accent: accent,
      builder: (ctx) => BackupSheetFrame(
        title: m.replaceTitle,
        closeLabel: m.close,
        children: [
          _Body(at == null ? m.replaceBodyNoDate : m.replaceBody(formatBackupDate(m, at))),
          const SizedBox(height: 4),
          _Button(
            id: 'backup.replaceRestore',
            label: m.backupRestore,
            onTap: () => Navigator.pop(ctx, _Replace.restore),
          ),
          const SizedBox(height: 8),
          _Button(
            id: 'backup.replaceConfirm',
            label: m.replaceConfirm,
            variant: BtnVariant.secondary,
            onTap: () => Navigator.pop(ctx, _Replace.replace),
          ),
        ],
      ),
    );
  }

  /// "Move to X?": true moves and deletes the copy in [from] once the new one
  /// is complete (the design's one-place rule: there is no keeping both);
  /// null when cancelled or dismissed.
  Future<bool?> _askMove(BackupTarget from, BackupTarget to, {required bool askPassword}) => _sheet<bool>(
        'backup/move',
        (ctx) => BackupSheetFrame(
          title: m.moveTitle(targetName(to)),
          closeLabel: m.close,
          icon: BackupCloudIcon(target: to, size: 32),
          children: [
            BackupIconLine(icon: LucideIcons.cloudUpload, text: m.moveLineFresh(targetName(to))),
            BackupIconLine(icon: LucideIcons.trash2, text: m.moveLineDeleteOld(targetName(from))),
            if (askPassword) BackupIconLine(icon: LucideIcons.keyRound, text: m.moveLinePassword),
            const SizedBox(height: 6),
            _Button(id: 'backup.moveConfirm', label: m.moveConfirm, onTap: () => Navigator.pop(ctx, true)),
            const SizedBox(height: 8),
            _Button(
              id: 'backup.moveCancel',
              label: m.cancel,
              variant: BtnVariant.ghost,
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      );

  /// One of the flow's questions as an app sheet (`AppModal`) named [name];
  /// null when dismissed.
  Future<T?> _sheet<T>(String name, WidgetBuilder builder) => showAppSheet<T>(context, name: name, builder: builder);
}

/// "Delete your backup?": what goes and what stays, and an "I understand"
/// tick that the delete button waits for. Pops true to delete.
class _DeleteSheet extends StatefulWidget {
  const _DeleteSheet({required this.m, required this.where});

  final Messages m;
  final String where;

  @override
  State<_DeleteSheet> createState() => _DeleteSheetState();
}

class _DeleteSheetState extends State<_DeleteSheet> {
  // Not setState: view state lives in a listenable (CODING_STANDARDS §7).
  final _understood = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _understood.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return BackupSheetFrame(
      title: m.deleteTitle,
      closeLabel: m.close,
      danger: true,
      children: [
        BackupIconLine(icon: LucideIcons.cloudOff, text: m.deleteLineCloud(widget.where)),
        BackupIconLine(icon: LucideIcons.smartphone, text: m.deleteLinePhone),
        BackupIconLine(icon: LucideIcons.triangleAlert, text: m.deleteLineNothing),
        ValueListenableBuilder<bool>(
          valueListenable: _understood,
          builder: (_, understood, __) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BackupCheckRow(
                id: 'backup.deleteUnderstood',
                label: m.deleteAck,
                value: understood,
                danger: true,
                onChanged: (v) => _understood.value = v,
              ),
              const SizedBox(height: 12),
              _Button(
                id: 'backup.deleteConfirm',
                label: m.deleteBackup,
                variant: BtnVariant.danger,
                onTap: understood ? () => Navigator.pop(context, true) : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _Button(
          id: 'backup.deleteCancel',
          label: m.cancel,
          variant: BtnVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

/// What happens to the copy in the cloud when backup is turned off.
enum _StopChoice { keep, delete }

/// "Turn off backup?": keep the copy (the default) or delete it, a note that
/// the phone is untouched, then a button worded for the choice and "Keep
/// backing up". Pops the choice; null when dismissed.
class _StopSheet extends StatefulWidget {
  const _StopSheet({required this.m, required this.where, required this.lastDate});

  final Messages m;
  final String where;

  /// When the copy in the cloud was made; null when unknown.
  final String? lastDate;

  @override
  State<_StopSheet> createState() => _StopSheetState();
}

class _StopSheetState extends State<_StopSheet> {
  // Not setState: view state lives in a listenable (CODING_STANDARDS §7).
  final _choice = ValueNotifier<_StopChoice>(_StopChoice.keep);

  @override
  void dispose() {
    _choice.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final date = widget.lastDate;
    return BackupSheetFrame(
      title: m.stopTitle,
      closeLabel: m.close,
      children: [
        _Body(m.turnOffBody),
        ValueListenableBuilder<_StopChoice>(
          valueListenable: _choice,
          builder: (context, choice, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: m.turnOffChoice,
                container: true,
                explicitChildNodes: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BackupChoiceCard(
                      id: 'backup.stopKeepCopy',
                      icon: LucideIcons.archive,
                      title: m.turnOffKeep(widget.where),
                      sublabel: date == null ? m.turnOffKeepSubNoDate : m.turnOffKeepSub(date),
                      selected: choice == _StopChoice.keep,
                      onTap: () => _choice.value = _StopChoice.keep,
                    ),
                    const SizedBox(height: 8),
                    BackupChoiceCard(
                      id: 'backup.stopDeleteCopy',
                      icon: LucideIcons.trash2,
                      title: m.turnOffDelete,
                      sublabel: m.turnOffDeleteSub(widget.where),
                      selected: choice == _StopChoice.delete,
                      danger: true,
                      onTap: () => _choice.value = _StopChoice.delete,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              BackupNote(icon: LucideIcons.smartphone, body: m.turnOffNote),
              const SizedBox(height: 16),
              if (choice == _StopChoice.keep)
                _Button(
                  id: 'backup.stopConfirm',
                  label: m.turnOffKeepConfirm,
                  onTap: () => Navigator.pop(context, _StopChoice.keep),
                )
              else
                _Button(
                  id: 'backup.stopConfirm',
                  label: m.turnOffDeleteConfirm,
                  variant: BtnVariant.danger,
                  onTap: () => Navigator.pop(context, _StopChoice.delete),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _Button(
          id: 'backup.stopKeep',
          label: m.stopKeep,
          variant: BtnVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

/// A small heading inside a sheet ("Backed up", "Not backed up").
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 2),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style:
                const TextStyle(fontSize: FontSizes.meta, fontWeight: FontWeight.w700, color: AppColors.textTertiary),
          ),
        ),
      );
}

/// A sheet's body text.
class _Body extends StatelessWidget {
  const _Body(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 12),
        child: Text(
          text,
          style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.55, color: AppColors.textPrimary),
        ),
      );
}

/// A full-width sheet button under its Semantics identifier.
class _Button extends StatelessWidget {
  const _Button({required this.id, required this.label, required this.onTap, this.variant = BtnVariant.primary});

  final String id;
  final String label;
  final VoidCallback? onTap;
  final BtnVariant variant;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: id,
        container: true,
        child: PButton(label, block: true, variant: variant, onTap: onTap),
      );
}

/// One answer of "Automatic backup": its name, and a tick in the app accent
/// when chosen (`BkSettings` sheet `freq`).
class _FrequencyOption extends StatelessWidget {
  const _FrequencyOption({
    required this.id,
    required this.label,
    required this.selected,
    required this.last,
    required this.onTap,
  });

  final String id;
  final String label;
  final bool selected;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: id,
        container: true,
        inMutuallyExclusiveGroup: true,
        checked: selected,
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 14),
            decoration: BoxDecoration(
              border: last ? null : const Border(bottom: BorderSide(color: AppColors.ink100)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: FontSizes.body,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (selected) Icon(LucideIcons.check, size: 18, color: AccentScope.of(context).main),
              ],
            ),
          ),
        ),
      );
}

/// "Daily" / "Weekly" / "Monthly" / "Only when I tap Back up now".
String backupFrequencyName(Messages m, BackupFrequency f) => switch (f) {
      BackupFrequency.daily => m.freqDaily,
      BackupFrequency.weekly => m.freqWeekly,
      BackupFrequency.monthly => m.freqMonthly,
      BackupFrequency.manual => m.freqManual,
    };

/// "iCloud" / "Google Drive".
String backupTargetName(Messages m, BackupTarget t) => switch (t) {
      BackupTarget.icloud => m.targetIcloud,
      BackupTarget.drive => m.targetDrive,
    };

/// Where the backup stands, as one localized line for the screens: the run in
/// flight, the state that needs the user, else when it last ran (never, a
/// time ago, or a warning once it is over a week old).
String backupStatusText(Messages m, SyncStatus s, {required String targetName, BackupProgress? progress}) {
  final line = backupStatusLine(m, s, targetName: targetName, progress: progress);
  if (line != null) return line;
  final at = s.lastSyncedAt;
  if (at == null) return m.statusNever;
  final d = DateTime.now().difference(at);
  String n(int v) => formatBackupCount(m, v);
  final when = d.inMinutes < 1
      ? m.agoNow
      : d.inMinutes < 60
          ? m.agoMinutes(n(d.inMinutes))
          : d.inHours < 24
              ? m.agoHours(n(d.inHours))
              : m.agoDays(n(d.inDays));
  return s.stale ? m.statusStale(when) : m.statusSynced(when);
}

/// The one-line, localized account of where the backup stands, or null when
/// there is nothing to say (idle or synced, which the caller words itself).
/// Never shows [SyncStatus.message]: it is an error class, not copy.
String? backupStatusLine(Messages m, SyncStatus s, {required String targetName, BackupProgress? progress}) {
  if (progress != null && progress.filesTotal > 0) {
    return m.statusProgress(formatBackupCount(m, progress.filesDone), formatBackupCount(m, progress.filesTotal));
  }
  return switch (s.state) {
    SyncState.syncing => m.statusSyncing,
    SyncState.offline when s.message == BackupService.waitingForWifi => m.wifiOnlyTitle,
    SyncState.offline => m.statusOffline,
    SyncState.error when BackupService.signedOut(s) => m.statusSignedOut(targetName),
    SyncState.error when BackupService.notAnswering(s) => m.statusNotAnswering,
    SyncState.error => m.statusError,
    SyncState.quotaFull => m.statusQuotaFull(targetName),
    SyncState.ownedElsewhere => m.statusOwnedElsewhere,
    SyncState.needsPassword => m.statusNeedsPassword,
    SyncState.lowSpace => m.statusLowSpace(formatBackupBytes(int.tryParse(s.message ?? ''), m: m)),
    SyncState.paused => m.statusPaused,
    SyncState.idle || SyncState.synced => null,
  };
}

/// "Remove the backup password?" (`BkSettings` sheet `rmpw`, frame 5.2):
/// what still opens the backup, then the current password to confirm.
/// Pops true once [BackupService.removePassword] took it off; a wrong
/// password says so and changes nothing. The password is never kept.
class _RemovePasswordSheet extends StatefulWidget {
  const _RemovePasswordSheet({required this.m, required this.service});

  final Messages m;
  final BackupService service;

  @override
  State<_RemovePasswordSheet> createState() => _RemovePasswordSheetState();
}

class _RemovePasswordSheetState extends State<_RemovePasswordSheet> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  final _current = TextEditingController();
  final _wrong = ValueNotifier<bool>(false);
  final _busy = ValueNotifier<bool>(false);
  late final Listenable _form = Listenable.merge([_current, _wrong, _busy]);

  @override
  void dispose() {
    _current.dispose();
    _wrong.dispose();
    _busy.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    _busy.value = true;
    try {
      await widget.service.removePassword(_current.text);
      if (mounted) Navigator.pop(context, true);
    } on BackupDecryptException {
      if (!mounted) return;
      _current.clear();
      _wrong.value = true;
    } on Object {
      if (!mounted) return;
      Navigator.pop(context, false);
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(widget.m.backupFailed)));
    } finally {
      if (mounted) _busy.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return BackupSheetFrame(
      title: m.rmPwTitle,
      closeLabel: m.close,
      children: [
        _Body(m.rmPwBody),
        const SizedBox(height: 4),
        Semantics(
          identifier: 'backup.removePasswordCurrent',
          container: true,
          child: BackupPasswordField(
            label: m.rmPwCurrent,
            controller: _current,
            showLabel: m.pwShow,
            hideLabel: m.pwHide,
          ),
        ),
        ListenableBuilder(
          listenable: _form,
          builder: (_, __) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_wrong.value)
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 6),
                  child: Semantics(
                    liveRegion: true,
                    child: Row(
                      children: [
                        const Icon(LucideIcons.circleAlert, size: 15, color: AppColors.danger),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            m.rmPwWrong,
                            style: const TextStyle(
                              fontSize: FontSizes.bodySm,
                              fontWeight: FontWeight.w600,
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Semantics(
                identifier: 'backup.removePasswordConfirm',
                container: true,
                child: PButton(
                  m.passwordRemove,
                  block: true,
                  size: BtnSize.lg,
                  loading: _busy.value,
                  onTap: _current.text.length < kMinBackupPasswordLength || _busy.value
                      ? null
                      : () => unawaited(_remove()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _Button(
          id: 'backup.removePasswordKeep',
          label: m.rmPwKeep,
          variant: BtnVariant.ghost,
          onTap: () => Navigator.pop(context, false),
        ),
      ],
    );
  }
}
