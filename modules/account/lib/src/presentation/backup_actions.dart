import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'i18n/i18n.dart';
import 'widgets/backup_password_sheet.dart';

/// Route name of the restore flow. The flow lives in the app, which registers
/// a route under this name wherever these screens are hosted.
const kBackupRestoreRoute = 'account.backup.restore';

/// Opens the restore flow (which also finishes a restore cut short).
void openBackupRestore(BuildContext context) => GoRouter.maybeOf(context)?.pushNamed(kBackupRestoreRoute);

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
        _analytics = ref.read(analyticsLoggerProvider),
        _status = ref.read(syncStatusProvider.notifier);

  final BuildContext context;
  final Messages m;
  final void Function(BuildContext) _openRestore;
  final void Function({required bool migrating})? onBusy;
  final BackupService _service;
  final BackupPrefs _prefs;
  final AnalyticsLogger _analytics;
  final SyncStatusNotifier _status;

  String targetName(BackupTarget t) => backupTargetName(m, t);

  void _say(String text) {
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Turns backup on with [target]. A paused backup is only replaced after
  /// the user was offered the restore. Google Drive then asks for its
  /// permission, and the password comes next; cancelling either leaves
  /// backup as it was (nothing saved). Returns whether backup is now on; the
  /// first run continues in the background.
  Future<bool> turnOn(BackupTarget target) async {
    final service = _service;
    final wasPaused = await service.isPaused();
    if (!context.mounted) return false;
    if (wasPaused) {
      final choice = await _askReplace();
      if (choice == null || !context.mounted) return false;
      if (choice == _Replace.restore) {
        _openRestore(context);
        return false;
      }
    }
    if (!await _connect(target) || !context.mounted) return false;
    final required = service.passwordRequiredFor(target);
    final password = await showBackupPasswordSheet(context, required: required, m: m);
    if (required && password == null) return false;
    if (!context.mounted) return false;
    final prefs = _prefs;
    onBusy?.call(migrating: false);
    await prefs.setTarget(target);
    await prefs.setEnabled(true);
    _analytics.logEvent('backup_enabled', props: {'target': target.name}, key: true);
    // The first run can take minutes: it goes on in the background and the
    // status and progress providers report it.
    unawaited(_firstRun(service, password: password, resume: wasPaused));
    return true;
  }

  Future<void> _firstRun(BackupService service, {required String? password, required bool resume}) async {
    try {
      if (password != null) {
        await service.setPassword(password);
        await _prefs.setPasswordSet(true);
      }
      if (resume) {
        await service.resume();
      } else if (password == null) {
        await service.flush(manual: true);
      }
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
    final deleteOld = await _askDeleteOld(from);
    if (deleteOld == null || !context.mounted) return;
    if (!await _connect(to) || !context.mounted) return;
    final service = _service;
    // The backup key is shared by every target (the same backup carries on
    // in [to]), so a password set now, while the old target is current, wraps
    // the key the new copy is written with too.
    if (service.passwordRequiredFor(to) && !prefs.passwordSet) {
      final password = await showBackupPasswordSheet(context, required: true, m: m);
      if (password == null || !context.mounted) return;
      await service.setPassword(password);
      await prefs.setPasswordSet(true);
    }
    onBusy?.call(migrating: true);
    try {
      final result = await service.switchTarget(to, deleteOld: deleteOld);
      if (!result.switched) return _say(m.switchFailed);
      await prefs.setTarget(to);
      if (result.oldDeletedForErasure) _say(m.erasedOld(targetName(from)));
    } on Object {
      _say(m.switchFailed);
    }
  }

  /// Asks Google Drive's permission again (it was never granted, or was
  /// revoked), then backs up.
  Future<void> connectDrive() async {
    if (!await _connect(BackupTarget.drive)) return;
    try {
      await _service.flush(manual: true);
    } on Object {
      _say(m.backupFailed);
    }
  }

  /// [BackupService.connect], telling the user when it did not happen.
  Future<bool> _connect(BackupTarget target) async {
    final ok = await _service.connect(target);
    if (!ok) _say(m.driveNotConnected);
    return ok;
  }

  /// Confirms, then stops backing up, offering to delete the cloud copy too.
  Future<void> turnOff() async {
    final prefs = _prefs;
    final target = prefs.target;
    final stop = await _confirm(
      title: m.stopTitle,
      body: m.stopBody(targetName(target)),
      confirm: m.stopConfirm,
      cancel: m.cancel,
      destructive: true,
    );
    if (stop != true || !context.mounted) return;
    final deleteToo = await _confirm(
      title: m.deleteBackupTitle(targetName(target)),
      body: m.stopDeleteBody(targetName(target)),
      confirm: m.deleteBackupConfirm,
      cancel: m.keep,
      destructive: true,
      cancelReturns: false,
    );
    await prefs.setEnabled(false);
    if (deleteToo == true) await _deleteBackup(target);
  }

  /// Confirms, then deletes the backup in the current target. The data on the
  /// phone is untouched.
  Future<void> deleteBackup() async {
    final target = _prefs.target;
    final ok = await _confirm(
      title: m.deleteBackupTitle(targetName(target)),
      body: m.deleteBackupBody,
      confirm: m.deleteBackupConfirm,
      cancel: m.cancel,
      destructive: true,
    );
    if (ok == true) await _deleteBackup(target);
  }

  Future<void> _deleteBackup(BackupTarget target) async {
    try {
      await _service.deleteBackup();
      await _prefs.setPasswordSet(false);
      _say(m.deleteBackupDone);
    } on Object {
      _say(m.backupFailed);
    }
  }

  /// Sets, changes or (with null) removes the backup password.
  Future<void> setPassword({required bool remove}) async {
    final prefs = _prefs;
    if (remove) {
      try {
        await _service.setPassword(null);
        await prefs.setPasswordSet(false);
        _say(m.passwordRemoved);
      } on Object {
        _say(m.backupFailed);
      }
      return;
    }
    final password = await showBackupPasswordSheet(
      context,
      required: _service.passwordRequiredFor(prefs.target),
      m: m,
    );
    if (password == null || !context.mounted) return;
    try {
      await _service.setPassword(password);
      await prefs.setPasswordSet(true);
      _say(m.passwordSaved);
    } on Object {
      _say(m.backupFailed);
    }
  }

  /// Backs up now and reports what really happened: complete only when a run
  /// finished, otherwise the state it ended in.
  Future<void> backUpNow() async {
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

  Future<_Replace?> _askReplace() async {
    final at = _status.current.lastSyncedAt;
    final date = at == null ? '' : MaterialLocalizations.of(context).formatMediumDate(at.toLocal());
    return showDialog<_Replace>(
      context: context,
      routeSettings: const RouteSettings(name: 'backup/replace_confirm'),
      builder: (ctx) => AlertDialog(
        title: Text(m.replaceTitle),
        content: Text(m.replaceBody(date)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, _Replace.restore), child: Text(m.backupRestore)),
          TextButton(onPressed: () => Navigator.pop(ctx, _Replace.replace), child: Text(m.replaceConfirm)),
        ],
      ),
    );
  }

  /// "Delete the backup in X?" with Keep / Delete; null when dismissed.
  Future<bool?> _askDeleteOld(BackupTarget target) => _confirm(
        title: m.deleteBackupTitle(targetName(target)),
        body: m.switchDeleteBody,
        confirm: m.deleteBackupConfirm,
        cancel: m.keep,
        destructive: true,
        cancelReturns: false,
      );

  /// A two-button dialog. [cancel] returns [cancelReturns] (null: abort the
  /// whole flow), [confirm] returns true.
  Future<bool?> _confirm({
    required String title,
    required String body,
    required String confirm,
    required String cancel,
    bool destructive = false,
    bool? cancelReturns,
  }) =>
      showDialog<bool>(
        context: context,
        routeSettings: const RouteSettings(name: 'backup/confirm'),
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, cancelReturns), child: Text(cancel)),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: destructive ? TextButton.styleFrom(foregroundColor: AppColors.danger) : null,
              child: Text(confirm),
            ),
          ],
        ),
      );
}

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
  final when = d.inMinutes < 1
      ? m.agoNow
      : d.inMinutes < 60
          ? m.agoMinutes('${d.inMinutes}')
          : d.inHours < 24
              ? m.agoHours('${d.inHours}')
              : m.agoDays('${d.inDays}');
  return s.stale ? m.statusStale(when) : m.statusSynced(when);
}

