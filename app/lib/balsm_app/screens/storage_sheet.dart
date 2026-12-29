import 'dart:async';

import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:profile/profile.dart';

import '../app_state.dart';
import '../flags.dart';
import '../kit.dart';
import '../own_sync/own_sync.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_attention.dart';
import '../own_sync/ui/own_sync_cloud_section.dart';
import '../own_sync/ui/own_sync_data_sheet.dart';
import '../own_sync/ui/own_sync_setup_sheet.dart';
import '../own_sync/ui/own_sync_text_button.dart';
import '../own_sync/ui/own_sync_texts.dart';
import '../own_sync/ui/own_sync_words.dart';
import '../storage_target.dart';
import '../widgets/badges.dart';
import '../widgets/profiles_data.dart';
import '../widgets/storage_overview.dart';
import '../widgets/storage_sheet_parts.dart';
import 'backup_host.dart';

/// Storage & sync as a sheet (design: `storage.jsx` StorageSyncSheet, the
/// same body as the Storage & sync screen: `backup.jsx` BkStorageOverview in
/// the sheet's eyebrow style, then the cloud accounts and what syncs where).
///
/// The cloud accounts are the backup targets: the whole journal is backed up,
/// end-to-end encrypted, to the one cloud that is connected, so a cloud is on
/// or off for everything, never per category. Connecting a cloud turns
/// backup on (or moves it from the other cloud); Disconnect stops it. The
/// flows live in the account module's `BackupActions`, shared with the
/// Storage & sync screen.
///
/// Every claim here is real: a cloud can be connected only when its target
/// can receive a backup on this phone ([StorageTargetAvailability.isAvailable]),
/// and the connected cloud's status line is the backup service's own state.
/// Balsm Cloud has no backup adapter yet and reads "Coming soon". The care
/// team, which mirrors to Balsm Cloud row by row outside the backup, keeps its
/// own switch (`careSyncsToCloud`).
void showStorageSync(BuildContext context) => unawaited(_open(context));

/// Profile's "Storage & sync": the design moved the backup into one screen
/// (Profile › Storage & sync), so with backup available it opens that screen;
/// without it, only this phone's storage is left to show, in the sheet.
void openStorageAndSync(BuildContext context) {
  if (AppScope.of(context).backup.featureOn) return openBackupSettings(context);
  showStorageSync(context);
}

Future<void> _open(BuildContext context) async {
  final s = AppScope.of(context);
  // The dialogs the backup flows raise are the account module's, in the app's
  // language; Arabic is a deferred library, so load it before they can open.
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  unawaited(
    showAppSheet<void>(
      context,
      name: 'profile/storage',
      textDirection: s.dir,
      builder: (_) => _StorageSyncSheet(s: s),
    ),
  );
}

/// What a patient sees while a backup is moving or starting.
enum _Busy { none, connecting, migrating }

class _StorageSyncSheet extends ConsumerStatefulWidget {
  const _StorageSyncSheet({required this.s});
  final PatientAppState s;
  @override
  ConsumerState<_StorageSyncSheet> createState() => _StorageSyncSheetState();
}

class _StorageSyncSheetState extends ConsumerState<_StorageSyncSheet> {
  _Busy _busy = _Busy.none;
  StorageTarget? _busyTarget;

  PatientAppState get s => widget.s;
  bool get ar => s.rtl;

  Messages get _m => accountMessagesOf(s.lang.value);

  /// A backup flow, with the busy view shown only once it is past its
  /// questions (replace warning, password), not while they are on screen.
  BackupActions _actions(StorageTarget t) => BackupActions(
        context,
        ref,
        _m,
        onRestore: openBackupRestoreFlow,
        onBusy: ({required migrating}) {
          if (!mounted) return;
          setState(() {
            _busy = migrating ? _Busy.migrating : _Busy.connecting;
            _busyTarget = t;
          });
        },
      );

  /// Connect was tapped on a cloud: turns backup on with it, or moves the
  /// backup there from the other cloud.
  Future<void> _connect(StorageTarget t) async {
    final prefs = s.backup;
    final target = t.toBackupTarget();
    if (target == null || (prefs.enabled && prefs.target == target)) return;
    final actions = _actions(t);
    try {
      if (prefs.enabled) {
        await actions.switchTarget(target);
      } else {
        await actions.turnOn(target);
      }
    } finally {
      if (mounted) setState(() => _busy = _Busy.none);
    }
  }

