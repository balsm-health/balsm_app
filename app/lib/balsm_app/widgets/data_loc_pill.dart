import 'dart:async';

import 'package:account/account.dart' show BackupActions, accountMessagesOf, accountStrings, backupStatusLine;
import 'package:core/core.dart'
    show
        BackupService,
        BackupTarget,
        SyncState,
        SyncStatus,
        currentProfileIdProvider,
        secondBackupStatusProvider,
        syncStatusProvider;
import 'package:core/own_sync.dart' show OwnSyncState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../i18n/strings.i69n.dart' show StorageStrings;
import '../kit.dart';
import '../own_sync/own_sync.dart';
import '../own_sync/own_sync_choices.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_data_sheet.dart';
import '../own_sync/ui/own_sync_deletion.dart';
import '../own_sync/ui/own_sync_people.dart';
import '../own_sync/ui/own_sync_words.dart';
import '../screens/storage_sheet.dart' show showStorageSync;
import '../storage_target.dart';
import '../tokens.dart';
import 'backup_step.dart' show backupCloudName, backupWhen;
import 'badges.dart' show StorageIcon;
import 'storage_locations.dart';
import 'storage_sheet_parts.dart';

/// Why nothing here is being backed up while signed out of the backup's cloud,
/// and, when an earlier backup was made, that it stays in the account; null
/// when not signed out.
String? signedOutLine(PatientAppState s, SyncStatus status) {
  if (!s.backup.active || !BackupService.signedOut(status)) return null;
  final st = s.strings.storage;
  final cloud = backupCloudName(s, s.backup.target);
  final at = status.lastSyncedAt;
  return at == null ? st.loc_signedout_sub(cloud) : st.loc_signedout_kept_sub(cloud, backupWhen(s, at));
}

/// Why nothing of this device's is being backed up: off, paused, held by
/// another device, or signed out of the cloud. Null while it is backed up or
/// will be in the next backup, and where backup is not offered at all: it
/// cannot be turned on, so it is not called off.
String? notBackedUpLine(PatientAppState s, SyncStatus status) {
  if (!s.backup.featureOn || dataLocFor(s, status) != DataLoc.phone) return null;
  final st = s.strings.storage;
  return switch (status.state) {
    SyncState.paused when s.backup.active => st.loc_paused_sub,
    SyncState.ownedElsewhere when s.backup.active => st.loc_other_sub,
    _ => signedOutLine(s, status) ?? st.loc_off_sub,
  };
}

/// Header pill saying where this screen's data is kept (`backup.jsx`
/// BkLocPill, board 8.1): "Backed up", "In the next backup" or "Only on this
/// phone", with its icon; tapped, it explains ([showCategoryStorage]).
///
/// Once the data is in a cloud it shows the places' icons alone, and always
/// with [compact] (`storage.jsx` DataLocPill); the words stay in its Semantics
/// label.
class DataLocPill extends ConsumerWidget {
  const DataLocPill({required this.category, super.key, this.compact = false});
  final DataScope category;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final st = s.strings.storage;
    final status = ref.watch(syncStatusProvider);
    final loc = dataLocFor(s, status);
    final accent = AccentScope.of(context).d;
    final (icon, label, color) = _synced(s, ref, accent) ?? _look(st, loc, accent);
    final reached = _reached(s, ref, status);
    // The icons say which clouds; words are for when there is none, or when it
    // waits for something.
    final hasWords = !compact && (reached.isEmpty || icon != LucideIcons.cloud);

