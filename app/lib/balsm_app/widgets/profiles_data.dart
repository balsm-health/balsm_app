import 'dart:async';

import 'package:account/account.dart' show BackupActionRow, BackupRowData, BackupSectionHeader, accountStrings;
import 'package:core/core.dart';
import 'package:family/family.dart' show familyMembersProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../own_sync/own_sync_choices.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_cloud_section.dart';
import '../own_sync/ui/own_sync_data_sheet.dart';
import '../own_sync/ui/own_sync_kind_list.dart';
import '../own_sync/ui/own_sync_people.dart';
import '../storage_target.dart';
import 'backup_step.dart' show backupCloudName;
import 'data_loc_pill.dart' show notBackedUpLine, showCategoryStorage;
import 'storage_locations.dart';
import 'storage_sheet_parts.dart';

/// How many profiles this device holds for the account: the patient's own and
/// the family members they look after. Null until known, so no screen shows a
/// wrong number.
final profileCountProvider = Provider<int?>((ref) {
  final members = ref.watch(familyMembersProvider).value;
  if (members == null) return null;
  return 1 + members.where((m) => m.kind == ProfileKind.dependent).length;
});

/// The line under "Profiles and data": how many profiles there are and what is
/// true of them now. Without a [count] it says the state alone.
String profilesDataLine(PatientAppState s, SyncStatus status, int? count) {
  final st = s.strings.storage;
  return switch (dataLocFor(s, status)) {
    DataLoc.phone => count == null ? st.loc_phone : st.pd_row_device(count),
    DataLoc.backed when hasCurrentBackup(s, status) => count == null ? st.loc_backed : st.pd_row_backed(count),
    // The first run counts as the next backup until it has finished.
    DataLoc.backed || DataLoc.pending => count == null ? st.loc_pending : st.pd_row_next(count),
  };
}

/// "What's backed up": one row, "Profiles and data", opening
/// [showProfilesAndData]. On Storage & sync and on each cloud's own screen.
class ProfilesDataSection extends ConsumerWidget {
  const ProfilesDataSection({super.key})
      : _onCloud = false,
        _cloud = null;

  /// On [cloud]'s own screen (null: Balsm Cloud). When the backup is in
  /// another cloud the row names that one, so it never reads as a copy here.
  const ProfilesDataSection.onCloud(BackupTarget? cloud, {super.key})
      : _onCloud = true,
        _cloud = cloud;

  final bool _onCloud;
  final BackupTarget? _cloud;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final st = s.strings.storage;
    final status = ref.watch(syncStatusProvider);
    final elsewhere = _onCloud && _cloud != s.backup.target && dataLocFor(s, status) != DataLoc.phone;
    final t = s.strings.own_sync;
    final sync = ref.watch(ownSyncProvider);
    final withSync = sync.isAllowed;
    final own = withSync
        ? ref
            .watch(ownSyncPeopleProvider)
            .where((p) => !p.needsAgreement && OwnSyncChoices.hasOwn(sync, p.cloudId))
            .length
        : 0;
    final line = [
      profilesDataLine(s, status, ref.watch(profileCountProvider)),
      if (elsewhere) backupCloudName(s, s.backup.target),
      if (own > 0) t.row_own(own),
      if (withSync && _onCloud) t.row_change,
    ].join(' · ');
    final title = withSync && !_onCloud ? t.row_title : st.pd_title;
    void open() {
      if (!withSync) return showProfilesAndData(context, s);
      // On a cloud's page the row only reads: the choices are one step back.
      final navigator = Navigator.of(context);
      if (_onCloud) navigator.pop();
      unawaited(showOwnSyncData(navigator.context, s));
    }

    final cloud = _cloud;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: LucideIcons.layers, title: withSync ? t.sync_what : st.sync_what),
        Semantics(
          identifier: 'storage.profilesData',
          container: true,
          button: true,
          label: '$title, $line',
          onTap: open,
          excludeSemantics: true,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: BackupActionRow(
              row: BackupRowData(
                id: 'storage.profilesData',
                icon: LucideIcons.users,
                label: title,
                sublabel: line,
                onTap: open,
              ),
            ),
          ),
        ),
        if (withSync && !_onCloud)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 8),
            child: Text(
              s.backup.active ? t.row_meta : t.intro_no_backup,
              style: Typo.metaOf(context, ar: s.rtl).copyWith(height: 1.5),
            ),
          ),
        if (cloud != null) OwnSyncCloudSection(s: s, cloud: storageTargetFor(cloud)),
      ],
    );
  }
}

/// The "Profiles and data" sheet: what the backup holds and where each kind of
/// data is kept.
void showProfilesAndData(BuildContext context, PatientAppState s) => unawaited(_open(context, s));

Future<void> _open(BuildContext context, PatientAppState s) async {
  // The backup's date is worded by the account module; Arabic is a deferred
  // library.
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    name: 'profiles_data',
    textDirection: s.dir,
    builder: (_) => _ProfilesDataSheet(s: s),
  );
}

class _ProfilesDataSheet extends ConsumerWidget {
  const _ProfilesDataSheet({required this.s});
  final PatientAppState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final st = s.strings.storage;
        // A backup that is not there, or no longer runs, is not described as
        // if it were.
        final intro = notBackedUpLine(s, status) ?? (hasCurrentBackup(s, status) ? st.pd_intro : st.pd_intro_next);
        return StorageSheetChrome(
          s: s,
          icon: LucideIcons.users,
          title: st.pd_title,
          footer: Semantics(
            identifier: 'storage.profilesData.done',
            container: true,
            child: PButton(
              st.pd_done,
              large: true,
              block: true,
              accent: s.accent,
              ar: s.rtl,
              onTap: () => Navigator.pop(context),
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 14),
              child: Text(
                intro,
                style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
              ),
            ),
            StorageEyebrow(s: s, text: st.pd_save_location),
            DataKindList(s: s),
          ],
        );
      },
    );
  }
}

/// Every kind of data, where it is kept, and its own sheet on tap. Read-only
/// without own-cloud sync: the whole journal is backed up together, so there
/// is nothing to choose per kind.
class DataKindList extends ConsumerWidget {
  const DataKindList({required this.s, super.key});
  final PatientAppState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    if (ref.watch(ownSyncProvider.select((v) => v.isAllowed))) {
      return OwnSyncKindList(s: s, onOpen: (kind) => showCategoryStorage(context, s, kind));
    }
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: DataCategory.values
            .map((c) => _DataKindRow(s: s, kind: c, status: status, first: c == DataCategory.values.first))
            .toList(),
      ),
    );
  }
}

class _DataKindRow extends StatelessWidget {
  const _DataKindRow({required this.s, required this.kind, required this.status, required this.first});
  final PatientAppState s;
  final DataCategory kind;
  final SyncStatus status;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final title = kind.label(s.strings.storage);
    final summary = locationSummary(kind, s, status);
    void open() => showCategoryStorage(context, s, kind);
    return Semantics(
      identifier: 'storage.category.${kind.id}',
      container: true,
      button: true,
      label: '$title, $summary',
      onTap: open,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: open,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsetsDirectional.fromSTEB(14, 9, 14, 9),
            decoration: BoxDecoration(
              border: first ? null : const Border(top: BorderSide(color: AppColors.ink100)),
            ),
            child: Row(
              children: [
                Icon(categoryIcon(kind), size: 18, color: palette.textTertiary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style:
                            Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                      Text(summary, style: Typo.metaOf(context, ar: s.rtl)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                LocIcons(targets: syncTargetsFor(kind, s, status)),
                const SizedBox(width: 6),
                const Chevron(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
