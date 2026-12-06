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
import '../i18n/strings.i69n.dart';
import '../kit.dart';
import '../storage_target.dart';
import '../widgets/badges.dart';
import 'backup_host.dart';

/// Storage & backup (design: `storage.jsx` `StorageSyncSheet`).
///
/// The design's provider cards: This device (always on), iCloud, Google Drive
/// and Balsm Cloud. The whole journal is backed up, end-to-end encrypted, to
/// the one card that is active, so a cloud is on or off for everything, never
/// per category. Picking a card turns backup on (from "This device"), moves it
/// (from another cloud) or, picking This device, stops it; the flows live in
/// the account module's `BackupActions`, shared with the backup settings.
///
/// Every claim here is real: a card is selectable only when its target can
/// receive a backup on this phone ([StorageTargetAvailability.isAvailable]),
/// and the active card's status line is the backup service's own state.
/// Balsm Cloud has no backup adapter yet and reads "Coming soon". The care
/// team, which mirrors to Balsm Cloud row by row outside the backup, keeps its
/// own switch ([careSyncsToCloud]).
void showStorageSync(BuildContext context) => unawaited(_open(context));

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

/// Where the Breakdown section (what each kind of data takes up) goes. Empty
/// until it is built.
Widget storageBreakdownSlot(BuildContext context) => const SizedBox.shrink();

/// Where a category's data is: the active backup target when backup is on
/// (the same for every category: the whole journal goes together), plus
/// Balsm Cloud for the care team while its mirror is on. A list because the
/// pill, the summary line and the stacked icons all read from it.
List<StorageTarget> syncTargetsFor(DataCategory category, PatientAppState s) => [
      if (s.backup.active) storageTargetFor(s.backup.target),
      if (category == DataCategory.care && careSyncsToCloud(s)) StorageTarget.balsmCloud,
    ];

/// Whether the care team is being mirrored to Balsm Cloud: the sync flags are
/// on, the account has a server side at all, and the patient has not switched
/// the mirror off.
bool careSyncsToCloud(PatientAppState s) =>
    cloudSyncOn(DataCategory.care, s.flags) && s.accountMode == AccountMode.online && s.careCloudSync;

