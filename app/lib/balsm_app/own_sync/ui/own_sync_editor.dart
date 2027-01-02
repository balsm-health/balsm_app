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
import 'own_sync_equal_rows.dart';
import 'own_sync_never_shorter.dart';
import 'own_sync_now.dart';
import 'own_sync_people.dart';
import 'own_sync_place_row.dart';
import 'own_sync_question.dart';
import 'own_sync_setup_sheet.dart';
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
    this.kinds,
    this.people = const [],
    this.onBack,
    this.onDone,
  });

  final PatientAppState s;

  /// Null: [kinds] together.
  final DataScope? scope;

  /// The kinds changed together without a [scope]; null: all records.
  final Set<DataCategory>? kinds;

  /// The sheet around it. The main button is its footer: always in reach, and
  /// never moved by what comes and goes above it.
  final Widget Function(Widget body, Widget? footer) sheet;

  /// Whom the change is for; nobody means "All profiles".
  final List<OwnSyncPerson> people;

  /// Back to the list of kinds; null where the editor is a sheet of its own.
  final VoidCallback? onBack;

  /// Several kinds were changed: what was done, in words, or null when they
  /// follow "All profiles" again.
  final ValueChanged<String?>? onDone;

  /// The result a sheet is closed with by its close button, which goes past
  /// the list of kinds.
  static const Object closesSheet = 'close';

  @override
  ConsumerState<OwnSyncEditor> createState() => _OwnSyncEditorState();
}

class _View {
  const _View({
    this.draft = const {},
    this.isBusy = false,
    this.isSaved = false,
    this.isAsking = false,
    this.error,
    this.failedIn = const {},
  });

  /// What was ticked or unticked and not saved yet.
  final Map<StorageTarget, bool> draft;
  final bool isBusy;
  final bool isSaved;

  /// Whether to move the home cloud is being asked.
  final bool isAsking;
  final String? error;

  /// The clouds whose rows say [error].
  final Set<StorageTarget> failedIn;
}

class _OwnSyncEditorState extends ConsumerState<OwnSyncEditor> {
  final ValueNotifier<_View> _view = ValueNotifier(const _View());

  PatientAppState get s => widget.s;

  /// The medical profile is in the home cloud, which is for the whole account.
  bool get _isHome => widget.scope?.kinds.every((k) => k.syncKind.isInOneCloud) ?? false;
  DataScope? get _scope => _isHome ? HomeCloud.home : widget.scope;
  List<OwnSyncPerson> get _people => _isHome ? const [] : widget.people;
  Set<String> get _profiles => _people.cloudIds;

  // The home cloud is only changed on its own sheet.
  static final List<DataCategory> _records =
      DataCategory.values.where((k) => !k.syncKind.isInOneCloud && k.canOwnSync).toList(growable: false);
  late final List<DataCategory> _kinds = switch (_scope) {
    null => _records.where((k) => widget.kinds?.contains(k) ?? true).toList(growable: false),
    final scope => scope.kinds.where((k) => k.canOwnSync).toList(growable: false),
  };

  /// What [_kinds] are called together.
  String get _name => switch (_scope) {
        final scope? => scope.label(s.strings.storage),
        null when _kinds.length == 1 => _kinds.single.label(s.strings.storage),
        null when _kinds.length == _records.length => s.strings.own_sync.pk_records,
        null => s.strings.own_sync.pk_kinds(_kinds.length),
      };
  late final List<SyncKind> _syncKinds = _kinds.map((k) => k.syncKind).toList(growable: false);

  static const List<StorageTarget> _clouds = [StorageTarget.icloud, StorageTarget.gdrive, StorageTarget.balsmCloud];

  /// Whether all of it goes to [cloud] now; null when only some does.
  bool? _saved(OwnSyncChoices choices, StorageTarget cloud) {
    final all = _syncKinds.map((k) => choices.inCloud(cloud, k)).toSet();
    return all.length == 1 && all.single != SyncSelection.mixed ? all.single == SyncSelection.on : null;
  }

  /// The clouds that the home cloud's data leaves with [draft], and the one it
  /// goes to; null when it does not move.
  ({List<StorageTarget> from, StorageTarget to})? _moving(OwnSyncChoices choices, Map<StorageTarget, bool> draft) {
    final to = draft.keys.where((c) => draft[c]!).firstOrNull;
    final from = draft.keys.where((c) => !draft[c]!).toList();
    return !_isHome || to == null || from.isEmpty ? null : (from: from, to: to);
  }