  /// Disconnect on the connected cloud: confirms, stops backing up and offers
  /// to delete the copy there.
  Future<void> _disconnect() async {
    if (s.backup.enabled) await _actions(StorageTarget.local).turnOff();
  }

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final status = ref.watch(syncStatusProvider);
    final progress = ref.watch(backupProgressProvider);
    return Material(
      color: AppColors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 0),
              child: Column(
                children: [
                  const Padding(padding: EdgeInsetsDirectional.only(bottom: 12), child: SheetGrab()),
                  Container(
                    padding: const EdgeInsetsDirectional.only(bottom: 12),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.ink100))),
                    child: Row(
                      children: [
                        Icon(LucideIcons.hardDrive, size: 20, color: ContrastPalette.of(context).textTertiary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(st.storage, style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700)),
                          ),
                        ),
                        RoundBtn(
                          icon: LucideIcons.x,
                          semanticLabel: s.strings.common.a11y_close,
                          ghost: true,
                          iconSize: 17,
                          onTap: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, sheetBottomInset(context, base: 36)),
                // Rebuilds on the app state (backup choices, flags, language)
                // and on the backup's own status and progress.
                child: ListenableBuilder(listenable: s, builder: (context, _) => _content(status, progress)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(SyncStatus status, BackupProgress? progress) => _busy == _Busy.none
      ? _picker(status, progress)
      : _Working(
          s: s,
          target: _busyTarget ?? StorageTarget.local,
          migrating: _busy == _Busy.migrating,
          m: _m,
          progress: progress,
        );

  /// The overview, the cloud accounts, then what sits under them.
  Widget _picker(SyncStatus status, BackupProgress? progress) {
    final st = s.strings.storage;
    final prefs = s.backup;
    final flagsOn = prefs.featureOn;
    final connected = prefs.active ? storageTargetFor(prefs.target) : null;
    final sync = ref.watch(ownSyncProvider);
    final clouds = StorageTarget.picker.where(_visible);
    final careSwitch = cloudSyncOn(DataCategory.care, s.flags) && s.accountMode == AccountMode.online;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 12),
          child: Text(
            flagsOn ? st.store_backup_intro : st.store_intro,
            style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5),
          ),
        ),
        StorageOverview(s: s, inSheet: true),
        if (flagsOn) ...[
          StorageEyebrow(s: s, text: st.store_accounts),
          if (!sync.isAllowed)
            _AccountsCard(rows: clouds.map((t) => _account(t, connected, status, progress)).toList())
          else ...[
            Text(
              s.accountMode == AccountMode.deviceOnly
                  ? s.strings.own_sync.cl_intro_device
                  : s.strings.own_sync.cl_intro,
              style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5),
            ),
            OwnSyncAttention(s: s),
            ...clouds.map(
              (t) => Padding(
                padding: const EdgeInsetsDirectional.only(top: 10),
                child: OwnSyncCloudSection(
                  s: s,
                  cloud: t,
                  account: _account(t, connected, status, progress),
                  accountRows: _backupRows(t, connected),
                  hasConnect: _connectsSync(t, connected),
                ),
              ),
            ),
            if (!sync.isOn)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 8),
                child: Text(s.strings.own_sync.cl_connect_hint, style: Typo.metaOf(context, ar: ar)),
              ),
          ],
        ],
        if (prefs.active && status.state == SyncState.ownedElsewhere)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 10),
            child: _SheetButton(
              s: s,
              id: 'backup.backUpSeparately',
              label: _m.backUpSeparately,
              // Asks first (restore that phone's backup here, or back up
              // from this one), as on the Storage & sync screen.
              onTap: () => unawaited(_actions(StorageTarget.local).backUpSeparately()),
            ),
          ),
        if (prefs.active && BackupService.needsDriveConnect(status, prefs.target))
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 10),
            child: _SheetButton(
              s: s,
              id: 'backup.connectDrive',
              label: _m.connectDrive,
              onTap: () => unawaited(_actions(StorageTarget.gdrive).connectDrive()),
            ),
          ),
        if (!flagsOn && prefs.hasKeptBackup) ...[
          const SizedBox(height: 14),
          _KeptRow(s: s, onRestore: () => openBackupRestoreFlow(context)),
        ],
        if (careSwitch) ...[
          const SizedBox(height: 14),
          _CareCloudRow(s: s, ref: ref),
        ],
        // Switched off, what was synced before can still be deleted.
        if (!sync.isAllowed || !flagsOn) ...ownSyncClouds.map((t) => OwnSyncCloudSection(s: s, cloud: t)),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StorageEyebrow(s: s, text: st.store_your_data),
            if (sync.isAllowed)
              OwnSyncTextButton(
                s: s,
                id: 'ownSync.all',
                label: s.strings.own_sync.sync_all,
                icon: LucideIcons.refreshCw,
                onTap: () => unawaited(showOwnSyncEditor(context, s, null)),
              ),
          ],
        ),
        DataKindList(s: s),
        if (flagsOn) ...[
          const SizedBox(height: 4),
          _LinkRow(
            s: s,
            icon: LucideIcons.settings,
            label: st.store_settings_row,
            onTap: () => openBackupSettings(context),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          careSwitch ? st.store_care_cloud_note : s.journalBackupText,
          style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5),
        ),
        if (!careSwitch) ...[
          const SizedBox(height: 10),
          Text(
            st.store_encrypted_note,
            textAlign: TextAlign.center,
            style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5),
          ),
        ],
      ],
    );
  }

  /// A cloud's own row. Where sync is possible, Connect sets up sync, which is
  /// what the texts around it are about; the backup has rows of its own, which
  /// say what they do.
  Widget _account(StorageTarget t, StorageTarget? connected, SyncStatus status, BackupProgress? progress) {
    final isSecond = _isSecond(t);
    final hasBackup = t == connected || isSecond;
    final syncs = _syncsWith(t);
    final canSync = _canSync(t);
    return _AccountRow(
      s: s,
      target: t,
      active: hasBackup || syncs,
      available: t.isAvailable(s.flags),
      lines:
          _lines(t, hasBackup, isSecond ? ref.watch(secondBackupStatusProvider) : status, isSecond ? null : progress),
      onConnect: switch (canSync) {
        true when syncs || hasBackup => null,
        true => () => unawaited(showOwnSyncSetUp(context, s, t)),
        false => () => unawaited(_connect(t)),
      },
      connectsSync: canSync,
      onDisconnect: canSync ? null : () => unawaited(isSecond ? _actions(t).stopSecond() : _disconnect()),
    );
  }

  bool _canSync(StorageTarget t) => ref.watch(ownSyncProvider).offers(t);

  bool _syncsWith(StorageTarget t) => _canSync(t) && ref.watch(ownSyncProvider).clouds.containsKey(t);

  bool _isSecond(StorageTarget t) => switch (s.backup.second) {
        null => false,
        final second => storageTargetFor(second) == t,
      };

  bool _connectsSync(StorageTarget t, StorageTarget? connected) =>
      _canSync(t) && !_syncsWith(t) && t != connected && !_isSecond(t);

  List<BackupRowData> _backupRows(StorageTarget t, StorageTarget? connected) => [
        if (_canSync(t))
          if (t == connected)
            BackupRowData(
              id: 'storage.disconnect',
              icon: LucideIcons.circlePause,
              label: _m.stopConfirm,
              onTap: () => unawaited(_disconnect()),
            )
          else if (_isSecond(t))
            BackupRowData(
              id: 'storage.stopSecond',
              icon: LucideIcons.circlePause,
              label: _m.stopHere,
              onTap: () => unawaited(_actions(t).stopSecond()),
            )
          else
            BackupRowData(
              id: 'storage.connect.${t.id}',
              icon: LucideIcons.cloudUpload,
              label: _m.backUpTo(t.label(s.strings.storage)),
              onTap: () => unawaited(_connect(t)),
            ),
      ];

  /// The clouds: iCloud is an iPhone thing; the device is not a cloud account.
  bool _visible(StorageTarget t) =>
      !t.isLocal && (t != StorageTarget.icloud || defaultTargetPlatform == TargetPlatform.iOS);

  bool _needsAttention(SyncStatus status) => switch (status.state) {
        SyncState.quotaFull ||
        SyncState.ownedElsewhere ||
        SyncState.needsPassword ||
        SyncState.lowSpace ||
        SyncState.error =>
          true,
        _ => status.stale,
      };

  /// What is said under a cloud's name, and what of it needs attention. The connected cloud reports the backup's
  /// real state (the account module's wording, in the app's language); the
  /// status message (an error class) is never shown.
  List<_AccountLine> _lines(StorageTarget t, bool active, SyncStatus status, BackupProgress? progress) {
    final st = s.strings.storage;
    if (!t.isAvailable(s.flags)) return [(text: st.store_available_soon, warn: false)];
    final sync = ref.watch(ownSyncProvider);
    final synced = s.cloudLine(sync, t);
    final isHeldUp = sync.cloudState(t).isHeldUp;
    if (!active) return [(text: synced ?? st.store_not_connected, warn: synced != null && isHeldUp)];
    final target = backupTargetName(_m, t.toBackupTarget() ?? s.backup.target);
    final backup = backupStatusText(_m, status, targetName: target, progress: progress);
    final warn = _needsAttention(status);
    final o = s.strings.own_sync;
    return synced == null
        ? [(text: backup, warn: warn)]
        : [(text: o.cl_backup(backup), warn: warn), (text: o.cl_sync(synced), warn: isHeldUp)];
  }
}