/// "This device only" / "Device + iCloud" / "Device + 2 clouds".
String locSummary(StorageStrings s, List<StorageTarget> targets) => switch (targets.length) {
      0 => s.store_device_only_sum,
      1 => s.store_device_plus(targets.first.label(s)),
      _ => s.store_device_plus_n('${targets.length}'),
    };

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

  BackupActions get _actions => BackupActions(
        context,
        ref,
        accountMessagesOf(s.lang.value),
        onRestore: openBackupRestoreFlow,
      );

  /// A card was tapped.
  Future<void> _select(StorageTarget t) async {
    final prefs = s.backup;
    if (t.isLocal) {
      if (prefs.enabled) await _actions.turnOff();
      return;
    }
    final target = t.toBackupTarget();
    if (target == null || (prefs.enabled && prefs.target == target)) return;
    final migrating = prefs.enabled;
    setState(() {
      _busy = migrating ? _Busy.migrating : _Busy.connecting;
      _busyTarget = t;
    });
    try {
      if (migrating) {
        await _actions.switchTarget(target);
      } else {
        await _actions.turnOn(target);
      }
    } finally {
      if (mounted) setState(() => _busy = _Busy.none);
    }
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
                        const Icon(LucideIcons.hardDrive, size: 20, color: AppColors.textTertiary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(st.storage, style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700)),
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

  Widget _content(SyncStatus status, BackupProgress? progress) =>
      _busy == _Busy.none ? _picker(status, progress) : _working(progress);

  /// The provider cards, then what sits under them.
  Widget _picker(SyncStatus status, BackupProgress? progress) {
    final st = s.strings.storage;
    final prefs = s.backup;
    final flagsOn = prefs.featureOn;
    final active = prefs.active ? storageTargetFor(prefs.target) : StorageTarget.local;
    final careSwitch = cloudSyncOn(DataCategory.care, s.flags) && s.accountMode == AccountMode.online;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(0, 12, 0, 16),
          child: Text(flagsOn ? st.store_backup_intro : st.store_intro, style: Typo.meta(ar: ar).copyWith(height: 1.5)),
        ),
        ...StorageTarget.picker.where((t) => _visible(t, flagsOn)).map(
              (t) => Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 10),
                child: _ProviderCard(
                  s: s,
                  target: t,
                  active: t == active,
                  available: t.isAvailable(s.flags),
                  subtitle: _subtitle(t, t == active, status, progress),
                  warn: t == active && !t.isLocal && _needsAttention(status),
                  onTap: () => unawaited(_select(t)),
                ),
              ),
            ),
        if (prefs.active && status.state == SyncState.ownedElsewhere)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 10),
            child: PButton(
              st.store_back_up_separately,
              variant: BtnVariant.secondary,
              accent: s.accent,
              ar: ar,
              block: true,
              onTap: () => unawaited(ref.read(backupServiceProvider).backUpSeparately()),
            ),
          ),
        if (!flagsOn && prefs.hasKeptBackup) _KeptRow(s: s, onRestore: () => openBackupRestoreFlow(context)),
        if (careSwitch) ...[
          const SizedBox(height: 4),
          _CareCloudRow(s: s, ref: ref),
        ],
        if (flagsOn) ...[
          const SizedBox(height: 4),
          _LinkRow(
            s: s,
            icon: LucideIcons.settings,
            label: st.store_settings_row,
            onTap: () => openBackupSettings(context),
          ),
        ],
        const SizedBox(height: 18),
        storageBreakdownSlot(context),
        const SizedBox(height: 14),
        Text(
          careSwitch ? st.store_care_cloud_note : st.store_whole_journal,
          style: Typo.meta(ar: ar).copyWith(height: 1.5),
        ),
        if (!careSwitch) ...[
          const SizedBox(height: 10),
          Text(st.store_encrypted_note, textAlign: TextAlign.center, style: Typo.meta(ar: ar).copyWith(height: 1.5)),
        ],
      ],
    );
  }

  /// With the backup flag off only This device shows: no cloud can be chosen.
  /// iCloud is an iPhone thing.
  bool _visible(StorageTarget t, bool flagsOn) =>
      t.isLocal || (flagsOn && (t != StorageTarget.icloud || defaultTargetPlatform == TargetPlatform.iOS));

  bool _needsAttention(SyncStatus status) => switch (status.state) {
        SyncState.quotaFull ||
        SyncState.ownedElsewhere ||
        SyncState.needsPassword ||
        SyncState.lowSpace ||
        SyncState.error =>
          true,
        _ => status.stale,
      };

  /// The line under a card's name. The active cloud reports the backup's real
  /// state; the status message (an error class) is never shown.
  String _subtitle(StorageTarget t, bool active, SyncStatus status, BackupProgress? progress) {
    final st = s.strings.storage;
    if (t == StorageTarget.balsmCloud) return st.store_available_soon;
    if (t.isLocal) return active ? st.store_active_local : st.store_local_always;
    if (!active) return t.isAvailable(s.flags) ? st.store_connect : st.store_available_soon;
    return _statusLine(st, status, progress, t.label(st));
  }

  String _statusLine(StorageStrings st, SyncStatus status, BackupProgress? progress, String target) {
    if (progress != null && progress.filesTotal > 0) {
      return st.store_progress('${progress.filesDone}', '${progress.filesTotal}');
    }
    return switch (status.state) {
      SyncState.syncing => st.store_backing_up,
      SyncState.offline => st.store_offline,
      SyncState.error => st.store_error,
      SyncState.quotaFull => st.store_quota_full(target),
      SyncState.ownedElsewhere => st.store_owned_elsewhere,
      SyncState.needsPassword => st.store_needs_password,
      SyncState.lowSpace => st.store_low_space(formatBackupBytes(int.tryParse(status.message ?? ''))),
      SyncState.paused => st.store_paused,
      SyncState.idle || SyncState.synced => switch (status.lastSyncedAt) {
          null => st.store_backup_never,
          final at when status.stale => '${st.store_stale} (${_ago(st, at)})',
          final at => st.store_backed_when(_ago(st, at)),
        },
    };
  }

  String _ago(StorageStrings st, DateTime at) {
    final d = DateTime.now().difference(at);
    return d.inMinutes < 1
        ? st.store_sync_now
        : d.inMinutes < 60
            ? st.store_sync_m('${d.inMinutes}')
            : d.inHours < 24
                ? st.store_sync_h('${d.inHours}')
                : st.store_sync_d('${d.inDays}');
  }

  /// "Connecting to Google Drive…" (turning on) or "Migrating" (moving).
  Widget _working(BackupProgress? progress) {
    final st = s.strings.storage;
    final target = _busyTarget ?? StorageTarget.local;
    final cfg = storageCfg(target);
    final migrating = _busy == _Busy.migrating;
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
          Text(
            migrating ? st.store_migrating : st.store_connecting(target.label(st)),
            textAlign: TextAlign.center,
            style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            progress != null && progress.filesTotal > 0
                ? st.store_progress('${progress.filesDone}', '${progress.filesTotal}')
                : migrating
                    ? target.label(st)
                    : st.store_connecting_sub,
            textAlign: TextAlign.center,
            style: Typo.meta(ar: ar),
          ),
        ],
      ),
    );
  }
}