  /// [draft] with [cloud] ticked; where there can be one only, the others go.
  Map<StorageTarget, bool> _ticked(OwnSyncChoices choices, Map<StorageTarget, bool> draft, StorageTarget cloud) => {
        if (!_isHome) ...draft,
        cloud: true,
        if (_isHome)
          for (final other in _clouds.where((c) => c != cloud && _saved(choices, c) != false)) other: false,
      };

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// The note on iCloud shows without a sound.
  void _sayAndroid(StorageTarget cloud) {
    if (_isHome && cloud == StorageTarget.icloud) {
      ScreenReader.announce(context, s.strings.own_sync.home_no_android);
    }
  }

  /// Several kinds that are not all in the same clouds: from the first tick
  /// on they are, in those that are ticked.
  void _tickTogether(OwnSyncChoices choices, StorageTarget cloud) {
    final clouds = _clouds.where(choices.sync.clouds.containsKey);
    final draft = _view.value.draft;
    final now = {for (final c in clouds) c: draft[c] ?? _saved(choices, c) ?? false};
    _view.value = _View(
      draft: Map.fromEntries(
        {...now, cloud: !now[cloud]!}.entries.where((e) => e.value != _saved(choices, e.key)),
      ),
    );
  }

  bool _isApart(OwnSyncChoices choices) =>
      _scope == null && choices.sync.clouds.keys.any((c) => _saved(choices, c) == null);

  /// What saving [draft] does to several kinds, and how it is told once done.
  ({String before, String after, bool isMove})? _summary(OwnSyncChoices choices, Map<StorageTarget, bool> draft) {
    if (_scope != null || draft.isEmpty) return null;
    final t = s.strings.own_sync;
    final n = _kinds.length;
    final to = s.cloudNames(_clouds.where((c) => draft[c] ?? _saved(choices, c) ?? false).toSet());
    final from = s.cloudNames(_clouds.where((c) => draft[c] == false).toSet());
    if (to == null) return (before: t.pk_stop(n), after: t.pk_stopped(n), isMove: false);
    if (_isApart(choices)) return (before: t.pk_only(n, to), after: t.pk_syncing(n, to), isMove: false);
    if (from == null) return (before: t.pk_sync(n, to), after: t.pk_syncing(n, to), isMove: false);
    return (before: t.pk_move(n, from, to), after: t.pk_moved(n, to), isMove: true);
  }

  /// On and off. Where only some of it syncs: on, off, and as it was again.
  void _tick(OwnSyncChoices choices, StorageTarget cloud) {
    if (_isApart(choices)) return _tickTogether(choices, cloud);
    final saved = _saved(choices, cloud);
    final draft = _view.value.draft;
    final next = switch (draft[cloud]) {
      null => !(saved ?? false),
      true => saved == null ? false : null,
      false => null,
    };
    _view.value = _View(
      draft: switch (next) {
        true => _ticked(choices, draft, cloud),
        // As it was again: so is what went for it.
        null when _isHome => const {},
        null => Map.of(draft)..remove(cloud),
        false => {...draft, cloud: false},
      },
    );
    if (next ?? false) _sayAndroid(cloud);
  }

  Future<void> _connect(StorageTarget cloud) async {
    final result = await showOwnSyncSetUp(context, s, cloud);
    if (!mounted) return;
    // A copy that was joined comes with its choices.
    if (result != OwnSyncSetUp.turnedOn) return;
    _view.value = _View(draft: _ticked(_people.choices(ref.read(ownSyncProvider)), _view.value.draft, cloud));
    _sayAndroid(cloud);
  }

  Future<void> _work(Future<void> Function(OwnSyncController controller) body, {StorageTarget? cloud}) async {
    final draft = _view.value.draft;
    _view.value = _View(draft: draft, isBusy: true);
    final clouds = ref.read(ownSyncProvider).clouds.keys;
    final (s, kind) = (this.s, _name);
    // Still there when this sheet is not.
    final app = Navigator.of(context, rootNavigator: true);
    String? error;
    try {
      await body(ref.read(ownSyncProvider.notifier));
    } on Object catch (e) {
      error = s.cloudError(e, cloud ?? (clouds.length == 1 ? clouds.single : null));
      if (!mounted) return _tellLater(app, s, kind: kind, error: error);
    }
    if (!mounted) return;
    // Saved, nothing is left to save.
    _view.value = _View(
      draft: error == null ? const {} : draft,
      isSaved: error == null,
      error: error,
      failedIn: {
        if (cloud != null) cloud else if (draft.isEmpty) ...clouds else ...draft.keys,
      },
    );
    final now = _people.choices(ref.read(ownSyncProvider));
    final line =
        error ?? s.kindStateLine(now, _kinds, everyone: ref.read(ownSyncPeopleProvider)) ?? s.strings.own_sync.ed_saved;
    ScreenReader.announce(context, line);
  }

