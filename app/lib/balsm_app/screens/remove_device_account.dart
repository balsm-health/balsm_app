import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../auth/device_account_remover.dart';
import '../backup/backup_wiring.dart' show keptBackupIdProvider;
import '../kit.dart';
import '../routes.dart';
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
/// from this phone" and Unlock's "Start over"): when this phone has a cloud
/// backup (the key vault holds one, or the default cloud lists one), offers
/// to restore it instead.
///
/// - Restore from backup: opens the restore flow; nothing is removed (false).
///   With [onLockedRestore] (Unlock's "Start over", whose password is lost)
///   the flow replaces the locked account: the restored account gets a new
///   password, and [onLockedRestore] gets how the flow ended.
/// - Remove anyway: pauses automatic backups first, so the emptied phone
///   never overwrites the backup, then lets the removal go ahead (true).
/// - Cancel: false.
///
/// No backup: true, nothing asked.
Future<bool> guardRemovalWithBackup(
  BuildContext context,
  WidgetRef ref, {
  Future<void> Function(RestoreExit? exit)? onLockedRestore,
}) async {
  final s = AppScope.of(context);
  final lookup = _backupOnRecord(ref);
  // Looking can take a few seconds (keychain and cloud): say so.
  // Pushed now (showDialog pushes synchronously), popped below once the
  // lookup is done; it cannot be dismissed in between.
  final checking = showDialog<void>(
    context: context,
    barrierDismissible: false,
    routeSettings: const RouteSettings(name: 'auth/remove_device_checking_backup'),
    builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
  );
  final backup = await lookup;
  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  await checking;
  if (backup == null) return true;
  if (!context.mounted) return false;
  final date = backup.date;
  final choice = await showAppSheet<_GuardChoice>(
    context,
    name: 'auth/remove_device_backup',
    builder: (_) => _GuardSheet(
      s: s,
      title: date == null
          ? s.strings.restore.guard_title_nodate
          : s.strings.restore.guard_title(MaterialLocalizations.of(context).formatFullDate(date.toLocal())),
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
        await ref.read(backupServiceProvider).pauseAutomatic();
      } on Object {
        // Without the pause the next backup could replace the patient's
        // backup with an empty phone: do not remove.
        return false;
      }
      return true;
    case null:
      return false;
  }
}

/// This phone's backup, if any: `date` is when the backup the key vault
/// names (else the newest listed) was written, null when unknown.
Future<({DateTime? date})?> _backupOnRecord(WidgetRef ref) async {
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
  return (date: match?.header.createdAt);
}

/// Removes the device-only account (see [DeviceAccountRemover]) and returns
/// to Welcome. False if the removal failed; nothing is shown about why (the
/// error could carry storage details), and the caller lets the patient retry.
Future<bool> removeDeviceAccount(WidgetRef ref, PatientAppState s) async {
  try {
    await ref.read(deviceAccountRemoverProvider).remove();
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
                Text(body, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textTertiary, height: 1.5)),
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

/// "You have a backup from (date)": Restore / Remove anyway / Cancel.
class _GuardSheet extends StatelessWidget {
  const _GuardSheet({required this.s, required this.title});
  final PatientAppState s;
  final String title;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.fromSTEB(20, 10, 20, sheetBottomInset(context, base: 24)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetGrab(),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(title, style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 8),
            Text(r.guard_body, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textTertiary, height: 1.5)),
            const SizedBox(height: 20),
            PButton(
              r.entry_restore,
              block: true,
              accent: s.accent,
              ar: s.rtl,
              onTap: () => Navigator.pop(context, _GuardChoice.restore),
            ),
            const SizedBox(height: 8),
            PButton(
              r.guard_remove,
              variant: BtnVariant.danger,
              block: true,
              accent: s.accent,
              ar: s.rtl,
              onTap: () => Navigator.pop(context, _GuardChoice.remove),
            ),
            const SizedBox(height: 8),
            PButton(
              s.strings.common.cancel,
              variant: BtnVariant.secondary,
              block: true,
              accent: s.accent,
              ar: s.rtl,
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
