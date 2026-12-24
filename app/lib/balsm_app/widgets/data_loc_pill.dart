import 'dart:async';

import 'package:account/account.dart' show BackupNote, BackupRowCard, BackupRowData;
import 'package:core/core.dart' show BackupService, BackupTarget, SyncState, SyncStatus, syncStatusProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../i18n/strings.i69n.dart' show StorageStrings;
import '../kit.dart';
import '../screens/storage_sheet.dart' show showStorageSync;
import '../storage_target.dart';
import '../tokens.dart';
import 'backup_step.dart' show backupCloudName, backupWhen;
import 'storage_locations.dart';

/// Where a screen's data is kept (`backup.jsx` bkLocState): in the backup,
/// waiting for the next one, or only on this phone.
enum DataLoc { backed, pending, phone }

/// What is true now, for the whole journal (it is backed up together, so
/// every category reads the same): only on this device while backup is off or
/// stops here ([backupStopsHere]: paused, taken over by another device, or
/// signed out; no backup will run from here, so "in the next backup" would be
/// false);
/// backed up while the last backup is current or a run is in flight; else
/// waiting for the next backup (never backed up, overdue, or a backup that
/// needs the user).
DataLoc dataLocFor(PatientAppState s, SyncStatus status) {
  if (!s.backup.active || backupStopsHere(status)) return DataLoc.phone;
  final current = status.state == SyncState.syncing ||
      ((status.state == SyncState.synced || status.state == SyncState.idle) &&
          status.lastSyncedAt != null &&
          !status.stale);
  return current ? DataLoc.backed : DataLoc.pending;
}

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

/// Header pill saying where this screen's data is kept (`backup.jsx`
/// BkLocPill, board 8.1): "Backed up", "In the next backup" or "Only on this
/// phone", with its icon; tapped, it explains ([showWhereKept]).
///
/// [compact] draws the icon alone, for a header that already holds buttons
/// (`storage.jsx` DataLocPill `compact`); the words stay in its Semantics
/// label.
class DataLocPill extends ConsumerWidget {
  const DataLocPill({required this.category, super.key, this.compact = false});
  final DataCategory category;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final st = s.strings.storage;
    final loc = dataLocFor(s, ref.watch(syncStatusProvider));
    final (icon, label, color) = _look(st, loc, AccentScope.of(context).d);