  /// Closed meanwhile, the patient would take it for saved.
  static Future<void> _tellLater(
    NavigatorState app,
    PatientAppState s, {
    required String kind,
    required String error,
  }) async {
    if (!app.mounted) return;
    await askOwnSync<void>(
      app.context,
      s,
      title: s.strings.own_sync.ed_failed(kind),
      body: error,
      answers: const [],
      cancel: s.strings.storage.pd_done,
    );
  }

  /// Back to the list of kinds, which says [what] was done. Where it does not
  /// sync now, the places here say why; where it is still on its way, it has
  /// not moved yet.
  void _tell(({String before, String after, bool isMove})? what, Set<StorageTarget> to) {
    final sync = ref.read(ownSyncProvider);
    final onDone = widget.onDone;
    if (onDone == null || !mounted || _hasLeft || _view.value.error != null) return;
    if (what == null) return onDone(null);
    if (to.any((c) => sync.holdUpOf(c, _syncKinds, _profiles) != null)) return;
    final isMoving = what.isMove && _syncKinds.any((k) => sync.moves.any((m) => m.kinds.contains(k)));
    onDone(isMoving ? s.strings.own_sync.pk_syncing(_kinds.length, s.cloudNames(to)!) : what.after);
  }

  Future<void> _save() async {
    final changes = _view.value.draft;
    final before = _people.choices(ref.read(ownSyncProvider));
    final summary = _summary(before, changes);
    final to = _clouds.where((c) => changes[c] ?? _saved(before, c) ?? false).toSet();
    // Asked once more: everything moves.
    if (_moving(_people.choices(ref.read(ownSyncProvider)), changes) case final move? when !_view.value.isAsking) {
      _view.value = _View(draft: changes, isAsking: true);
      return ScreenReader.announce(context, _moveText(move));
    }
    final agreed = changes.values.any((on) => on) ? await _askAdults() : _people;
    if (!mounted || (_people.isNotEmpty && agreed.isEmpty)) return;
    await _work(
      (c) => c.choose(changes, _syncKinds, profiles: agreed.cloudIds),
      cloud: changes.length == 1 ? changes.keys.single : null,
    );
    if (summary != null) _tell(summary, to);
  }

  Future<void> _follow() async {
    final agreed = await _askAdults();
    if (!mounted || agreed.isEmpty) return;
    await _work((c) => c.followAll(_syncKinds, agreed.cloudIds));
    if (_scope == null) _tell(null, const {});
  }

  /// Those of the people who may sync: an adult only once they agreed.
  Future<List<OwnSyncPerson>> _askAdults() async {
    final left = <OwnSyncPerson>{};
    await Future.forEach(_people.where((p) => p.needsAgreement), (p) async {
      if (!mounted || !await askAgreement(context, ref, s, p, follows: false)) left.add(p);
    });
    return _people.where((p) => !left.contains(p)).toList();
  }

  String _moveText(({List<StorageTarget> from, StorageTarget to}) move) =>
      s.strings.own_sync.home_move(move.from.map(s.cloudName).join(s.strings.own_sync.comma), s.cloudName(move.to));

  bool _hasLeft = false;

  void _leave({bool closes = false}) {
    // Closed by hand just as a save ended: the sheet below stays.
    if (_hasLeft) return;
    _hasLeft = true;
    final onBack = widget.onBack;
    onBack == null || closes ? Navigator.pop(context) : onBack();
  }

