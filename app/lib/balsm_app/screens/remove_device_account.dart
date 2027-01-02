import 'dart:async';

import 'package:account/account.dart' show BackupNote, BackupTone, accountStrings;
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../auth/device_account_remover.dart';
import '../backup/backup_wiring.dart' show keptBackupIdProvider;
import '../kit.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_question.dart';
import '../own_sync/ui/own_sync_words.dart';
import '../routes.dart';
import '../widgets/backup_step.dart';
import 'backup_host.dart';
import 'restore_flow.dart';

/// Asks before removing a device-only account from this phone.
///
/// From Profile it is one confirmation. From Unlock's "Forgot password?
/// Start over" ([forgotPassword]) it is two: first what losing the password
/// means for the data, then the same removal confirmation as Profile.
/// True only when every step was confirmed explicitly.
Future<bool> confirmRemoveDeviceAccount(BuildContext context, PatientAppState s, {bool forgotPassword = false}) async {
  final a = s.strings.auth;
  if (forgotPassword) {
    final first = await showAppSheet<bool>(
      context,
      name: 'auth/remove_device_forgot',
      builder: (_) => _ConfirmSheet(
        s: s,
        title: a.unlock_forgot,
        body: a.unlock_forgot_confirm_body,
        confirm: a.remove_device_confirm_btn,
      ),
    );
    if (first != true || !context.mounted) return false;
  }
  final ok = await showAppSheet<bool>(
    context,
    name: 'auth/remove_device_confirm',
    builder: (_) => _ConfirmSheet(
      s: s,
      title: a.remove_device_confirm_title,
      body: a.remove_device_confirm_body,
      confirm: a.remove_device_confirm_btn,
    ),
  );
  return ok == true;
}

/// How long the guard waits for the keychain and the cloud.
const _discoverTimeout = Duration(seconds: 8);

enum _GuardChoice { restore, remove }

/// Asked right before a device-only account is removed (Profile's "Remove
/// from this phone" and Unlock's "Start over") when this phone has a cloud
/// backup (the key vault holds one, or the default cloud lists one).
///
/// From Profile (`backup.jsx` BkGuardRemove): "Back up now, then remove"
/// (offered while backup is on) runs a backup and goes ahead only once it
/// finished; "Remove without backing up" goes ahead as is. Back: false.
///
/// From Unlock's "Start over" ([onLockedRestore], the password is lost;
/// BkGuardForgot): "Erase Balsm, then restore from backup" opens the restore
/// flow, which replaces the locked account (the restored account gets a new
/// password) and hands [onLockedRestore] how it ended; nothing is removed
/// here (false). "Erase this phone and start fresh" goes ahead.
///
/// Either way, going ahead pauses automatic backups first, so the emptied
/// phone never overwrites the backup; if the pause fails nothing is removed,
/// and a message says so.
/// No backup: true, nothing asked.
Future<bool> guardRemovalWithBackup(
  BuildContext context,
  WidgetRef ref, {
  Future<void> Function(RestoreExit? exit)? onLockedRestore,
}) async {
  final s = AppScope.of(context);
  final rootNav = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final lookup = _backupOnRecord(ref);
  // The backup card's date and size come from the account module's copy,
  // whose Arabic is a deferred library: load it while the spinner shows.
  final copy = accountStrings.loadFor(Locale(s.lang.value));
  // Looking can take a few seconds (keychain and cloud): say so.
  // Pushed now (showDialog pushes synchronously), popped below once the
  // lookup is done; it cannot be dismissed in between.
  final checking = showDialog<void>(
    context: context,
    barrierDismissible: false,
    routeSettings: const RouteSettings(name: 'auth/remove_device_checking_backup'),
    builder: (_) => const PopScope(canPop: false, child: _CheckingBackup()),
  );
  final backup = await lookup;
  try {
    await copy;
  } on Object {
    // The card's date and size fall back to English.
  }
  if (rootNav.mounted) rootNav.pop();
  await checking;
  if (backup == null) return true;
  if (!context.mounted) return false;
  final service = ref.read(backupServiceProvider);
  final status = ref.read(syncStatusProvider.notifier);
  final forgot = onLockedRestore != null;
  // Backs up and says whether a run really finished.
  Future<bool> backUp() async {
    final started = DateTime.now().subtract(const Duration(seconds: 1));
    try {
      await service.flush(manual: true);
    } on Object {
      return false;
    }
    final now = status.current;
    return now.state == SyncState.synced && (now.lastSyncedAt?.isAfter(started) ?? false);
  }

  final choice = await Navigator.of(context).push<_GuardChoice>(
    MaterialPageRoute<_GuardChoice>(
      settings: const RouteSettings(name: 'auth/remove_device_backup'),
      builder: (_) => Directionality(
        textDirection: s.dir,
        child: _GuardPage(
          s: s,
          target: s.backup.target,
          header: backup.header,
          forgot: forgot,
          backUp: !forgot && s.backup.active ? backUp : null,
        ),
      ),
    ),
  );
  switch (choice) {
    case _GuardChoice.restore:
      if (!context.mounted) return false;
      if (onLockedRestore == null) {
        openBackupRestoreFlow(context);
        return false;
      }
      final exit = await openRestoreFlow(context, replaceExisting: true, replaceLockedAccount: true);
      await onLockedRestore(exit);
      return false;
    case _GuardChoice.remove:
      try {
        await service.pauseAutomatic();
      } on Object {
        // Without the pause the next backup could replace the patient's
        // backup with an empty phone: do not remove.
        messenger?.showSnackBar(SnackBar(content: Text(s.strings.restore.guard_pause_failed)));
        return false;
      }
      return true;
    case null:
      return false;
  }
}

