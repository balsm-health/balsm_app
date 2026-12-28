import 'dart:async';

import 'package:account/account.dart' show BackupRowCard, BackupRowData, BackupSectionHeader;
import 'package:core/core.dart';
import 'package:core/own_sync.dart' show OwnSyncState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../own_sync.dart';
import '../own_sync_controller.dart';
import '../private_screen.dart';
import 'own_sync_attention.dart';
import 'own_sync_now.dart';
import 'own_sync_only_there.dart';
import 'own_sync_progress_card.dart';
import 'own_sync_question.dart';
import 'own_sync_setup_sheet.dart';
import 'own_sync_show_code_sheet.dart';
import 'own_sync_unlock_sheet.dart';
import 'own_sync_words.dart';

enum _Ending { here, everywhere }

/// Sync with one of the patient's clouds, apart from a backup there: how it
/// stands, Sync now, the password, a new key and Disconnect. On the cloud's
/// own page and in the storage sheet. With the flag off only deleting a copy
/// made before is left.
class OwnSyncCloudSection extends ConsumerStatefulWidget {
  const OwnSyncCloudSection({
    required this.s,
    required this.cloud,
    super.key,
    this.account,
    this.accountRows = const [],
    this.hasConnect = false,
  });
  final PatientAppState s;
  final StorageTarget cloud;

  /// In the storage sheet: the cloud's own row, true for backup and sync, on
  /// top of the card, and what else can be done with the account.
  final Widget? account;
  final List<BackupRowData> accountRows;

  /// Whether [account] has the button that sets up sync.
  final bool hasConnect;

  @override
  ConsumerState<OwnSyncCloudSection> createState() => _OwnSyncCloudSectionState();
}

class _OwnSyncCloudSectionState extends ConsumerState<OwnSyncCloudSection> {
  /// What was done, or what went wrong. Said here: a snack bar would be on
  /// the page under the sheet.
  final ValueNotifier<({String text, bool isError})?> _message = ValueNotifier(null);
  final GlobalKey _messageKey = GlobalKey();