  /// Back, or closing the sheet. A change that is not saved is asked about.
  Future<void> _back({bool closes = false}) async {
    // What is being saved is not asked about: it goes on without the sheet.
    if (_view.value.draft.isEmpty || _view.value.isBusy) return _leave(closes: closes);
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
        final summary = _summary(choices, view.draft);
        final move = view.isAsking ? _moving(choices, view.draft) : null;
        final copies = _isHome ? choices.homeCopies : const <StorageTarget>{};
        return PopScope(
          canPop: widget.onBack == null && (view.draft.isEmpty || view.isBusy),
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) _hasLeft = true;
            if (!didPop) unawaited(_back(closes: result == OwnSyncEditor.closesSheet));
          },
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
                        label: scope == null ? t.pk_back : t.ed_back,
                        icon: backChevron(context),
                        iconSize: 15,
                        fontSize: FontSizes.bodySm,
                        onTap: () => unawaited(_back()),
                      ),
                    ),
                  _Header(
                    s: s,
                    icon: switch (scope) {
                      final scope? => categoryIcon(scope),
                      null when _kinds.length == 1 => categoryIcon(_kinds.single),
                      null => LucideIcons.layers,
                    },
                    title: _name,
                    line: [
                      if (_people.isNotEmpty) names,
                      if (scope == null)
                        if (_kinds.length == _records.length) t.pk_records_what else kindNames,
                      if (scope != null && _people.isNotEmpty && canSync && how != null) how,
                      if ((scope, scope?.kinds) case (DataCategory() || HomeCloud(), [final kind]) when !isMixed)
                        s.kindStatus(kind, backup, state, isSyncing: places.isNotEmpty)
                      else if (scope != null) ...[
                        if (!isMixed) s.placesLine(scope, backup, places),
                        if (state != null) state,
                      ],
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
                      child: OwnSyncEqualRows(
                        children: [
                          OwnSyncPlaceRow(s: s, place: StorageTarget.local, status: t.ed_device),
                          ..._clouds
                              .map((c) => (cloud: c, place: _placeOf(c, sync, choices, view, hasFiles: fileBytes > 0)))
                              .map(
                                (p) => OwnSyncPlaceRow(
                                  s: s,
                                  place: p.cloud,
                                  status: p.place.status,
                                  others: p.place.others,
                                  isOnlyOne: _isHome,
                                  tick: p.place.tick ?? OwnSyncTick.none,
                                  isAvailable: p.place.tick != null,
                                  isHeldUp: p.place.isHeldUp,
                                  isWarning: view.draft[p.cloud] == false,
                                  onTick: p.place.onTick,
                                  onConnect: p.place.onConnect,
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                  if (_isHome) ...[
                    if (chosen.contains(StorageTarget.icloud)) _Note(s: s, text: t.home_no_android),
                    _HomeContents(s: s),
                    if (move != null)
                      _Box(
                        s: s,
                        color: AppColors.warningBackground,
                        leading: const Icon(
                          LucideIcons.arrowLeftRight,
                          size: 16,
                          color: AppColors.onWarningBackground,
                        ),
                        text: _moveText(move),
                      ),
                    if (copies.isNotEmpty)
                      _Box(
                        s: s,
                        color: AppColors.ink50,
                        leading: LocIcons(targets: copies.toList(), size: 20, hasDevice: false),
                        text: t.home_copy_in(copies.map(s.cloudName).join(t.comma)),
                      ),
                    _OneCloudNote(s: s, text: t.home_note),
                  ],
                  if (scope == null) _OneCloudNote(s: s, icon: LucideIcons.house, text: t.home_not_here),
                  if (summary != null) _Summary(s: s, text: summary.before),
                  if (isMixed && scope != null) _Note(s: s, icon: LucideIcons.users, text: t.ed_differ),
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
                    moveLabel: switch (move) {
                      final move? => t.home_move_btn(s.cloudName(move.to)),
                      null => summary?.isMove ?? false ? t.pk_move_btn(_kinds.length) : null,
                    },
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

  _Place _placeOf(
    StorageTarget cloud,
    OwnSync sync,
    OwnSyncChoices choices,
    _View view, {
    required bool hasFiles,
  }) {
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
    if (sync.clouds[cloud]!.policy == null) {
      // Joined, and what is chosen there is not read yet.
      return (
        status: stop ?? t.st_not_yet,
        others: const [],
        isHeldUp: stop != null,
        tick: OwnSyncTick.none,
        onTick: null,
        onConnect: null,
      );
    }
    final error = view.failedIn.contains(cloud) ? view.error : null;
    // With people picked, it says for whom.
    String will(String what) => _people.isEmpty ? what : '$what ${t.ed_who(_people.names(s))}';
    final gone = hasFiles
        ? '${will(hasBackup ? t.ed_gone_sync : t.ed_gone)}. ${t.ed_phones_first}'
        : will(hasBackup ? t.ed_will_go_sync : t.ed_will_go);
    final others = sync.clouds.keys.where((c) => c != cloud);
    final toward = others.where((c) => view.draft[c] ?? false).firstOrNull;
    String statusFor(bool? draft, {StorageTarget? target}) => switch ((draft, saved)) {
          (true, _) => [will(t.ed_will), stop].nonNulls.join(' · '),
          (false, _) when target != null => [will(t.ed_moving(s.cloudName(target))), stop].nonNulls.join(' · '),
          (false, _) => [gone, stop].nonNulls.join(' · '),
          _ when stop != null => stop,
          (null, _) when next != null => t.ed_moving(s.cloudName(next)),
          (null, true) => t.ed_syncing,
          (null, null) => _scope != null && _syncKinds.any(choices.isMixed) ? t.ed_some_people : t.ed_some_kinds,
          (null, false) => hasBackup ? t.ed_backup_here : t.ed_connected,
        };
    return (
      status: error ?? statusFor(draft, target: toward),
      others: [
        ...const [null, true, false].map(statusFor),
        ...others.map((c) => statusFor(false, target: c)),
      ],
      isHeldUp: stop != null || error != null,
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
  });
  final PatientAppState s;
  final String text;

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsetsDirectional.only(top: 12),
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: s.accent.bg, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 16, color: AppColors.textPrimary)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textPrimary, height: 1.5)),
            ),
          ],
        ),
      );
}