/// While sync is on: whether the synced copy goes too. Null when the patient
/// left; false, nothing asked, without sync.
Future<bool?> askAboutSyncedCopy(BuildContext context, WidgetRef ref, PatientAppState s) async {
  final cloud = ref.read(ownSyncProvider).clouds.keys.firstOrNull;
  if (cloud == null) return false;
  final t = s.strings.own_sync;
  return askOwnSync<bool>(
    context,
    s,
    title: t.ac_rm_title(s.cloudName(cloud)),
    body: t.ac_rm_body,
    answers: [
      (id: 'keep', label: t.ac_rm_keep, value: false, variant: BtnVariant.secondary),
      (id: 'delete', label: t.ac_rm_delete, value: true, variant: BtnVariant.danger),
    ],
    cancel: t.cl_cancel,
  );
}

/// This phone's backup, if any: `header` is the backup the key vault names
/// (else the newest listed), null when the cloud does not list it.
Future<({ManifestHeader? header})?> _backupOnRecord(WidgetRef ref) async {
  Future<String?> keptId() async {
    try {
      return await ref.read(keptBackupIdProvider)().timeout(_discoverTimeout);
    } on Object {
      return null;
    }
  }

  Future<List<BackupCandidate>> listed() async {
    try {
      return await ref.read(restoreEngineProvider).discover().timeout(_discoverTimeout);
    } on Object {
      return const [];
    }
  }

  final (kept, found) = await (keptId(), listed()).wait;
  if (kept == null && found.isEmpty) return null;
  final match = kept == null ? found.firstOrNull : found.where((c) => c.backupId == kept).firstOrNull;
  return (header: match?.header);
}

/// Removes the device-only account (see [DeviceAccountRemover]) and returns
/// to Welcome. False if the removal failed; nothing is shown about why (the
/// error could carry storage details), and the caller lets the patient retry.
Future<bool> removeDeviceAccount(WidgetRef ref, PatientAppState s, {bool deletesSyncedCopy = false}) async {
  try {
    await ref.read(deviceAccountRemoverProvider).remove(deletesSyncedCopy: deletesSyncedCopy);
  } on Object catch (_) {
    return false;
  }
  s
    ..resetForSignOut()
    ..setAccountMode(AccountMode.online)
    ..go(AppRoutes.welcome);
  return true;
}

/// Signs a device-only account out by locking the app: back to Unlock, which
/// is where every cold start of this account opens. Nothing is deleted, the
/// server is never called, and the password set on this device opens it
/// again (#122). The session and the patient's own preferences stay, so it is
/// the same account that unlocks; only the tab goes back to Home.
void lockDeviceAccount(PatientAppState s) {
  s
    ..setTab(AppTab.home)
    ..go(AppRoutes.unlock);
}

/// The spinner while this phone's backup is looked for.
class _CheckingBackup extends StatelessWidget {
  const _CheckingBackup();

  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          container: true,
          liveRegion: true,
          label: AppScope.of(context).strings.common.loading,
          child: const CircularProgressIndicator(),
        ),
      );
}