    // `container:` keeps it a node of its own, the pill's size: without it the
    // button merged into the header row and covered the title and Back,
    // read before both.
    return Semantics(
      identifier: 'storage.locPill',
      container: true,
      button: true,
      label: st.loc_a11y(label),
      // The excluded Pressable's tap goes with it; the node carries its own.
      onTap: () => showWhereKept(context, s, category),
      excludeSemantics: true,
      child: MinTapTarget(
        child: Pressable(
          onTap: () => showWhereKept(context, s, category),
          child: Container(
            // 30 tall as designed; taller when large system text needs it.
            constraints: const BoxConstraints(minHeight: 30),
            padding: compact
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
                Icon(icon, size: 14, color: palette.ink(color)),
                if (!compact) ...[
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

  static (IconData, String, Color) _look(StorageStrings st, DataLoc loc, Color accent) => switch (loc) {
        DataLoc.backed => (LucideIcons.cloud, st.loc_backed, AppColors.hueMint600),
        DataLoc.pending => (LucideIcons.cloudUpload, st.loc_pending, accent),
        DataLoc.phone => (LucideIcons.smartphone, st.loc_phone, AppColors.textSecondary),
      };
}

/// "Where this is kept" (`backup.jsx` BkWhereSheet, board 8.3/8.4): this
/// phone holds the original; the backup's copy is current, waiting, or there
/// is none; the care team's own mirror to Balsm Cloud while it is on. Says a
/// backup is a copy to restore from, not a sync, and leads to the backup's
/// settings.
void showWhereKept(BuildContext context, PatientAppState s, DataCategory category) => unawaited(
      showAppSheet<void>(
        context,
        name: 'data_where_kept',
        textDirection: s.dir,
        builder: (_) => _WhereKeptSheet(s: s, category: category),
      ),
    );

class _WhereKeptSheet extends ConsumerWidget {
  const _WhereKeptSheet({required this.s, required this.category});
  final PatientAppState s;
  final DataCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = s.strings.storage;
    final status = ref.watch(syncStatusProvider);
    final loc = dataLocFor(s, status);
    final target = s.backup.target;
    final at = status.lastSyncedAt;
    final accent = AccentScope.of(context);
    final backupLine = switch ((loc, at)) {
      (DataLoc.backed, final at?) when status.state != SyncState.syncing => st.loc_backed_sub(backupWhen(s, at)),
      (DataLoc.backed, _) => st.loc_running_sub,
      (DataLoc.pending, _) => st.loc_pending_sub,
      (DataLoc.phone, _) when status.state == SyncState.paused && s.backup.active => st.loc_paused_sub,
      (DataLoc.phone, _) when status.state == SyncState.ownedElsewhere && s.backup.active => st.loc_other_sub,
      (DataLoc.phone, _) => signedOutLine(s, status) ?? st.loc_off_sub,
    };
    final backupMark = switch (loc) {
      DataLoc.backed => const _StateMark(LucideIcons.circleCheck, AppColors.hueMint600),
      DataLoc.pending => _StateMark(LucideIcons.clock, accent.main),
      DataLoc.phone => const _StateMark(LucideIcons.circleMinus, AppColors.textHint),
    };
    const kept = _StateMark(LucideIcons.circleCheck, AppColors.hueMint600);
    return _SheetChrome(
      s: s,
      title: st.loc_title,
      children: [
        const SizedBox(height: 16),
        BackupRowCard(
          rows: [
            BackupRowData(
              id: 'storage.loc.phone',
              icon: LucideIcons.smartphone,
              label: st.loc_on_phone,
              sublabel: st.loc_on_phone_sub,
              trailing: kept,
            ),
            BackupRowData(
              id: 'storage.loc.backup',
              icon: target == BackupTarget.icloud ? LucideIcons.cloud : LucideIcons.hardDrive,
              label: st.loc_in_backup(backupCloudName(s, target)),
              sublabel: backupLine,
              trailing: backupMark,
            ),
            if (category == DataCategory.care && careSyncsToCloud(s))
              BackupRowData(
                id: 'storage.loc.balsmCloud',
                icon: LucideIcons.users,
                label: st.store_balsm_cloud,
                sublabel: st.loc_care_sub,
                trailing: kept,
              ),
          ],
        ),
        const SizedBox(height: 12),
        BackupNote(body: st.loc_not_sync),
        const SizedBox(height: 16),
        Semantics(
          identifier: 'storage.loc.settings',
          container: true,
          child: PButton(
            st.loc_settings,
            variant: BtnVariant.secondary,
            accent: s.accent,
            ar: s.rtl,
            block: true,
            onTap: () => showStorageSync(context),
          ),
        ),
      ],
    );
  }
}

/// One category's storage sheet (`storage.jsx` DataLocPill's modal), from a
/// row of "What syncs, and where"; the pill opens [showWhereKept].
void showCategoryStorage(BuildContext context, PatientAppState s, DataCategory category) => unawaited(
      showAppSheet<void>(
        context,
        name: 'data_location',
        textDirection: s.dir,
        builder: (_) => _WhereSheet(s: s, category: category),
      ),
    );

/// A row's state at its end: a tick, a clock or a minus, coloured.
class _StateMark extends StatelessWidget {
  const _StateMark(this.icon, this.color);
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: Icon(icon, size: 18, color: color));
}

/// One category's storage sheet, from a row of "What syncs, and where"
/// (`storage.jsx` DataLocPill's modal).
class _WhereSheet extends StatelessWidget {
  const _WhereSheet({required this.s, required this.category});
  final PatientAppState s;
  final DataCategory category;

  @override
  Widget build(BuildContext context) => _SheetChrome(
        s: s,
        title: s.strings.storage.store_where,
        children: [CategorySyncBody(s: s, category: category)],
      );
}

/// The storage sheets' own chrome, because [showAppSheet] supplies only the
/// route: the grab handle, a hard-drive glyph, the title and a close button
/// over a rule, then [children] scrolling.
class _SheetChrome extends StatelessWidget {
  const _SheetChrome({required this.s, required this.title, required this.children});
  final PatientAppState s;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              const SheetGrab(),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 16, 12),
                child: Row(
                  children: [
                    Icon(LucideIcons.hardDrive, size: 19, color: ContrastPalette.of(context).textTertiary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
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
              const Divider(height: 1, color: AppColors.ink100),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, sheetBottomInset(context, base: 32)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
            ],
          ),
        ),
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
  final DataCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    return ListenableBuilder(listenable: s, builder: (context, _) => _body(context, status));
  }

  Widget _body(BuildContext context, SyncStatus status) {
    final st = s.strings.storage;
    final ar = s.rtl;
    final targets = syncTargetsFor(category, s, status);
    final cloud = storageTargetFor(s.backup.target).label(st);
    final line = switch (dataLocFor(s, status)) {
      DataLoc.backed => st.store_cat_backed(cloud),
      DataLoc.pending => st.store_cat_pending(cloud),
      DataLoc.phone => signedOutLine(s, status) ?? st.store_cat_local,
    };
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
          line,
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
