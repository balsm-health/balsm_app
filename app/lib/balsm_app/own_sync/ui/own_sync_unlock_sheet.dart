import 'dart:async';

import 'package:account/account.dart'
    show BackupPasswordField, accountMessagesOf, accountStrings, showBackupPasswordSheet;
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/storage_sheet_parts.dart';
import '../own_sync_controller.dart';
import 'own_sync_only_there.dart';
import 'own_sync_question.dart';
import 'own_sync_scan_code_sheet.dart';
import 'own_sync_words.dart';

/// "Enter your password to sync": this phone has no key for the copy.
Future<void> showOwnSyncUnlock(BuildContext context, PatientAppState s, StorageTarget cloud) async {
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    name: 'own_sync/unlock',
    textDirection: s.dir,
    accent: s.accent,
    builder: (_) => _UnlockSheet(s: s, cloud: cloud),
  );
}

/// A new password for the synced data, and for the backup when it is on.
/// Null when the patient left.
Future<String?> askNewOwnSyncPassword(BuildContext context, PatientAppState s, {bool change = false}) async {
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return null;
  return showBackupPasswordSheet(
    context,
    required: true,
    change: change,
    m: accountMessagesOf(s.lang.value),
    accent: s.accent,
    body: s.strings.own_sync.on_pw_new_body,
  );
}

/// Keeps [password] as the one password of backup and sync.
Future<void> keepOwnSyncPassword(WidgetRef ref, PatientAppState s, String password) async {
  // Setting the backup's tells sync as well.
  if (!s.backup.active) return ref.read(ownSyncProvider.notifier).passwordChanged(password);
  await ref.read(backupServiceProvider).setPassword(password);
  await s.backup.setPasswordSet(true);
}

/// "Start again": a new copy with a new key, after asking and with a
/// password. False when the patient left.
///
/// [isNewKey]: the patient asked for it because someone else may have a device,
/// so the key stays on this one. False when the former copy is gone, or may be
/// in another account: there the key is shared as before.
Future<bool> startOwnSyncAgain(
  BuildContext context,
  WidgetRef ref,
  PatientAppState s,
  StorageTarget cloud, {
  bool isNewKey = true,
}) async {
  final t = s.strings.own_sync;
  final controller = ref.read(ownSyncProvider.notifier);
  final goesOn = await askOwnSync<bool>(
    context,
    s,
    title: isNewKey ? t.cl_new_key : t.at_gone_btn,
    body: isNewKey ? t.cl_new_key_body : t.at_not_found_again,
    answers: [(id: 'again', label: t.cl_new_key_btn, value: true, variant: BtnVariant.primary)],
    cancel: t.cl_cancel,
  );
  if (goesOn != true || !context.mounted) return false;
  final password = await askNewOwnSyncPassword(context, s);
  if (password == null) return false;
  if (!context.mounted) return false;
  final isDone = await askingAboutFiles(
    context,
    s,
    cloud,
    ({required losesFiles}) => controller.startAgain(
      cloud,
      password: password,
      losesFiles: losesFiles,
      keepsKeyHere: isNewKey,
    ),
    canGetFirst: ref.read(ownSyncProvider).mayStillGetFiles(cloud),
  );
  if (!isDone) return false;
  if (context.mounted && s.backup.active) await keepOwnSyncPassword(ref, s, password);
  return true;
}

class _UnlockSheet extends ConsumerStatefulWidget {
  const _UnlockSheet({required this.s, required this.cloud});
  final PatientAppState s;
  final StorageTarget cloud;

  @override
  ConsumerState<_UnlockSheet> createState() => _UnlockSheetState();
}

class _UnlockSheetState extends ConsumerState<_UnlockSheet> {
  final _password = TextEditingController();
  final _view = ValueNotifier<({bool isBusy, String? error})>((isBusy: false, error: null));

  PatientAppState get s => widget.s;

  @override
  void dispose() {
    _password.dispose();
    _view.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final t = s.strings.own_sync;
    final controller = ref.read(ownSyncProvider.notifier);
    _view.value = (isBusy: true, error: null);
    String? error;
    try {
      final header = (await controller.copyInUse(widget.cloud))?.header;
      if (header == null) throw const SyncStoreFailedException();
      if (header.password != null) {
        final keys = await header.openWithPassword(_password.text);
        if (mounted) Navigator.pop(context);
        return await controller.unlock(widget.cloud, keys);
      }
      error = t.jo_no_password;
    } on SyncWrongKeyException {
      error = t.jo_pw_wrong;
    } on Object catch (e) {
      error = s.cloudError(e, widget.cloud);
    }
    if (mounted) _view.value = (isBusy: false, error: error);
  }

  Future<void> _scan() async {
    final controller = ref.read(ownSyncProvider.notifier);
    final setId = ref.read(ownSyncProvider).clouds[widget.cloud]?.setId;
    if (setId == null) return;
    final keys = await scanOwnSyncCode(context, s, widget.cloud, setId: setId);
    if (keys == null || !mounted) return;
    Navigator.pop(context);
    await controller.unlock(widget.cloud, keys);
  }

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final m = accountMessagesOf(s.lang.value);
    return ListenableBuilder(
      listenable: _view,
      builder: (context, _) => Padding(
        padding: EdgeInsetsDirectional.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: StorageSheetChrome(
          s: s,
          icon: LucideIcons.keyRound,
          title: t.at_open_title,
          footer: ListenableBuilder(
            listenable: _password,
            builder: (_, __) => Semantics(
              identifier: 'ownSync.open',
              container: true,
              child: PButton(
                t.jo_open,
                large: true,
                block: true,
                accent: s.accent,
                ar: s.rtl,
                loading: _view.value.isBusy,
                blockedReason: t.on_pw_first,
                onTap: _password.text.isEmpty ? null : () => unawaited(_open()),
              ),
            ),
          ),
          children: [
            const SizedBox(height: 14),
            Text(t.jo_pw, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5)),
            const SizedBox(height: 14),
            Semantics(
              identifier: 'ownSync.password',
              container: true,
              child: BackupPasswordField(
                label: t.on_pw_have,
                controller: _password,
                showLabel: m.pwShow,
                hideLabel: m.pwHide,
              ),
            ),
            OwnSyncScanButton(s: s, onTap: _view.value.isBusy ? null : () => unawaited(_scan())),
            if (_view.value.error case final error?)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 10),
                child: LiveMessage(
                  message: error,
                  child: Text(error, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.danger)),
                ),
              ),
            const SizedBox(height: 12),
            Text(t.jo_pw_lost, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5)),
          ],
        ),
      ),
    );
  }
}