/// Pops `true` only on the explicit destructive button.
class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({required this.s, required this.title, required this.body, required this.confirm});
  final PatientAppState s;
  final String title;
  final String body;
  final String confirm;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          const SheetGrab(),
          const SizedBox(height: 16),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, sheetBottomInset(context, base: 24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary, height: 1.5),
                ),
                const SizedBox(height: 20),
                PButton(
                  confirm,
                  variant: BtnVariant.danger,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: () => Navigator.pop(context, true),
                ),
                const SizedBox(height: 8),
                PButton(
                  s.strings.common.cancel,
                  variant: BtnVariant.secondary,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: () => Navigator.pop(context, false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// BkGuardRemove (from Profile) / BkGuardForgot (from Unlock): the backup
/// this phone has, and the ways on. Pops a [_GuardChoice]; Back pops null.
class _GuardPage extends StatefulWidget {
  const _GuardPage({required this.s, required this.target, required this.header, required this.forgot, this.backUp});

  final PatientAppState s;
  final BackupTarget target;
  final ManifestHeader? header;
  final bool forgot;

  /// Backs up now and says whether it finished; null when backup is off
  /// (there is nothing to back up with).
  final Future<bool> Function()? backUp;

  @override
  State<_GuardPage> createState() => _GuardPageState();
}

class _GuardPageState extends State<_GuardPage> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  final _busy = ValueNotifier<bool>(false);
  final _failed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _busy.dispose();
    _failed.dispose();
    super.dispose();
  }

  Future<void> _backUpFirst(Future<bool> Function() backUp) async {
    _busy.value = true;
    _failed.value = false;
    final done = await backUp();
    if (!mounted) return;
    _busy.value = false;
    if (done) return Navigator.pop(context, _GuardChoice.remove);
    _failed.value = true;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final r = s.strings.restore;
    final cloud = backupCloudName(s, widget.target);
    final backUp = widget.backUp;
    return ValueListenableBuilder<bool>(
      valueListenable: _busy,
      builder: (context, busy, _) => PopScope(
        // A backup under way finishes before anything else is decided.
        canPop: !busy,
        child: BackupStep(
          s: s,
          onBack: busy ? null : () => Navigator.maybePop(context),
          foot: widget.forgot
              ? [
                  BackupStepButton(
                    s: s,
                    id: 'backup.guardRestore',
                    label: r.forgot_restore,
                    icon: LucideIcons.cloudDownload,
                    onTap: () => Navigator.pop(context, _GuardChoice.restore),
                  ),
                  BackupStepButton(
                    s: s,
                    id: 'backup.guardErase',
                    label: r.forgot_erase,
                    variant: BtnVariant.ghost,
                    color: AppColors.danger,
                    onTap: () => Navigator.pop(context, _GuardChoice.remove),
                  ),
                ]
              : [
                  if (backUp != null)
                    BackupStepButton(
                      s: s,
                      id: 'backup.guardBackUpFirst',
                      label: busy ? r.guard_backing_up : r.guard_backup_first,
                      icon: busy ? null : LucideIcons.refreshCw,
                      loading: busy,
                      onTap: () => unawaited(_backUpFirst(backUp)),
                    ),
                  BackupStepButton(
                    s: s,
                    id: 'backup.guardRemove',
                    label: r.guard_remove,
                    variant: BtnVariant.ghost,
                    color: AppColors.danger,
                    onTap: busy ? null : () => Navigator.pop(context, _GuardChoice.remove),
                  ),
                ],
          children: [
            BackupHero(icon: widget.forgot ? LucideIcons.lockKeyhole : LucideIcons.userRoundX),
            BackupStepHeading(
              s: s,
              title: widget.forgot ? r.forgot_title : r.guard_title,
              body: widget.forgot ? r.forgot_body : r.guard_body,
            ),
            BackupFoundCard(s: s, target: widget.target, header: widget.header),
            if (!widget.forgot) ...[
              ValueListenableBuilder<bool>(
                valueListenable: _failed,
                builder: (context, failed, _) => failed
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(top: 14),
                        child: BackupNote(
                          icon: Icons.warning_amber_rounded,
                          tone: BackupTone.warn,
                          body: r.guard_backup_failed,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(2, 14, 2, 0),
                child: Text(r.guard_stays(cloud), style: Typo.meta(ar: s.rtl)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
