import 'dart:async';

import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../kit.dart';
import '../../storage_target.dart';
import '../../widgets/storage_locations.dart';
import '../../widgets/storage_overview.dart';
import '../../widgets/storage_sheet_parts.dart';
import '../own_sync.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';
import '../own_sync_files.dart';
import 'own_sync_agreement.dart';
import 'own_sync_attention.dart';
import 'own_sync_never_shorter.dart';
import 'own_sync_now.dart';
import 'own_sync_people.dart';
import 'own_sync_place_row.dart';
import 'own_sync_progress_card.dart';
import 'own_sync_question.dart';
import 'own_sync_setup_sheet.dart';
import 'own_sync_steady_text.dart';
import 'own_sync_text_button.dart';
import 'own_sync_words.dart';

/// Where one kind of data, or all of it, is kept, and the place to change it
/// (`storage.jsx` CategorySyncBody).
class OwnSyncEditor extends ConsumerStatefulWidget {
  const OwnSyncEditor({
    required this.s,
    required this.scope,
    required this.sheet,
    super.key,
    this.people = const [],
    this.onBack,
  });

  final PatientAppState s;

  /// Null: "Sync all".
  final DataScope? scope;

  /// The sheet around it. The main button is its footer: always in reach, and
  /// never moved by what comes and goes above it.
  final Widget Function(Widget body, Widget? footer) sheet;

  /// Whom the change is for; nobody means "All profiles".
  final List<OwnSyncPerson> people;

  /// Back to the list of kinds; null where the editor is a sheet of its own.
  final VoidCallback? onBack;

  /// The result a sheet is closed with by its close button, which goes past
  /// the list of kinds.
  static const Object closesSheet = 'close';

  @override
  ConsumerState<OwnSyncEditor> createState() => _OwnSyncEditorState();
}

class _View {
  const _View({this.draft = const {}, this.isBusy = false, this.isSaved = false, this.error});

  /// What was ticked or unticked and not saved yet.
  final Map<StorageTarget, bool> draft;
  final bool isBusy;
  final bool isSaved;
  final String? error;
}

class _OwnSyncEditorState extends ConsumerState<OwnSyncEditor> {
  final ValueNotifier<_View> _view = ValueNotifier(const _View());

  PatientAppState get s => widget.s;
  DataScope? get _scope => widget.scope;
  List<OwnSyncPerson> get _people => widget.people;
  Set<String> get _profiles => _people.cloudIds;

  late final List<DataCategory> _kinds =
      (_scope?.kinds ?? DataCategory.values).where((k) => k.canOwnSync).toList(growable: false);
  late final List<SyncKind> _syncKinds = _kinds.map((k) => k.syncKind).toList(growable: false);

  static const List<StorageTarget> _clouds = [StorageTarget.icloud, StorageTarget.gdrive, StorageTarget.balsmCloud];

