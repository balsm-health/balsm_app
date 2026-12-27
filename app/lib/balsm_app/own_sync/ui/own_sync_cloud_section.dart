import 'dart:async';

import 'package:account/account.dart' show BackupRowCard, BackupRowData, BackupSectionHeader;
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/storage_sheet_parts.dart';
import '../own_sync.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';
import 'own_sync_attention.dart';
import 'own_sync_progress_card.dart';
import 'own_sync_question.dart';
import 'own_sync_setup_sheet.dart';
import 'own_sync_unlock_sheet.dart';
import 'own_sync_words.dart';

enum _Ending { here, everywhere }

/// Sync with one of the patient's clouds, apart from a backup there: how it
/// stands, Sync now, the password, a new key and Disconnect. On the cloud's
/// own page, and with [inSheet] in the storage sheet. With the flag off only
/// deleting a copy made before is left.
class OwnSyncCloudSection extends ConsumerWidget {
  const OwnSyncCloudSection({required this.s, required this.cloud, super.key, this.inSheet = false});
  final PatientAppState s;
  final StorageTarget cloud;
  final bool inSheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(ownSyncProvider);
    final isOn = sync.clouds.containsKey(cloud);
    final isOwed = sync.owed.contains(cloud);
    if (!kOwnSyncClouds.contains(cloud) || !sync.isReady || !(sync.isAllowed || isOn || isOwed)) {
      return const SizedBox.shrink();
    }
    final t = s.strings.own_sync;
    final name = s.cloudName(cloud);
    final kinds = DataCategory.values.where((k) => k.canOwnSync && _syncs(sync, k)).length;
    final state = s.syncStateLine(
      sync.cloudState(cloud),
      cloud: cloud,
      syncedAt: sync.clouds[cloud]?.syncedAt,
      progress: sync.progress,
    );
    final connected = kinds == 0 ? t.cl_connected_none : t.cl_connected_n(kinds);
    final note = Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (inSheet)
          StorageEyebrow(s: s, text: t.cl_accounts)
        else
          BackupSectionHeader(icon: LucideIcons.refreshCw, title: t.cl_title),
        if (isOwed)
          Padding(padding: const EdgeInsetsDirectional.only(bottom: 10), child: Text(t.ac_owed(name), style: note)),
        if (!sync.isAllowed && isOn)
          Padding(padding: const EdgeInsetsDirectional.only(bottom: 10), child: Text(t.cl_flag_off, style: note)),
        if (sync.isAllowed) ...[
          if (inSheet)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              child: Text(s.accountMode == AccountMode.deviceOnly ? t.cl_intro_device : t.cl_intro, style: note),
            ),
          OwnSyncAttention(s: s),
          OwnSyncProgressCard(s: s),
          const SizedBox(height: 10),
        ],
        if (sync.isAllowed || isOn)
          BackupRowCard(
            rows: [
              if (!isOn)
                BackupRowData(
                  id: 'ownSync.connect',
                  icon: LucideIcons.refreshCw,
                  label: t.on_title(name),
                  sublabel: '${t.ed_not_connected}. ${t.cl_connect_hint}',
                  onTap: () => unawaited(showOwnSyncSetUp(context, s, cloud)),
                ),
              if (isOn && sync.isAllowed) ...[
                BackupRowData(
                  id: 'ownSync.now',
                  icon: LucideIcons.refreshCw,
                  label: t.ed_sync_now,
                  sublabel: [connected, if (state != null) state].join(' · '),
                  onTap: sync.runningIn == null ? () => unawaited(_work(context, (c) => c.syncNow(), ref)) : null,
                ),
                BackupRowData(
                  id: 'ownSync.password.change',
                  icon: LucideIcons.keyRound,
                  label: t.cl_password,
                  sublabel: t.cl_password_sub,
                  onTap: () => unawaited(_changePassword(context, ref)),
                ),
                BackupRowData(
                  id: 'ownSync.newKey',
                  icon: LucideIcons.rotateCcwKey,
                  label: t.cl_new_key,
                  sublabel: t.cl_new_key_sub,
                  onTap: () => unawaited(_work(context, (_) => startOwnSyncAgain(context, ref, s, cloud), ref)),
                ),
                BackupRowData(
                  id: 'ownSync.disconnect',
                  icon: LucideIcons.cloudOff,
                  label: t.cl_disconnect_a11y(name),
                  onTap: () => unawaited(_disconnect(context, ref)),
                ),
              ],
              if (isOn && !sync.isAllowed)
                BackupRowData(
                  id: 'ownSync.delete',
                  icon: LucideIcons.trash2,
                  label: t.cl_delete,
                  onTap: () => unawaited(_disconnect(context, ref, canStay: false)),
                ),
            ],
          ),
      ],
    );
  }

  bool _syncs(OwnSync sync, DataCategory kind) =>
      OwnSyncChoices(sync).inCloud(cloud, kind.syncKind) != SyncSelection.off ||
      sync.stateOf(kind.syncKind).state != OwnSyncState.off;

  Future<void> _changePassword(BuildContext context, WidgetRef ref) => _work(
        context,
        (_) async {
          final password = await askNewOwnSyncPassword(context, s, change: true);
          if (password == null || !context.mounted) return;
          await keepOwnSyncPassword(ref, s, password);
          if (context.mounted) _say(context, s.strings.own_sync.cl_password_done);
        },
        ref,
      );

  /// Asks which of the two was meant: another phone may use the copy.
  Future<void> _disconnect(BuildContext context, WidgetRef ref, {bool canStay = true}) async {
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
        await (ending == _Ending.here ? c.stopHere(cloud) : c.deleteCopy(cloud));
        if (context.mounted) _say(context, ending == _Ending.here ? t.cl_stopped : t.cl_deleted);
      },
      ref,
    );
  }

  Future<void> _work(BuildContext context, Future<void> Function(OwnSyncController c) body, WidgetRef ref) async {
    try {
      await body(ref.read(ownSyncProvider.notifier));
    } on Object catch (e) {
      if (context.mounted) _say(context, s.cloudError(e, cloud));
    }
  }

  static void _say(BuildContext context, String text) {
    ScreenReader.announce(context, text);
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}