    // `container:` keeps it a node of its own, the pill's size: without it the
    // button merged into the header row and covered the title and Back,
    // read before both.
    return Semantics(
      identifier: 'storage.locPill',
      container: true,
      button: true,
      label: st.loc_a11y(label),
      // The excluded Pressable's tap goes with it; the node carries its own.
      onTap: () => showCategoryStorage(context, s, category),
      excludeSemantics: true,
      child: MinTapTarget(
        child: Pressable(
          onTap: () => showCategoryStorage(context, s, category),
          child: Container(
            // 30 tall as designed; taller when large system text needs it.
            constraints: const BoxConstraints(minHeight: 30),
            padding: !hasWords
                ? const EdgeInsetsDirectional.symmetric(horizontal: 7, vertical: 3)
                : const EdgeInsetsDirectional.fromSTEB(8, 3, 10, 3),
            // The tap target stretches the pill to its minimum width; keep the
            // content centred in it rather than hugging the start edge.
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              // Increase Contrast: the palette's heavier outline.
              border: palette.highContrast ? palette.boxBorder : Border.all(color: AppColors.ink100),
              color: AppColors.surface,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!hasWords) LocIcons(targets: reached.toList()) else Icon(icon, size: 14, color: palette.ink(color)),
                if (hasWords) ...[
                  const SizedBox(width: 6),
                  // Flexible: at large text the words wrap inside the pill
                  // rather than running past the header's edge.
                  Flexible(
                    child: Text(
                      label,
                      style: Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: palette.textSecondary),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The clouds that have all of it as it is now.
  Set<StorageTarget> _reached(PatientAppState s, WidgetRef ref, SyncStatus status) {
    final sync = ref.watch(ownSyncProvider);
    final active = ref.watch(currentProfileIdProvider);
    final person =
        ref.watch(ownSyncPeopleProvider).where((p) => p.profile == active?.value || p.isSelf && active == null);
    final kinds = category.kinds.where((k) => k.canOwnSync);
    bool isThere(DataCategory k) => switch (sync.stateOf(k.syncKind, person.cloudIds).state) {
          OwnSyncState.synced || OwnSyncState.filesNotHere => true,
          _ => false,
        };
    return {
      if (hasCurrentBackup(s, status)) ...syncTargetsFor(category, s, status),
      if (sync.isAllowed && sync.isOn && kinds.isNotEmpty && kinds.every(isThere))
        ...kinds.expand((k) => ref.syncedClouds(k.syncKind, active)),
    };
  }

  /// While this kind syncs for the profile on screen: the cloud's name once
  /// all is there, else what it waits for. Null when it does not sync.
  (IconData, String, Color)? _synced(PatientAppState s, WidgetRef ref, Color accent) {
    final sync = ref.watch(ownSyncProvider);
    final kinds = category.kinds.where((k) => k.canOwnSync);
    if (!sync.isAllowed || !sync.isOn || kinds.isEmpty) return null;
    final active = ref.watch(currentProfileIdProvider)?.value;
    final person = ref.watch(ownSyncPeopleProvider).where((p) => p.profile == active || p.isSelf && active == null);
    final states = kinds.map((k) => sync.stateOf(k.syncKind, person.cloudIds));
    final worst = states.reduce((a, b) => a.state.index <= b.state.index ? a : b);
    return switch (worst) {
      (state: OwnSyncState.off, cloud: _) => null,
      (state: OwnSyncState.synced, :final cloud?) => (LucideIcons.cloud, s.cloudName(cloud), AppColors.hueMint600),
      (:final state, :final cloud) => (LucideIcons.cloudUpload, s.syncStateLine(state, cloud: cloud)!, accent),
    };
  }

  static (IconData, String, Color) _look(StorageStrings st, DataLoc loc, Color accent) => switch (loc) {
        DataLoc.backed => (LucideIcons.cloud, st.loc_backed, AppColors.hueMint600),
        DataLoc.pending => (LucideIcons.cloudUpload, st.loc_pending, accent),
        DataLoc.phone => (LucideIcons.smartphone, st.loc_phone, AppColors.textSecondary),
      };
}

/// One category's storage sheet (`storage.jsx` DataLocPill's modal), from the
/// pill or a row of the list of kinds (`DataKindList`).
void showCategoryStorage(BuildContext context, PatientAppState s, DataScope category) =>
    unawaited(_openCategoryStorage(context, s, category));

Future<void> _openCategoryStorage(BuildContext context, PatientAppState s, DataScope category) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final sync = container.read(ownSyncProvider);
  if (sync.isAllowed) {
    // The choice that holds for the profile on screen.
    final active = container.read(currentProfileIdProvider)?.value;
    final own = container
        .read(ownSyncPeopleProvider)
        .where((p) => p.profile == active && !p.needsAgreement)
        .where((p) => category.kinds.any((k) => OwnSyncChoices(sync, profiles: {p.cloudId}).isOwn(k.syncKind)));
    return showOwnSyncEditor(context, s, category, people: own.toList());
  }
  // Some of its words are the account module's; Arabic is a deferred library.
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    name: 'data_location',
    textDirection: s.dir,
    builder: (_) => _WhereSheet(s: s, category: category),
  );
}

/// The sheet of [showCategoryStorage].
class _WhereSheet extends StatelessWidget {
  const _WhereSheet({required this.s, required this.category});
  final PatientAppState s;
  final DataScope category;

  @override
  Widget build(BuildContext context) => StorageSheetChrome(
        s: s,
        title: s.strings.storage.store_where,
        children: [CategorySyncBody(s: s, category: category)],
      );
}

/// Where a category — or its pill — is kept, read-only: backup moves the whole
/// journal together, so there is nothing to choose per category. "Open
/// storage" goes to where it is chosen. Says "Backed up to" the cloud only once
/// a current backup is there; before the first one (or while it is overdue)
/// that it goes in the next backup; off, paused or taken over by another
/// device, only on this device; signed out of the cloud, that and why.
class CategorySyncBody extends ConsumerWidget {
  const CategorySyncBody({required this.s, required this.category, super.key});
  final PatientAppState s;
  final DataScope category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    return ListenableBuilder(listenable: s, builder: (context, _) => _body(context, ref, status));
  }

  Widget _body(BuildContext context, WidgetRef ref, SyncStatus status) {
    final st = s.strings.storage;
    final ar = s.rtl;
    final loc = dataLocFor(s, status);
    final at = status.lastSyncedAt;
    // Why nothing is being backed up; null while the rows say it all.
    final stopped = notBackedUpLine(s, status);
    // Shown in the sheet: a snack bar would sit behind it.
    final note = stopped ??
        backupStatusLine(accountMessagesOf(s.lang.value), status, targetName: backupCloudName(s, s.backup.target));
    final summary = locationSummary(category, s, status);
    final clouds = StorageTarget.picker
        .where((t) => t == StorageTarget.balsmCloud || (t.toBackupTarget() != null && t.isAvailable(s.flags)));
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
                    child: Text(
                      loc == DataLoc.backed && at != null
                          ? '$summary · ${st.store_backed_when(backupWhen(s, at))}'
                          : summary,
                      style: Typo.meta(ar: ar),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: Text(
            st.store_stored_in.toUpperCase(),
            style: Typo.meta(ar: ar).copyWith(fontWeight: FontWeight.w700, letterSpacing: ar ? 0 : 2),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              _StoredInRow(
                s: s,
                id: 'local',
                icon: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.textSecondary,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  child: const Icon(LucideIcons.smartphone, size: 18, color: AppColors.white),
                ),
                title: st.store_this_device,
                sub: st.store_this_device_sub,
                trailing: const Icon(LucideIcons.lock, size: 16, color: AppColors.textSecondary),
              ),
              ...clouds.map((t) => _cloudRow(context, ref, t, status)),
            ],
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(note, style: Typo.bodySm(ar: ar).copyWith(color: AppColors.textSecondary, height: 1.5)),
          ),
        ],
        if (s.backup.active) ...[
          const SizedBox(height: 16),
          Semantics(
            identifier: stopped == null ? 'storage.in.backUpNow' : 'storage.in.settings',
            container: true,
            child: PButton(
              stopped == null ? accountMessagesOf(s.lang.value).backupNow : st.loc_settings,
              large: true,
              accent: s.accent,
              ar: ar,
              block: true,
              loading: status.state == SyncState.syncing,
              onTap: () => stopped == null
                  ? unawaited(BackupActions(context, ref, accountMessagesOf(s.lang.value)).backUpNow())
                  : showStorageSync(context),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(st.store_encrypted_note, textAlign: TextAlign.center, style: Typo.meta(ar: ar)),
      ],
    );
  }

  /// A cloud: one a backup is in, the main or the second, each with its own
  /// state (its row opens the backup's settings),
  /// one it can go to, or Balsm Cloud, which only mirrors the care team today.
  Widget _cloudRow(BuildContext context, WidgetRef ref, StorageTarget t, SyncStatus status) {
    final st = s.strings.storage;
    final target = t.toBackupTarget();
    if (target == null) {
      final mirrored = category == DataCategory.care && careSyncsToCloud(s);
      return _StoredInRow(
        s: s,
        id: t.id,
        icon: _CloudTile(t, on: mirrored),
        title: t.label(st),
        sub: mirrored ? st.loc_care_sub : st.store_coming_soon,
        on: mirrored,
        soon: !mirrored,
      );
    }
    final isSecond = s.backup.active && s.backup.second == target;
    final here = isSecond || s.backup.active && s.backup.target == target;
    final loc = dataLocFor(s, isSecond ? ref.watch(secondBackupStatusProvider) : status);
    return _StoredInRow(
      s: s,
      id: t.id,
      icon: _CloudTile(t, on: here),
      title: t.label(st),
      sub: switch (loc) {
        _ when !here => st.store_not_connected,
        DataLoc.backed => st.store_backed_here,
        DataLoc.pending => st.store_pending_here,
        DataLoc.phone => st.store_stopped_here,
      },
      on: here && loc != DataLoc.phone,
      onTap: here ? () => showStorageSync(context) : null,
      trailing: here
          ? null
          : Semantics(
              identifier: 'storage.in.${t.id}.connect',
              container: true,
              button: true,
              label: '${st.store_connect} ${t.label(st)}',
              onTap: () => unawaited(_connect(context, ref, target)),
              excludeSemantics: true,
              child: PButton(
                st.store_connect,
                variant: BtnVariant.secondary,
                accent: s.accent,
                ar: s.rtl,
                onTap: () => unawaited(_connect(context, ref, target)),
              ),
            ),
    );
  }

  /// One backup, in one cloud: connecting another moves it there (asks first).
  Future<void> _connect(BuildContext context, WidgetRef ref, BackupTarget target) async {
    final actions = BackupActions(context, ref, accountMessagesOf(s.lang.value));
    await (s.backup.enabled ? actions.switchTarget(target) : actions.turnOn(target));
  }
}

/// A cloud's mark on its tile: in colour on white where the backup is, grey
/// on grey where it isn't.
class _CloudTile extends StatelessWidget {
  const _CloudTile(this.target, {required this.on});
  final StorageTarget target;
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? AppColors.white : AppColors.ink100,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: on ? Border.all(color: AppColors.ink100) : null,
        ),
        child: StorageIcon(target, size: 20, muted: !on),
      );
}