  /// Whether all of it goes to [cloud] now; null when only some does.
  bool? _saved(OwnSyncChoices choices, StorageTarget cloud) {
    final all = _syncKinds.map((k) => choices.inCloud(cloud, k)).toSet();
    return all.length == 1 && all.single != SyncSelection.mixed ? all.single == SyncSelection.on : null;
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// On and off. Where only some of it syncs: on, off, and as it was again.
  void _tick(OwnSyncChoices choices, StorageTarget cloud) {
    final saved = _saved(choices, cloud);
    final draft = _view.value.draft;
    final next = switch (draft[cloud]) {
      null => !(saved ?? false),
      true => saved == null ? false : null,
      false => null,
    };
    _view.value = _View(draft: next == null ? (Map.of(draft)..remove(cloud)) : {...draft, cloud: next});
  }

  /// What saving [draft] does: which kinds, in which cloud and for whom.
  String _whatHappens(OwnSyncChoices choices, Map<StorageTarget, bool> draft, String kinds) {
    final t = s.strings.own_sync;
    final who = _people.isEmpty ? t.ed_who_all : t.ed_who(_people.names(s));
    return [
      ...draft.entries.map(
        (d) => d.value ? t.ed_on(kinds, s.cloudName(d.key), who) : t.ed_off(kinds, s.cloudName(d.key), who),
      ),
      ...choices.sync.clouds.keys
          .where((c) => !draft.containsKey(c) && _saved(choices, c) == null)
          .map((c) => t.ed_stays(s.cloudName(c))),
    ].join(' ');
  }

  /// Every way [clouds] can be ticked: left as it is, on or off.
  static Iterable<Map<StorageTarget, bool>> _drafts(Iterable<StorageTarget> clouds) => clouds.fold(
        const [{}],
        (drafts, cloud) => drafts.expand(
          (d) => [
            d,
            {...d, cloud: true},
            {...d, cloud: false},
          ],
        ),
      );

  Future<void> _connect(StorageTarget cloud) async {
    final result = await showOwnSyncSetUp(context, s, cloud);
    if (!mounted) return;
    // A copy that was joined comes with its choices.
    if (result == OwnSyncSetUp.turnedOn) _view.value = _View(draft: {..._view.value.draft, cloud: true});
  }

  Future<void> _work(Future<void> Function(OwnSyncController controller) body, {StorageTarget? cloud}) async {
    final draft = _view.value.draft;
    _view.value = _View(draft: draft, isBusy: true);
    final clouds = ref.read(ownSyncProvider).clouds.keys;
    String? error;
    try {
      await body(ref.read(ownSyncProvider.notifier));
    } on Object catch (e) {
      error = s.cloudError(e, cloud ?? (clouds.length == 1 ? clouds.single : null));
    }
    if (!mounted) return;
    // Saved, nothing is left to save.
    _view.value = _View(draft: error == null ? const {} : draft, isSaved: error == null, error: error);
    final now = _people.choices(ref.read(ownSyncProvider));
    final line =
        error ?? s.kindStateLine(now, _kinds, everyone: ref.read(ownSyncPeopleProvider)) ?? s.strings.own_sync.ed_saved;
    ScreenReader.announce(context, line);
  }

  Future<void> _save() async {
    final changes = _view.value.draft;
    final agreed = changes.values.any((on) => on) ? await _askAdults() : _people;
    if (!mounted || (_people.isNotEmpty && agreed.isEmpty)) return;
    await _work(
      (c) => c.choose(changes, _syncKinds, profiles: agreed.cloudIds),
      cloud: changes.length == 1 ? changes.keys.single : null,
    );
  }

  Future<void> _follow() async {
    final agreed = await _askAdults();
    if (!mounted || agreed.isEmpty) return;
    await _work((c) => c.followAll(_syncKinds, agreed.cloudIds));
  }

  /// Those of the people who may sync: an adult only once they agreed.
  Future<List<OwnSyncPerson>> _askAdults() async {
    final left = <OwnSyncPerson>{};
    await Future.forEach(_people.where((p) => p.needsAgreement), (p) async {
      if (!mounted || !await askAgreement(context, ref, s, p, follows: false)) left.add(p);
    });
    return _people.where((p) => !left.contains(p)).toList();
  }

  void _leave({bool closes = false}) {
    final onBack = widget.onBack;
    onBack == null || closes ? Navigator.pop(context) : onBack();
  }

  /// Back, or closing the sheet. A change that is not saved is asked about.
  Future<void> _back({bool closes = false}) async {
    if (_view.value.draft.isEmpty) return _leave(closes: closes);
    final t = s.strings.own_sync;
    final saves = await askOwnSync<bool>(
      context,
      s,
      title: t.ed_leave_title,
      body: t.ed_leave_body,
      answers: [
        (id: 'save', label: t.ed_save, value: true, variant: BtnVariant.primary),
        (id: 'drop', label: t.ed_leave_drop, value: false, variant: BtnVariant.secondary),
      ],
      cancel: t.cl_cancel,
    );
    if (!mounted || saves == null) return;
    if (saves) await _save();
    // What could not be saved is still there, with the reason.
    if (mounted && (!saves || _view.value.draft.isEmpty)) _leave(closes: closes);
  }

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final sync = ref.watch(ownSyncProvider);
    final backup = ref.watch(syncStatusProvider);
    final fileBytes = ref.watch(ownSyncFileBytesProvider(OwnSyncFilesOf(_syncKinds, _people))).value ?? 0;
    return ValueListenableBuilder(
      valueListenable: _view,
      builder: (context, view, _) {
        final choices = _people.choices(sync);
        final names = _people.names(s);
        final scope = _scope;
        final chosen = sync.clouds.keys.where((c) => view.draft[c] ?? _saved(choices, c) ?? true).toSet();
        final leaving = view.draft.entries.where((d) => !d.value).map((d) => d.key);
        final next = view.draft.entries.where((d) => d.value).map((d) => d.key).firstOrNull;
        final isMixed = _syncKinds.any(choices.isMixed);
        final isOwn = _syncKinds.any(choices.isOwn);
        final canSync = _kinds.isNotEmpty;
        final how = switch (null) {
          // Of someone who is waited for, that is said.
          _ when !isOwn && _people.every((p) => p.needsAgreement) => null,
          _ when isMixed => t.ed_mixed,
          _ => isOwn ? t.ed_own : t.ed_same,
        };
        final places = canSync ? choices.syncingPlaces(_syncKinds) : const <StorageTarget>{};
        final state = s.kindStateLine(choices, _kinds, everyone: ref.watch(ownSyncPeopleProvider));
        final kindNames = _kinds.map((k) => k.label(s.strings.storage)).join(t.comma);
        final label = scope?.label(s.strings.storage) ?? s.strings.storage.store_all_data;
        String hint(Map<StorageTarget, bool> draft) => switch (null) {
              _ when draft.isNotEmpty => _whatHappens(choices, draft, scope == null ? kindNames : label),
              _ when isMixed && scope != null => t.ed_differ,
              _ => t.ed_unchanged,
            };
        return PopScope(
          canPop: widget.onBack == null && view.draft.isEmpty,
          onPopInvokedWithResult: (didPop, result) =>
              didPop ? null : unawaited(_back(closes: result == OwnSyncEditor.closesSheet)),
          child: widget.sheet(
            OwnSyncNeverShorter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.onBack == null)
                    const SizedBox(height: 12)
                  else
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OwnSyncTextButton(
                        s: s,
                        id: 'ownSync.back',
                        label: t.ed_back,
                        icon: backChevron(context),
                        iconSize: 15,
                        fontSize: FontSizes.bodySm,
                        onTap: () => unawaited(_back()),
                      ),
                    ),
                  _Header(
                    s: s,
                    icon: scope == null ? LucideIcons.layers : categoryIcon(scope),
                    title: label,
                    line: [
                      if (scope == null) t.ed_applies(kindNames),
                      if (_people.isNotEmpty) names,
                      if (_people.isNotEmpty && canSync && how != null) how,
                      if (scope != null && !isMixed) s.placesLine(scope, backup, places),
                      if (state != null) state,
                    ].join(' · '),
                  ),
                  if (!canSync) _Note(s: s, text: t.kind_nothing),
                  if (canSync && fileBytes > 0)
                    _Note(
                      s: s,
                      icon: LucideIcons.paperclip,
                      text: t.kind_files(formatBytes(s.strings.storage, fileBytes)),
                    ),
                  if (canSync) OwnSyncAttention(s: s),
                  StorageEyebrow(s: s, text: s.strings.storage.store_stored_in),
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: Column(
                        children: [
                          OwnSyncPlaceRow(s: s, place: StorageTarget.local, status: t.ed_device),
                          ..._clouds.map((c) => (cloud: c, place: _placeOf(c, sync, choices, view))).map(
                                (p) => OwnSyncPlaceRow(
                                  s: s,
                                  place: p.cloud,
                                  status: p.place.status,
                                  others: p.place.others,
                                  tick: p.place.tick ?? OwnSyncTick.none,
                                  isAvailable: p.place.tick != null,
                                  isHeldUp: p.place.isHeldUp,
                                  onTick: p.place.onTick,
                                  onConnect: p.place.onConnect,
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                  // Next to the ticks, so that it is seen before saving.
                  ...leaving.map(
                    (c) => _Note(
                      s: s,
                      icon: LucideIcons.cloudOff,
                      isDanger: true,
                      text: next == null
                          ? t.ed_remove(s.cloudName(c))
                          : t.ed_remove_after(s.cloudName(c), s.cloudName(next)),
                    ),
                  ),
                  if (fileBytes > 0 && leaving.isNotEmpty)
                    _Note(s: s, icon: LucideIcons.paperclip, text: t.ed_off_files),
                  if (canSync && sync.clouds.isNotEmpty)
                    _Note(
                      s: s,
                      icon: _people.isEmpty ? LucideIcons.info : LucideIcons.users,
                      text: hint(view.draft),
                      others: _drafts(sync.clouds.keys).map(hint),
                    ),
                  OwnSyncProgressCard(s: s),
                  if (view.error case final error?)
                    _Note(s: s, icon: LucideIcons.circleAlert, isDanger: true, isSpoken: true, text: error),
                  if (canSync && (isOwn || choices.waitingFor(_syncKinds).isNotEmpty)) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      identifier: 'ownSync.same',
                      container: true,
                      child: PButton(
                        t.ed_same_btn,
                        block: true,
                        variant: BtnVariant.ghost,
                        accent: s.accent,
                        ar: s.rtl,
                        onTap: view.isBusy ? null : () => unawaited(_follow()),
                      ),
                    ),
                  ],
                  if (s.backup.active)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 12),
                      child: Text(
                        t.ed_backup_note(s.cloudName(storageTargetFor(s.backup.target))),
                        style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    t.ed_encrypted,
                    textAlign: TextAlign.center,
                    style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            canSync
                ? _MainButton(
                    s: s,
                    isBusy: view.isBusy || sync.runningIn != null,
                    isChanged: view.draft.isNotEmpty,
                    isSaved: view.isSaved &&
                        _syncKinds
                            .every((k) => sync.stateOf(k, _profiles).state.index >= OwnSyncState.filesUploading.index),
                    hasChosen: chosen.isNotEmpty,
                    isAllowed: sync.isAllowed,
                    onSave: () => unawaited(_save()),
                    onSync: () => unawaited(_work((_) => syncNowAsking(context, ref, s))),
                    onDone: _leave,
                  )
                : null,
          ),
        );
      },
    );
  }