/// Where a category — or its pill — is kept, read-only: backup moves the whole
/// journal together, so there is nothing to choose per category. "Open
/// storage" goes to where it is chosen.
class CategorySyncBody extends StatelessWidget {
  const CategorySyncBody({required this.s, required this.category, super.key});
  final PatientAppState s;
  final DataCategory category;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: s, builder: (context, _) => _body(context));

  Widget _body(BuildContext context) {
    final st = s.strings.storage;
    final ar = s.rtl;
    final targets = syncTargetsFor(category, s);
    final backup = s.backup.active ? storageTargetFor(s.backup.target) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.ink50, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: Icon(categoryIcon(category), size: 20, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category.label(st),
                    style: Typo.body(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 2),
                    child: Text(locSummary(st, targets), style: Typo.meta(ar: ar)),
                  ),
                ],
              ),
            ),
            LocIcons(targets: targets),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          backup == null ? st.store_cat_local : st.store_cat_backed(backup.label(st)),
          style: Typo.bodySm(ar: ar).copyWith(color: AppColors.textSecondary, height: 1.5),
        ),
        const SizedBox(height: 16),
        PButton(
          st.store_open_storage,
          variant: BtnVariant.secondary,
          accent: s.accent,
          ar: ar,
          block: true,
          onTap: () => showStorageSync(context),
        ),
      ],
    );
  }
}

/// Glyph per data category, matching `DATA_CATS`.
IconData categoryIcon(DataCategory c) => switch (c) {
      DataCategory.records => LucideIcons.folder,
      DataCategory.rx => LucideIcons.fileText,
      DataCategory.meds => LucideIcons.pill,
      DataCategory.checkins => LucideIcons.clipboardCheck,
      DataCategory.symptoms => LucideIcons.activity,
      DataCategory.vitals => LucideIcons.heartPulse,
      DataCategory.medical => LucideIcons.clipboardList,
      DataCategory.care => LucideIcons.users,
      DataCategory.appts => LucideIcons.calendar,
    };

/// One provider card (`providers.map` in `StorageSyncSheet`): mark, name,
/// status line and a check when active or a chevron when it can be chosen.
class _ProviderCard extends StatelessWidget {
  const _ProviderCard({
    required this.s,
    required this.target,
    required this.active,
    required this.available,
    required this.subtitle,
    required this.warn,
    required this.onTap,
  });

  final PatientAppState s;
  final StorageTarget target;
  final bool active;
  final bool available;
  final String subtitle;
  final bool warn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final cfg = storageCfg(target);
    final brand = StorageIcon.isBrand(target);
    final comingSoon = !available && !target.isLocal;
    final tappable = available && !active;
    final card = Opacity(
      opacity: comingSoon ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsetsDirectional.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          border: Border.all(color: active ? cfg.color : AppColors.border, width: 1.5),
          color: active ? cfg.bg : AppColors.white,
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: !active
                    ? AppColors.ink100
                    : brand
                        ? AppColors.white
                        : cfg.color,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: brand && active ? Border.all(color: AppColors.ink200) : null,
              ),
              child: StorageIcon(
                target,
                size: brand ? 24 : 22,
                color: active ? AppColors.white : AppColors.textTertiary,
                muted: !active,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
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
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                      ),
                      if (target.isLocal) Pill(st.store_always_on, dot: false, small: true, ar: s.rtl),
                      if (comingSoon) Pill(st.store_coming_soon, dot: false, small: true, ar: s.rtl),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 3),
                    child: Text(
                      subtitle,
                      style: Typo.meta(ar: s.rtl).copyWith(
                        color: warn
                            ? AppColors.danger
                            : active
                                ? cfg.color
                                : AppColors.textTertiary,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (active)
              Icon(LucideIcons.circleCheck, size: 22, color: cfg.color)
            else if (tappable)
              Chevron(rtl: s.rtl, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
    return Semantics(
      button: tappable,
      selected: active,
      enabled: tappable || active,
      label: '${target.label(st)}, $subtitle',
      excludeSemantics: true,
      child: tappable ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: card) : card,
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
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onRestore,
        child: Container(
          padding: const EdgeInsetsDirectional.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: AppColors.border),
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
      toggled: on,
      label: st.store_care_cloud_title,
      onTap: () => unawaited(_set(!on)),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsetsDirectional.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.border),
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
                    child: Text(on ? st.store_care_cloud_on : st.store_care_cloud_off, style: Typo.meta(ar: s.rtl)),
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
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                Icon(icon, size: 18, color: AppColors.textTertiary),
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

/// Overlapping location glyphs: the device, then each cloud the category syncs
/// to (`LocIcons` in `storage.jsx`).
class LocIcons extends StatelessWidget {
  const LocIcons({required this.targets, super.key, this.size = 22});
  final List<StorageTarget> targets;
  final double size;

  @override
  Widget build(BuildContext context) {
    final all = [StorageTarget.local, ...targets];
    return SizedBox(
      width: size + (all.length - 1) * (size - 6),
      height: size,
      child: Stack(
        children: [
          ...List.generate(
            all.length,
            (i) => PositionedDirectional(
              // Stacked start-to-end, so the order survives in Arabic.
              start: i * (size - 6),
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: storageCfg(all[i]).bg,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.white, width: 1.5),
                ),
                child: StorageIcon(all[i], size: size * 0.55, color: storageCfg(all[i]).color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