  PatientAppState get s => widget.s;
  StorageTarget get cloud => widget.cloud;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(ownSyncProvider);
    final account = widget.account;
    final isOn = sync.clouds.containsKey(cloud);
    final isOwed = sync.owed.contains(cloud);
    final message = ValueListenableBuilder(
      valueListenable: _message,
      builder: (context, message, _) => message == null
          ? const SizedBox.shrink()
          : Padding(
              key: _messageKey,
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              child: LiveMessage(
                message: message.text,
                child: Text(
                  message.text,
                  style: Typo.bodySm(ar: s.rtl).copyWith(
                    color: message.isError ? AppColors.danger : AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
    );
    if (!ownSyncClouds.contains(cloud) || !sync.isReady || !(sync.isAllowed || isOn || isOwed)) {
      return account == null ? message : BackupRowCard(header: account, rows: widget.accountRows);
    }
    final t = s.strings.own_sync;
    final name = s.cloudName(cloud);
    final state = sync.cloudState(cloud);
    // In the sheet the cloud's own row says the rest.
    final line = switch (account) {
      null => s.cloudLine(sync, cloud),
      _ when state.isHeldUp => null,
      _ => s.syncStateLine(state, cloud: cloud, syncedAt: sync.clouds[cloud]?.syncedAt, progress: sync.progress),
    };
    final note = Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (account == null) BackupSectionHeader(icon: LucideIcons.refreshCw, title: t.cl_title),
        message,
        if (isOwed)
          Padding(padding: const EdgeInsetsDirectional.only(bottom: 10), child: Text(t.ac_owed(name), style: note)),
        if (!sync.isAllowed && isOn)
          Padding(padding: const EdgeInsetsDirectional.only(bottom: 10), child: Text(t.cl_flag_off, style: note)),
        if (sync.isAllowed && account == null) ...[
          OwnSyncAttention(s: s),
          OwnSyncProgressCard(s: s),
          const SizedBox(height: 10),
        ],
        if (sync.isAllowed || isOn || account != null)
          BackupRowCard(
            header: account,
            rows: [
              if (!isOn && sync.isAllowed && !widget.hasConnect)
                BackupRowData(
                  id: 'ownSync.connect',
                  icon: LucideIcons.refreshCw,
                  label: t.on_title(name),
                  sublabel: t.on_p1_t,
                  onTap: () => unawaited(showOwnSyncSetUp(context, s, cloud)),
                ),
              if (isOn && sync.isAllowed) ...[
                BackupRowData(
                  id: 'ownSync.now',
                  icon: LucideIcons.refreshCw,
                  label: t.ed_sync_now,
                  sublabel: line,
                  onTap: sync.runningIn == null
                      ? () => unawaited(_work(context, (_) => syncNowAsking(context, ref, s)))
                      : null,
                ),
                if (ref.watch(privateScreenProvider) != null && state != OwnSyncState.needsPassword)
                  BackupRowData(
                    id: 'ownSync.addPhone',
                    icon: LucideIcons.smartphone,
                    label: t.jc_title,
                    sublabel: t.jc_sub,
                    onTap: () => unawaited(showOwnSyncCode(context, s, cloud)),
                  ),
                BackupRowData(
                  id: 'ownSync.password.change',
                  icon: LucideIcons.keyRound,
                  label: t.cl_password,
                  sublabel: t.cl_password_sub,
                  onTap: () => unawaited(_changePassword(context)),
                ),
                BackupRowData(
                  id: 'ownSync.newKey',
                  icon: LucideIcons.rotateCcwKey,
                  label: t.cl_new_key,
                  sublabel: t.cl_new_key_sub,
                  onTap: () => unawaited(_work(context, (_) => startOwnSyncAgain(context, ref, s, cloud))),
                ),
                BackupRowData(
                  id: 'ownSync.disconnect',
                  icon: LucideIcons.cloudOff,
                  label: t.cl_disconnect_a11y(name),
                  onTap: () => unawaited(_disconnect(context)),
                ),
              ],
              if (isOn && !sync.isAllowed)
                BackupRowData(
                  id: 'ownSync.delete',
                  icon: LucideIcons.trash2,
                  label: t.cl_delete,
                  onTap: () => unawaited(_disconnect(context, canStay: false)),
                ),
              ...widget.accountRows,
            ],
          ),
      ],
    );
  }

  Future<void> _changePassword(BuildContext context) => _work(
        context,
        (_) async {
          final password = await askNewOwnSyncPassword(context, s, change: true);
          if (password == null || !context.mounted) return;
          await keepOwnSyncPassword(ref, s, password);
          _say(s.strings.own_sync.cl_password_done);
        },
      );

  /// Asks which of the two was meant: another phone may use the copy.
  Future<void> _disconnect(BuildContext context, {bool canStay = true}) async {
    final t = s.strings.own_sync;
    final name = s.cloudName(cloud);
    final ending = await askOwnSync<_Ending>(
      context,
      s,
      title: canStay ? t.cl_dis_title(name) : t.cl_delete,
      body: t.cl_dis_body,
      answers: [
        if (canStay) (id: 'here', label: t.cl_dis_here, value: _Ending.here, variant: BtnVariant.secondary),
        (id: 'everywhere', label: t.cl_dis_all, value: _Ending.everywhere, variant: BtnVariant.danger),
      ],
      hints: {_Ending.here: t.cl_dis_here_b, _Ending.everywhere: t.cl_dis_all_b(name)},
      cancel: t.cl_cancel,
    );
    if (ending == null || !context.mounted) return;
    await _work(
      context,
      (c) async {
        final isHere = ending == _Ending.here;
        final isDone = await askingAboutFiles(
          context,
          s,
          cloud,
          ({required losesFiles}) =>
              isHere ? c.stopHere(cloud, losesFiles: losesFiles) : c.deleteCopy(cloud, losesFiles: losesFiles),
          isCopyKept: isHere,
          canGetFirst: ref.read(ownSyncProvider).mayStillGetFiles(cloud),
        );
        if (isDone) _say(isHere ? t.cl_stopped : t.cl_deleted);
      },
    );
  }

  Future<void> _work(BuildContext context, Future<void> Function(OwnSyncController c) body) async {
    _message.value = null;
    try {
      await body(ref.read(ownSyncProvider.notifier));
    } on Object catch (e) {
      _say(s.cloudError(e, cloud), isError: true);
    }
  }

  void _say(String text, {bool isError = false}) {
    if (!mounted) return;
    _message.value = (text: text, isError: isError);
    // What was tapped may be far under it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_messageKey.currentContext case final context?) Scrollable.ensureVisible(context, alignment: 0.2);
    });
  }
}