/// A place in "Stored in": tinted and ticked when this data is kept there.
class _StoredInRow extends StatelessWidget {
  const _StoredInRow({
    required this.s,
    required this.id,
    required this.icon,
    required this.title,
    required this.sub,
    this.on = false,
    this.soon = false,
    this.onTap,
    this.trailing,
  });

  final PatientAppState s;
  final String id;
  final Widget icon;
  final String title;
  final String sub;
  final bool on;

  /// Not available yet: the whole row is grey, and spoken as unavailable.
  final bool soon;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final end = trailing;
    final text = Row(
      children: [
        ExcludeSemantics(child: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Typo.bodySm(ar: s.rtl).copyWith(
                  fontWeight: FontWeight.w600,
                  color: soon ? AppColors.textHint : AppColors.textPrimary,
                ),
              ),
              Text(
                sub,
                style: Typo.meta(ar: s.rtl).copyWith(color: soon ? AppColors.textHint : AppColors.textSecondary),
              ),
            ],
          ),
        ),
        if (on)
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: AppColors.hueBlue600, borderRadius: BorderRadius.circular(AppRadii.sm)),
            child: const Icon(LucideIcons.check, size: 14, color: AppColors.white),
          ),
      ],
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: switch ((on, soon)) {
          (true, _) => AppColors.hueBlue50,
          (_, true) => AppColors.ink50,
          _ => null,
        },
        border: id == 'local' ? null : const BorderDirectional(top: BorderSide(color: AppColors.ink100)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              identifier: 'storage.in.$id',
              container: true,
              button: onTap != null,
              enabled: soon ? false : null,
              label: '$title, $sub',
              onTap: onTap,
              excludeSemantics: true,
              child: onTap == null ? text : MinTapTarget(child: Pressable(onTap: onTap, child: text)),
            ),
          ),
          if (end != null) ...[const SizedBox(width: 10), end],
        ],
      ),
    );
  }
}
