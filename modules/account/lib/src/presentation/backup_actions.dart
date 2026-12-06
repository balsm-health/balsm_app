import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'backup_format.dart';
import 'i18n/i18n.dart';
import 'widgets/backup_password_sheet.dart';
import 'widgets/backup_ui.dart';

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
    final service = _service;
    final deleteOld = await _askMove(from, to, askPassword: service.passwordRequiredFor(to) && !prefs.passwordSet);
    if (deleteOld == null || !context.mounted) return;
    if (!await _connect(to) || !context.mounted) return;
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
    final stop = await _sheet<bool>(
      'backup/stop',
      (ctx) => BackupSheetFrame(
        title: m.stopTitle,
        closeLabel: m.close,
        children: [
          _Body(m.stopBody(targetName(target))),
          BackupNote(icon: LucideIcons.triangleAlert, tone: BackupTone.warn, body: m.stopNote),
          const SizedBox(height: 16),
          _Button(id: 'backup.stopConfirm', label: m.stopConfirm, onTap: () => Navigator.pop(ctx, true)),
          const SizedBox(height: 8),
          _Button(id: 'backup.stopKeep', label: m.stopKeep, variant: BtnVariant.ghost, onTap: () => Navigator.pop(ctx)),
        ],
      ),
    );
    if (stop != true || !context.mounted) return;
    final deleteToo = await _sheet<bool>(
      'backup/stop_delete',
      (ctx) => BackupSheetFrame(
        title: m.deleteBackupTitle(targetName(target)),
        closeLabel: m.close,
        danger: true,
        children: [
          _Body(m.stopDeleteBody(targetName(target))),
          const SizedBox(height: 4),
          _Button(
            id: 'backup.stopDeleteConfirm',
            label: m.deleteBackupConfirm,
            variant: BtnVariant.danger,
            onTap: () => Navigator.pop(ctx, true),
          ),
          const SizedBox(height: 8),
          _Button(
            id: 'backup.stopDeleteKeep',
            label: m.keep,
            variant: BtnVariant.ghost,
            onTap: () => Navigator.pop(ctx, false),
          ),
        ],
      ),
    );
    await prefs.setEnabled(false);
    if (deleteToo == true) await _deleteBackup(target);
  }

  /// "Disconnect `<cloud>`?" for the cloud that holds the backup: backup stops,
  /// the last backup stays there (restorable, deletable later), anything
  /// syncing to it stops, and this phone keeps everything. The same as
  /// stopping without deleting: nothing in the cloud is deleted. Returns
  /// whether it was disconnected.
  Future<bool> disconnect() async {
    final prefs = _prefs;
    final target = prefs.target;
    final where = targetName(target);
    final ok = await _sheet<bool>(
      'backup/disconnect',
      (ctx) => BackupSheetFrame(
        title: m.disconnectTitle(where),
        closeLabel: m.close,
        icon: BackupCloudIcon(target: target, size: 32),
        children: [
          BackupIconLine(icon: LucideIcons.cloudOff, text: m.disconnectLineBackup(where)),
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
    await prefs.setEnabled(false);
    return true;
  }

  /// Confirms, then deletes the backup in the current target. The data on the
  /// phone is untouched.
  Future<void> deleteBackup() async {
    final target = _prefs.target;
    final ok = await _sheet<bool>('backup/delete', (_) => _DeleteSheet(m: m, where: targetName(target)));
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
      final sure = await _sheet<bool>(
        'backup/remove_password',
        (ctx) => BackupSheetFrame(
          title: m.rmPwTitle,
          closeLabel: m.close,
          children: [
            _Body(m.rmPwBody),
            const SizedBox(height: 4),
            _Button(
              id: 'backup.removePasswordConfirm',
              label: m.passwordRemove,
              onTap: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 8),
            _Button(
              id: 'backup.removePasswordKeep',
              label: m.rmPwKeep,
              variant: BtnVariant.ghost,
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      );
      if (sure != true || !context.mounted) return;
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
      change: prefs.passwordSet,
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

  /// After another phone took the backup over: leaves its backup alone and
  /// starts this phone's own.
  Future<void> backUpSeparately() async {
    try {
      await _service.backUpSeparately();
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
    final date = at == null ? '' : formatBackupDate(m, at);
    return _sheet<_Replace>(
      'backup/replace_confirm',
      (ctx) => BackupSheetFrame(
        title: m.replaceTitle,
        closeLabel: m.close,
        children: [
          _Body(m.replaceBody(date)),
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
  /// is complete (the design's one-place rule), false keeps it; null when
  /// cancelled or dismissed.
  Future<bool?> _askMove(BackupTarget from, BackupTarget to, {required bool askPassword}) => _sheet<bool>(
        'backup/move',
        (ctx) => BackupSheetFrame(
          title: m.moveTitle(targetName(to)),
          closeLabel: m.close,
          icon: BackupCloudIcon(target: to, size: 32),
          children: [
            BackupIconLine(icon: LucideIcons.cloudUpload, text: m.moveLineFresh(targetName(to))),
            BackupIconLine(icon: LucideIcons.trash2, text: m.moveLineDeleteOld(targetName(from))),
            if (askPassword) BackupIconLine(icon: LucideIcons.keyRound, text: m.moveLinePassword(targetName(to))),
            const SizedBox(height: 6),
            _Button(id: 'backup.moveConfirm', label: m.moveConfirm, onTap: () => Navigator.pop(ctx, true)),
            const SizedBox(height: 8),
            _Button(
              id: 'backup.moveKeepOld',
              label: m.moveKeepOld,
              variant: BtnVariant.secondary,
              onTap: () => Navigator.pop(ctx, false),
            ),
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
        BackupIconLine(icon: LucideIcons.triangleAlert, text: m.deleteLineStaysOn),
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
    SyncState.offline => m.statusOffline,
    SyncState.error => m.statusError,
    SyncState.quotaFull => m.statusQuotaFull(targetName),
    SyncState.ownedElsewhere => m.statusOwnedElsewhere,
    SyncState.needsPassword => m.statusNeedsPassword,
    SyncState.lowSpace => m.statusLowSpace(formatBackupBytes(int.tryParse(s.message ?? ''), m: m)),
    SyncState.paused => m.statusPaused,
    SyncState.idle || SyncState.synced => null,
  };
}