/// The one-line, localized account of where the backup stands, or null when
/// there is nothing to say (idle or synced, which the caller words itself).
/// Never shows [SyncStatus.message]: it is an error class, not copy.
String? backupStatusLine(Messages m, SyncStatus s, {required String targetName, BackupProgress? progress}) {
  if (progress != null && progress.filesTotal > 0) {
    return m.statusProgress('${progress.filesDone}', '${progress.filesTotal}');
  }
  return switch (s.state) {
    SyncState.syncing => m.statusSyncing,
    SyncState.offline => m.statusOffline,
    SyncState.error => m.statusError,
    SyncState.quotaFull => m.statusQuotaFull(targetName),
    SyncState.ownedElsewhere => m.statusOwnedElsewhere,
    SyncState.needsPassword => m.statusNeedsPassword,
    SyncState.lowSpace => m.statusLowSpace(formatBackupBytes(int.tryParse(s.message ?? ''))),
    SyncState.paused => m.statusPaused,
    SyncState.idle || SyncState.synced => null,
  };
}

/// "1.2 GB" / "340 MB" for the free-up message (empty when unknown).
String formatBackupBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  const mb = 1 << 20;
  const gb = 1 << 30;
  return bytes >= gb ? '${(bytes / gb).toStringAsFixed(1)} GB' : '${(bytes / mb).ceil()} MB';
}