/// What the home cloud keeps.
class _HomeContents extends StatelessWidget {
  const _HomeContents({required this.s});
  final PatientAppState s;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    return Container(
      margin: const EdgeInsetsDirectional.only(top: 14),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              t.home_in,
              style: Typo.meta(ar: s.rtl)
                  .copyWith(fontWeight: FontWeight.w700, color: ContrastPalette.of(context).textTertiary),
            ),
          ),
          const SizedBox(height: 6),
          ...[
            (LucideIcons.usersRound, t.home_family),
            (LucideIcons.user, t.home_basic),
            (LucideIcons.clipboardList, s.strings.storage.cat_medical),
            (LucideIcons.settings, t.home_settings),
          ].map(
            (row) => Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: 5),
              child: Row(
                children: [
                  ExcludeSemantics(child: Icon(row.$1, size: 16, color: ContrastPalette.of(context).textTertiary)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(row.$2, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A box with a picture and a sentence: the move that is asked about, or
/// where the copies of basic info are.
class _Box extends StatelessWidget {
  const _Box({required this.s, required this.leading, required this.text, required this.color});
  final PatientAppState s;
  final Widget leading;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsetsDirectional.only(top: 14),
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadii.lg)),
        child: Row(
          children: [
            ExcludeSemantics(child: leading),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textPrimary, height: 1.5)),
            ),
          ],
        ),
      );
}

/// What saving does to several kinds.
class _Summary extends StatelessWidget {
  const _Summary({required this.s, required this.text});
  final PatientAppState s;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: 'ownSync.summary',
        container: true,
        liveRegion: true,
        child: Container(
          margin: const EdgeInsetsDirectional.only(top: 14),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(color: s.accent.bg, borderRadius: BorderRadius.circular(AppRadii.lg)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(top: 2),
                  child: Icon(LucideIcons.arrowLeftRight, size: 17, color: s.accent.d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: Typo.bodySm(ar: s.rtl)
                      .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary, height: 1.45),
                ),
              ),
            ],
          ),
        ),
      );
}

/// That something syncs to one cloud only, or what this does not change.
class _OneCloudNote extends StatelessWidget {
  const _OneCloudNote({required this.s, required this.text, this.icon = LucideIcons.lock});
  final IconData icon;
  final PatientAppState s;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(top: 2),
                child: Icon(icon, size: 13, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(text, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5)),
            ),
          ],
        ),
      );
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
    required this.moveLabel,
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

  /// What it says when saving moves data from one cloud to another.
  final String? moveLabel;
  final VoidCallback onSave;
  final VoidCallback onSync;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final (label, icon, onTap) = switch (null) {
      _ when isBusy => (t.ed_syncing_btn, null, null),
      _ when isChanged && !hasChosen => (t.ed_device_only, null, onSave),
      _ when isChanged && moveLabel != null => (moveLabel!, null, onSave),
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
        showsLabelWhileLoading: true,
        variant: isChanged && !hasChosen ? BtnVariant.danger : BtnVariant.primary,
        accent: s.accent,
        ar: s.rtl,
        blockedReason: t.ed_pick(s.gender),
        onTap: isAllowed ? onTap : null,
      ),
    );
  }
}