  _Place _placeOf(StorageTarget cloud, OwnSync sync, OwnSyncChoices choices, _View view) {
    final t = s.strings.own_sync;
    final hasBackup = s.backup.active && storageTargetFor(s.backup.target) == cloud;
    _Place grey(String status) =>
        (status: status, others: const [], isHeldUp: false, tick: null, onTick: null, onConnect: null);
    if (cloud == StorageTarget.balsmCloud) return grey(t.ed_soon);
    if (!ownSyncClouds.contains(cloud)) return grey(t.ed_iphone);
    if (_kinds.isEmpty) return grey(t.kind_nothing);
    final isBusy = view.isBusy || sync.runningIn != null || !sync.isAllowed;
    if (!sync.clouds.containsKey(cloud)) {
      final connect = isBusy ? null : () => unawaited(_connect(cloud));
      return hasBackup
          ? (
              status: t.ed_backup_here,
              others: const [],
              isHeldUp: false,
              tick: OwnSyncTick.off,
              onTick: connect,
              onConnect: null
            )
          : (
              status: t.ed_not_connected,
              others: const [],
              isHeldUp: false,
              tick: OwnSyncTick.none,
              onTick: null,
              onConnect: connect
            );
    }
    final saved = _saved(choices, cloud);
    final draft = view.draft[cloud];
    final next = _syncKinds.map((k) => choices.movingTo(cloud, k)).nonNulls.firstOrNull;
    final holdUp = sync.holdUpOf(cloud, _syncKinds, _profiles);
    final stop = holdUp == null ? null : s.syncStateLine(holdUp, cloud: cloud);
    String statusFor(bool? draft) => switch ((draft, saved)) {
          (true, _) => [t.ed_will, stop].nonNulls.join(' · '),
          (false, _) => [t.ed_will_go, stop].nonNulls.join(' · '),
          _ when stop != null => stop,
          (null, _) when next != null => t.ed_moving(s.cloudName(next)),
          (null, true) => t.ed_syncing,
          (null, null) => _syncKinds.any(choices.isMixed) ? t.ed_some_people : t.ed_some_kinds,
          (null, false) => hasBackup ? t.ed_backup_here : t.ed_connected,
        };
    return (
      status: statusFor(draft),
      others: const [null, true, false].map(statusFor).toList(),
      isHeldUp: stop != null,
      tick: switch (draft ?? saved) {
        true => OwnSyncTick.on,
        false => OwnSyncTick.off,
        null => OwnSyncTick.some,
      },
      onTick: isBusy ? null : () => _tick(choices, cloud),
      onConnect: null,
    );
  }
}

