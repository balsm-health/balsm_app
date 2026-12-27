import 'dart:async';

import 'package:account/account.dart' show BackupSwitch, accountStrings;
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/storage_sheet_parts.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';
import 'own_sync_agreement.dart';
import 'own_sync_attention.dart';
import 'own_sync_editor.dart';
import 'own_sync_kind_list.dart';
import 'own_sync_people.dart';
import 'own_sync_profile_chips.dart';
import 'own_sync_progress_card.dart';

/// "Profiles and data" with sync: for whom, where each kind is, and what
/// happens to profiles added later (`backup.jsx` BkProfilesSheet). A kind's
/// editor takes the list's place.
Future<void> showOwnSyncData(BuildContext context, PatientAppState s) async {
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    name: 'profiles_data',
    textDirection: s.dir,
    accent: s.accent,
    builder: (_) => _DataSheet(s: s),
  );
}

/// The editor of one kind in a sheet of its own, from a pill or the storage
/// sheet. For [people] when their own choice is what the pill shows.
Future<void> showOwnSyncEditor(
  BuildContext context,
  PatientAppState s,
  DataScope scope, {
  List<OwnSyncPerson> people = const [],
}) async {
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    name: 'data_location',
    textDirection: s.dir,
    accent: s.accent,
    builder: (_) => StorageSheetChrome(
      s: s,
      title: s.strings.storage.store_where,
      children: [OwnSyncEditor(s: s, scope: scope, people: people)],
    ),
  );
}

class _DataSheet extends ConsumerStatefulWidget {
  const _DataSheet({required this.s});
  final PatientAppState s;

  @override
  ConsumerState<_DataSheet> createState() => _DataSheetState();
}

class _DataSheetState extends ConsumerState<_DataSheet> {
  /// The people picked, by their id in the cloud, and the editor that is
  /// open; its scope is null for "Sync all".
  final _view = ValueNotifier<({Set<String> picked, ({DataScope? scope})? open})>((picked: const {}, open: null));

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _pick(Set<String> picked) => _view.value = (picked: picked, open: null);

  void _show(({DataScope? scope})? open) => _view.value = (picked: _view.value.picked, open: open);

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final t = s.strings.own_sync;
    final everyone = ref.watch(ownSyncPeopleProvider);
    return ValueListenableBuilder(
      valueListenable: _view,
      builder: (context, view, _) {
        final open = view.open;
        // A linked or removed profile may have another id by now.
        final people = everyone.where((p) => view.picked.contains(p.cloudId)).toList();
        return PopScope(
          canPop: open == null,
          onPopInvokedWithResult: (didPop, _) => didPop ? null : _show(null),
          child: StorageSheetChrome(
            key: ValueKey(open),
            s: s,
            icon: LucideIcons.users,
            title: s.strings.storage.pd_title,
            footer: open != null
                ? null
                : Semantics(
                    identifier: 'storage.profilesData.done',
                    container: true,
                    child: PButton(
                      t.done,
                      large: true,
                      block: true,
                      accent: s.accent,
                      ar: s.rtl,
                      onTap: () => Navigator.pop(context),
                    ),
                  ),
            children: open != null
                ? [
                    const SizedBox(height: 6),
                    OwnSyncEditor(s: s, scope: open.scope, people: people, onBack: () => _show(null)),
                  ]
                : [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 14),
                      child: Text(
                        s.backup.active ? t.intro : t.intro_no_backup,
                        style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
                      ),
                    ),
                    OwnSyncAttention(s: s),
                    OwnSyncProgressCard(s: s),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StorageEyebrow(s: s, text: s.strings.storage.pd_save_location),
                        Semantics(
                          identifier: 'ownSync.all',
                          container: true,
                          child: IntrinsicWidth(
                            child: PButton(
                              t.sync_all,
                              icon: LucideIcons.refreshCw,
                              variant: BtnVariant.ghost,
                              accent: s.accent,
                              ar: s.rtl,
                              onTap: () => _show((scope: null)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    OwnSyncProfileChips(
                      s: s,
                      picked: view.picked,
                      onChanged: _pick,
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(vertical: 10),
                      child: Text(
                        people.isEmpty ? t.help_all : t.help_some(people.names(s), s.gender),
                        style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
                      ),
                    ),
                    OwnSyncKindList(s: s, people: people, onOpen: (kind) => _show((scope: kind))),
                    OwnSyncLeftOut(s: s),
                    _NewProfiles(s: s),
                  ],
          ),
        );
      },
    );
  }
}

/// "Add new profiles automatically": about sync only, so it is here once
/// something can sync.
class _NewProfiles extends ConsumerWidget {
  const _NewProfiles({required this.s});
  final PatientAppState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(ownSyncProvider);
    if (!sync.clouds.values.any((c) => c.policy != null)) return const SizedBox.shrink();
    final t = s.strings.own_sync;
    final isOn = OwnSyncChoices(sync).addsNewProfiles;
    final hint = isOn ? t.new_on : (s.backup.active ? t.new_off : t.new_off_no_backup);
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16),
      child: Row(
        children: [
          Expanded(
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.new_title,
                    style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(hint, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            identifier: 'ownSync.newProfiles',
            container: true,
            child: BackupSwitch(
              value: isOn,
              label: '${t.new_title}. $hint',
              onChanged: (v) => unawaited(ref.read(ownSyncProvider.notifier).addNewProfiles(isOn: v)),
            ),
          ),
        ],
      ),
    );
  }
}