/// The bordered list the cloud rows sit in.
class _AccountsCard extends StatelessWidget {
  const _AccountsCard({required this.rows});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: ContrastPalette.of(context).boxBorder,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: rows.indexed
              .map(
                (e) => DecoratedBox(
                  decoration: BoxDecoration(
                    border: e.$1 == 0 ? null : const Border(top: BorderSide(color: AppColors.ink100)),
                  ),
                  child: e.$2,
                ),
              )
              .toList(),
        ),
      );
}

typedef _AccountLine = ({String text, bool warn});

/// One cloud account (`StorageSyncBody`'s `CLOUDS.map`): its mark, name and
/// status, and Connect, Disconnect or "Coming soon".
class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.s,
    required this.target,
    required this.active,
    required this.available,
    required this.lines,
    required this.onConnect,
    required this.onDisconnect,
    this.connectsSync = false,
  });

  final PatientAppState s;
  final StorageTarget target;

  /// Whether Connect sets up sync, not the backup.
  final bool connectsSync;
  final bool active;
  final bool available;
  final List<_AccountLine> lines;

  /// Null where rows under this one offer it instead.
  final VoidCallback? onConnect;
  final VoidCallback? onDisconnect;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final cfg = storageCfg(target);
    final comingSoon = !available;
    final button = switch ((onDisconnect, onConnect)) {
      (final onTap?, _) when active => _RowButton(
          s: s,
          id: 'storage.disconnect',
          label: st.store_disconnect,
          cloud: target.label(st),
          variant: BtnVariant.ghost,
          onTap: onTap,
        ),
      (_, final onTap?) when !active && available => _RowButton(
          s: s,
          id: connectsSync ? 'ownSync.connect.${target.id}' : 'storage.connect.${target.id}',
          label: st.store_connect,
          cloud: target.label(st),
          variant: BtnVariant.secondary,
          onTap: onTap,
        ),
      _ => null,
    };
    // At large text there is no room beside the name.
    final isLarge = BalsmWindow.isLargeText(context);
    // Only the mark is dimmed for a cloud that cannot connect yet: faded text
    // fell below the 4.5:1 floor against the sheet.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
        child: Row(
          children: [
            Opacity(
              opacity: comingSoon ? 0.6 : 1,
              child: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active ? AppColors.white : AppColors.ink100,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: active ? Border.all(color: AppColors.ink200) : null,
                ),
                child: StorageIcon(target, size: 20, muted: !active),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              target.label(st),
                              style: Typo.bodySm(ar: s.rtl)
                                  .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                            ),
                            if (comingSoon) Pill(st.store_coming_soon, dot: false, small: true, ar: s.rtl),
                          ],
                        ),
                        ...lines.map(
                          (line) => Padding(
                            padding: const EdgeInsetsDirectional.only(top: 1),
                            child: Text(
                              line.text,
                              style: Typo.meta(ar: s.rtl).copyWith(
                                color: line.warn
                                    ? AppColors.danger
                                    : active
                                        ? cfg.color
                                        : ContrastPalette.of(context).textTertiary,
                                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (button != null && isLarge)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 8),
                      child: IntrinsicWidth(child: button),
                    ),
                ],
              ),
            ),
            if (button != null && !isLarge) Padding(padding: const EdgeInsetsDirectional.only(start: 8), child: button),
          ],
        ),
      ),
    );
  }
}