/// What a cloud's row says and does. Without a tick it is grey: nothing can
/// go there.
typedef _Place = ({
  String status,
  List<String> others,
  bool isHeldUp,
  OwnSyncTick? tick,
  VoidCallback? onTick,
  VoidCallback? onConnect
});

class _Header extends StatelessWidget {
  const _Header({required this.s, required this.icon, required this.title, required this.line});
  final PatientAppState s;
  final IconData icon;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.ink50, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: Icon(icon, size: 20, color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                ),
                const SizedBox(height: 2),
                Text(line, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      );
}

class _Note extends StatelessWidget {
  const _Note({
    required this.s,
    required this.text,
    this.icon = LucideIcons.info,
    this.isDanger = false,
    this.isSpoken = false,
    this.others = const [],
  });
  final PatientAppState s;
  final String text;

  /// What else may stand here in its place, see [OwnSyncSteadyText].
  final Iterable<String> others;
  final IconData icon;
  final bool isDanger;
  final bool isSpoken;

  @override
  Widget build(BuildContext context) {
    final ink = isDanger ? AppColors.onDangerBackground : AppColors.textPrimary;
    final words = OwnSyncSteadyText(
      text,
      others: others,
      alignment: AlignmentDirectional.centerStart,
      style: Typo.meta(ar: s.rtl).copyWith(color: ink, height: 1.5),
    );
    return Container(
      margin: const EdgeInsetsDirectional.only(top: 12),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDanger ? AppColors.dangerBackground : s.accent.bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(
        crossAxisAlignment: others.isEmpty ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 16, color: ink)),
          const SizedBox(width: 10),
          Expanded(child: isSpoken || isDanger ? LiveMessage(message: text, child: words) : words),
        ],
      ),
    );
  }
}

