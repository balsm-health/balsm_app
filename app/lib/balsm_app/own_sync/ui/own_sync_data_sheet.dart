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
    // Dragged away, a change that is not saved would be dropped unasked.
    enableDrag: false,
    builder: (_) => _DataSheet(s: s),
  );
}

/// The editor of one kind in a sheet of its own, from a pill or the storage
/// sheet; without a [scope], of all records. For [people] when their own choice is what the pill shows.
Future<void> showOwnSyncEditor(
  BuildContext context,
  PatientAppState s,
  DataScope? scope, {
  List<OwnSyncPerson> people = const [],
}) async {
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    name: 'data_location',
    textDirection: s.dir,
    accent: s.accent,
    enableDrag: false,
    builder: (_) => OwnSyncEditor(
      s: s,
      scope: scope,
      people: people,
      sheet: (body, footer) => StorageSheetChrome(
        isSteady: true,
        s: s,
        title: s.strings.storage.store_where,
        footer: footer,
        children: [body],
      ),
    ),
  );
}

class _DataSheet extends ConsumerStatefulWidget {
  const _DataSheet({required this.s});
  final PatientAppState s;

  @override
  ConsumerState<_DataSheet> createState() => _DataSheetState();
}

/// What "Profiles and data" shows.
@immutable
class _DataView {
  const _DataView({this.people = const {}, this.open, this.kinds, this.note});

  /// The people picked, by their id in the cloud.
  final Set<String> people;

  /// The editor that is open; its scope is null for the [kinds] picked.
  final ({DataScope? scope})? open;

  /// The kinds picked to be changed together; null while none can be.
  final Set<DataCategory>? kinds;

  /// What was last done to several kinds.
  final String? note;
}

class _DataSheetState extends ConsumerState<_DataSheet> {
  final ValueNotifier<_DataView> _view = ValueNotifier(const _DataView());

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _pick(Set<String> people) =>
      _view.value = _DataView(people: people, kinds: _view.value.kinds, note: _view.value.note);

  void _show(({DataScope? scope})? open) =>
      _view.value = _DataView(people: _view.value.people, kinds: _view.value.kinds, open: open);

  /// Picks [kinds] to change together; null ends it, saying [note].
  void _pickKinds(Set<DataCategory>? kinds, {String? note}) =>
      _view.value = _DataView(people: _view.value.people, kinds: kinds, note: note);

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
        final people = everyone.where((p) => view.people.contains(p.cloudId)).toList();
        if (open != null) {
          return OwnSyncEditor(
            key: ValueKey(open),
            s: s,
            scope: open.scope,
            kinds: open.scope == null ? view.kinds : null,
            people: people,
            onDone: (note) => _pickKinds(null, note: note),
            onBack: () => _show(null),
            sheet: (body, footer) => StorageSheetChrome(
              isSteady: true,
              closeResult: OwnSyncEditor.closesSheet,
              s: s,
              icon: LucideIcons.users,
              title: s.strings.storage.pd_title,
              footer: footer,
              children: [const SizedBox(height: 6), body],
            ),
          );
        }
        return StorageSheetChrome(
          isSteady: true,
          s: s,
          icon: LucideIcons.users,
          title: s.strings.storage.pd_title,
          footer: switch (view.kinds) {
            null => Semantics(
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
            final kinds => Semantics(
                identifier: 'ownSync.changePicked',
                container: true,
                child: PButton(
                  kinds.isEmpty ? t.pk_first(s.gender) : t.pk_change(kinds.length),
                  large: true,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: kinds.isEmpty ? null : () => _show((scope: null)),
                ),
              ),
          },
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 14),
              child: Text(
                s.backup.active ? t.intro : t.intro_no_backup,
                style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
              ),
            ),
            OwnSyncAttention(s: s),
            StorageEyebrow(s: s, text: s.strings.storage.pd_save_location),
            OwnSyncProfileChips(
              s: s,
              picked: view.people,
              onChanged: _pick,
            ),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: 10),
              child: Text(
                people.isEmpty ? t.help_all : t.help_some(people.names(s), s.gender),
                style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
              ),
            ),
            if (everyone.any((p) => p.needsAgreement)) ...[
              OwnSyncLeftOut(s: s, picked: people),
              const SizedBox(height: 12),
            ],
            if (view.note case final note?) _DoneNote(s: s, text: note),
            OwnSyncKindList(
              s: s,
              people: people,
              onOpen: (scope) => _show((scope: scope)),
              picked: view.kinds,
              onPick: _pickKinds,
            ),
            if (view.kinds == null) _NewProfiles(s: s),
          ],
        );
      },
    );
  }
}

/// What was done to several kinds, said once over their list.
class _DoneNote extends StatelessWidget {
  const _DoneNote({required this.s, required this.text});
  final PatientAppState s;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: 'ownSync.note',
        container: true,
        liveRegion: true,
        child: Container(
          margin: const EdgeInsetsDirectional.symmetric(vertical: 4),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.successBackground,
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          child: Row(
            children: [
              const ExcludeSemantics(
                child: Icon(LucideIcons.circleCheck, size: 17, color: AppColors.onSuccessBackground),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: Typo.bodySm(ar: s.rtl)
                      .copyWith(fontWeight: FontWeight.w600, color: AppColors.onSuccessBackground),
                ),
              ),
            ],
          ),
        ),
      );
}

/// "Add new profiles automatically". Before sync is set up the choice is kept
/// for then.
class _NewProfiles extends ConsumerWidget {
  const _NewProfiles({required this.s});
  final PatientAppState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(ownSyncProvider);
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