/// A small row button (`b-btn-sm`) under a Semantics identifier.
class _RowButton extends StatelessWidget {
  const _RowButton({
    required this.s,
    required this.id,
    required this.label,
    required this.cloud,
    required this.variant,
    required this.onTap,
  });
  final PatientAppState s;
  final String id;
  final String label;

  /// Spoken after [label]: every cloud has the same button.
  final String cloud;
  final BtnVariant variant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: id,
        container: true,
        button: true,
        label: '$label $cloud',
        onTap: onTap,
        excludeSemantics: true,
        child: PButton(
          label,
          size: BtnSize.sm,
          variant: variant,
          accent: s.accent,
          ar: s.rtl,
          color: variant == BtnVariant.ghost ? ContrastPalette.of(context).textTertiary : null,
          onTap: onTap,
        ),
      );
}

/// A full-width secondary button under the accounts ("Connect Google Drive").
class _SheetButton extends StatelessWidget {
  const _SheetButton({required this.s, required this.id, required this.label, required this.onTap});
  final PatientAppState s;
  final String id;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: id,
        container: true,
        child: PButton(label, variant: BtnVariant.secondary, accent: s.accent, ar: s.rtl, block: true, onTap: onTap),
      );
}

/// "Connecting to Google Drive…" (turning on) or "Migrating" (moving).
class _Working extends StatelessWidget {
  const _Working({required this.s, required this.target, required this.migrating, required this.m, this.progress});
  final PatientAppState s;
  final StorageTarget target;
  final bool migrating;
  final Messages m;
  final BackupProgress? progress;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final cfg = storageCfg(target);
    final p = progress;
    final title = migrating ? st.store_migrating : st.store_connecting(target.label(st));
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(0, 32, 0, 8),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: cfg.bg, borderRadius: BorderRadius.circular(AppRadii.xl)),
            child: SizedBox(
              width: 30,
              height: 30,
              child: CircularProgressIndicator(strokeWidth: 3, color: cfg.color),
            ),
          ),
          const SizedBox(height: 18),
          LiveMessage(
            message: title,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            p != null && p.filesTotal > 0
                ? m.statusProgress(formatBackupCount(m, p.filesDone), formatBackupCount(m, p.filesTotal))
                : migrating
                    ? target.label(st)
                    : st.store_connecting_sub,
            textAlign: TextAlign.center,
            style: Typo.metaOf(context, ar: s.rtl),
          ),
        ],
      ),
    );
  }
}