/// Save & sync, Sync now, Keep on this device only, Syncing… or Done.
class _MainButton extends StatelessWidget {
  const _MainButton({
    required this.s,
    required this.isBusy,
    required this.isChanged,
    required this.isSaved,
    required this.hasChosen,
    required this.isAllowed,
    required this.onSave,
    required this.onSync,
    required this.onDone,
  });
  final PatientAppState s;
  final bool isBusy;
  final bool isChanged;
  final bool isSaved;
  final bool hasChosen;
  final bool isAllowed;
  final VoidCallback onSave;
  final VoidCallback onSync;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final (label, icon, onTap) = switch (null) {
      _ when isBusy => (t.ed_syncing_btn, null, null),
      _ when isChanged && !hasChosen => (t.ed_device_only, null, onSave),
      _ when isChanged => (t.ed_save, null, onSave),
      _ when isSaved => (t.done, LucideIcons.check, onDone),
      _ when hasChosen => (t.ed_sync_now, LucideIcons.refreshCw, onSync),
      _ => (t.ed_save, null, null),
    };
    return Semantics(
      identifier: 'ownSync.save',
      container: true,
      child: PButton(
        label,
        icon: icon,
        large: true,
        block: true,
        loading: isBusy,
        variant: isChanged && !hasChosen ? BtnVariant.danger : BtnVariant.primary,
        accent: s.accent,
        ar: s.rtl,
        blockedReason: t.ed_pick(s.gender),
        onTap: isAllowed ? onTap : null,
      ),
    );
  }
}