/// "Your backup in Google Drive is kept · Restore": shown with the backup flag
/// off, where a copy this phone made earlier is still restorable.
class _KeptRow extends StatelessWidget {
  const _KeptRow({required this.s, required this.onRestore});
  final PatientAppState s;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final target = storageTargetFor(s.backup.target);
    return Semantics(
      container: true,
      identifier: 'storage.keptRestore',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onRestore,
        child: Container(
          padding: const EdgeInsetsDirectional.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: ContrastPalette.of(context).boxBorder,
          ),
          child: Row(
            children: [
              StorageIcon(target, size: 20, muted: true),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  st.store_kept(target.label(st)),
                  style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                st.store_restore,
                style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: s.accent.main),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The care team's own switch: it syncs to Balsm Cloud row by row, outside the
/// backup, and is not encrypted on the phone first.
class _CareCloudRow extends StatelessWidget {
  const _CareCloudRow({required this.s, required this.ref});
  final PatientAppState s;
  final WidgetRef ref;

  /// Stores the choice, then, when it was switched on, syncs straight away so
  /// everything held back while it was off goes up without waiting for the
  /// next foreground.
  Future<void> _set(bool on) async {
    await s.setCareCloudSync(on);
    if (!on) return;
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) return;
    await ref.read(careTeamSyncServiceProvider).sync(profileId);
  }

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final on = s.careCloudSync;
    return Semantics(
      container: true,
      identifier: 'storage.careCloudSync',
      toggled: on,
      label: st.store_care_cloud_title,
      onTap: () => unawaited(_set(!on)),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsetsDirectional.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: ContrastPalette.of(context).boxBorder,
          color: on ? storageCfg(StorageTarget.balsmCloud).bg : AppColors.white,
        ),
        child: Row(
          children: [
            const StorageIcon(StorageTarget.balsmCloud, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    st.store_care_cloud_title,
                    style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 1),
                    child: Text(
                      on ? st.store_care_cloud_on : st.store_care_cloud_off,
                      style: Typo.metaOf(context, ar: s.rtl),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PSwitch(on: on, accent: s.accent.main, onTap: () => unawaited(_set(!on))),
          ],
        ),
      ),
    );
  }
}

/// A plain navigation row ("Backup settings").
class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.s, required this.icon, required this.label, required this.onTap});
  final PatientAppState s;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        identifier: 'storage.backupSettings',
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                Icon(icon, size: 18, color: ContrastPalette.of(context).textTertiary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                ),
                Chevron(rtl: s.rtl),
              ],
            ),
          ),
        ),
      );
}
