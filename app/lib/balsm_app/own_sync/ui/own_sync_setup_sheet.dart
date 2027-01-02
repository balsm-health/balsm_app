import 'dart:async';

import 'package:account/account.dart'
    show BackupCheckRow, BackupPasswordField, BackupSwitch, accountMessagesOf, accountStrings, showBackupPasswordSheet;
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../kit.dart';
import '../../storage_target.dart';
import '../../widgets/storage_sheet_parts.dart';
import '../own_sync_controller.dart';
import 'own_sync_scan_code_sheet.dart';
import 'own_sync_step_line.dart';
import 'own_sync_words.dart';

/// How setting up ended.
enum OwnSyncSetUp {
  /// A new, empty synced copy: the patient chooses what syncs next.
  turnedOn,

  /// The copy of their other phone, with its choices.
  joined,
}

/// Connects [cloud] and turns sync on there, or joins the copy the patient's
/// other phone made. Null when they left before anything was turned on.
Future<OwnSyncSetUp?> showOwnSyncSetUp(BuildContext context, PatientAppState s, StorageTarget cloud) async {
  // The password sheet is the account module's; Arabic is a deferred library.
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return null;
  return showAppSheet<OwnSyncSetUp>(
    context,
    name: 'own_sync/set_up',
    textDirection: s.dir,
    accent: s.accent,
    // Dragged away, it would go on out of sight.
    enableDrag: false,
    builder: (_) => _SetUpSheet(s: s, cloud: cloud),
  );
}

sealed class _Step {
  const _Step();
}

class _Looking extends _Step {
  const _Looking();
}

class _Failed extends _Step {
  const _Failed(this.message);
  final String message;
}

/// Nothing there yet: what sync does, and the consent.
class _TurnOn extends _Step {
  const _TurnOn({required this.hasOthers, this.isUnfinished = false});
  final bool hasOthers;

  /// Another phone began this and did not finish.
  final bool isUnfinished;
}

/// Synced data was found; it needs the password.
class _Open extends _Step {
  const _Open(this.found);
  final OwnSyncFound found;
}

/// It is open: what joining will do.
class _Join extends _Step {
  const _Join(this.found, this.keys, this.preview);
  final OwnSyncFound found;
  final SyncKeys keys;

  /// Null when the choices there could not be read.
  final JoinPreview? preview;
}

class _Working extends _Step {
  const _Working();
}

/// What the sheet shows. Not compared: typing a password shows it again.
class _View {
  const _View(this.step, {this.agrees = false, this.isBusy = false, this.error});
  final _Step step;
  final bool agrees;
  final bool isBusy;
  final String? error;

  _View copyWith({_Step? step, bool? agrees, bool isBusy = false, String? error}) =>
      _View(step ?? this.step, agrees: agrees ?? this.agrees, isBusy: isBusy, error: error);
}

class _SetUpSheet extends ConsumerStatefulWidget {
  const _SetUpSheet({required this.s, required this.cloud});
  final PatientAppState s;
  final StorageTarget cloud;

  @override
  ConsumerState<_SetUpSheet> createState() => _SetUpSheetState();
}

class _SetUpSheetState extends ConsumerState<_SetUpSheet> {
  final ValueNotifier<_View> _view = ValueNotifier(const _View(_Looking()));
  late final _password = TextEditingController()..addListener(_typed);

  PatientAppState get s => widget.s;
  StorageTarget get _cloud => widget.cloud;
  OwnSyncController get _controller => ref.read(ownSyncProvider.notifier);

  /// The backup has a password: sync uses the same one.
  bool get _hasPassword => s.backup.active && s.backup.passwordSet;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  @override
  void dispose() {
    _password.dispose();
    _view.dispose();
    super.dispose();
  }

  void _typed() => _view.value = _view.value.copyWith();

  void _show(_Step step) {
    if (mounted) _view.value = _view.value.copyWith(step: step);
  }

  void _say(String error) {
    if (mounted) _view.value = _view.value.copyWith(error: error);
  }

  void _setBusy({required bool isBusy}) {
    if (mounted) _view.value = _view.value.copyWith(isBusy: isBusy);
  }

  void _agree(bool agrees) => _view.value = _view.value.copyWith(agrees: agrees);

  Future<void> _look() async {
    _show(const _Looking());
    try {
      if (!await _controller.connect(_cloud)) return _show(_Failed(s.strings.own_sync.er_denied(s.cloudName(_cloud))));
      final found = await _controller.find(_cloud, isDeviceOnly: s.accountMode == AccountMode.deviceOnly);
      final copy = found.copy;
      if (copy == null) return _show(_TurnOn(hasOthers: found.hasOthers, isUnfinished: found.isUnfinished));
      if (copy.header == null) return _show(_Failed(s.strings.own_sync.jo_too_new));
      final keys = await _controller.keysOf(copy);
      if (keys == null) return _show(_Open(found));
      await _preview(found, keys);
    } on Object catch (e) {
      _show(_Failed(s.cloudError(e, _cloud)));
    }
  }

  Future<void> _preview(OwnSyncFound found, SyncKeys keys) async =>
      _show(_Join(found, keys, await _controller.preview(_cloud, found.copy!, keys)));

  Future<void> _readAgain(OwnSyncFound found, SyncKeys keys) async {
    _setBusy(isBusy: true);
    try {
      await _preview(found, keys);
    } on Object catch (e) {
      _say(s.cloudError(e, _cloud));
    }
  }

  Future<void> _open(OwnSyncFound found) async {
    _setBusy(isBusy: true);
    try {
      await _preview(found, await found.copy!.header!.openWithPassword(_password.text));
    } on SyncWrongKeyException {
      _say(s.strings.own_sync.jo_pw_wrong);
    } on Object catch (e) {
      _say(s.cloudError(e, _cloud));
    }
  }

  Future<void> _scan(OwnSyncFound found) async {
    final keys = await scanOwnSyncCode(context, s, _cloud, setId: found.copy!.setId);
    if (keys != null && mounted) await _readAgain(found, keys);
  }

  /// Whether another cloud syncs already. All of it has one password, so the
  /// one chosen here opens that copy too.
  bool get _syncsElsewhere => ref.read(ownSyncProvider).isOn;

  /// Whether the password can be left out: iCloud Keychain may bring the key
  /// to the patient's other iPhones. iOS does not tell whether it does.
  bool get _isPasswordOptional => _cloud == StorageTarget.icloud && !_hasPassword;

  /// The password that will open the copy: the backup's, checked, or a new
  /// one. Null when it is wrong or the patient left.
  Future<String?> _passwordToUse() async {
    if (_hasPassword) {
      if (await ref.read(backupServiceProvider).checkPassword(_password.text)) return _password.text;
      _say(s.strings.own_sync.jo_pw_wrong);
      return null;
    }
    final chosen = await showBackupPasswordSheet(
      context,
      required: true,
      m: accountMessagesOf(s.lang.value),
      accent: s.accent,
      body: s.strings.own_sync.on_pw_new_body,
    );
    if (chosen == null) _setBusy(isBusy: false);
    return chosen;
  }

  Future<void> _turnOn({bool hasPassword = true}) async {
    _setBusy(isBusy: true);
    final before = _view.value.step;
    final syncedElsewhere = _syncsElsewhere;
    // The backup's service, when its password is the one chosen here.
    final toLock = hasPassword && s.backup.active && !_hasPassword ? ref.read(backupServiceProvider) : null;
    try {
      final password = hasPassword ? await _passwordToUse() : null;
      if (hasPassword && password == null) return;
      _show(const _Working());
      await _controller.turnOn(_cloud, password: password);
      if (toLock != null && password != null) {
        await toLock.setPassword(password);
        await s.backup.setPasswordSet(true);
      } else if (syncedElsewhere && password != null) {
        await _controller.passwordChanged(password);
      }
      if (mounted) Navigator.pop(context, OwnSyncSetUp.turnedOn);
    } on Object catch (e) {
      _show(before);
      _say(s.cloudError(e, _cloud));
    }
  }

  Future<void> _join(_Join step) async {
    _show(const _Working());
    try {
      // Its first sync may take long: that goes on without this sheet.
      await _controller.join(_cloud, step.found.copy!, step.keys, waits: false);
      if (mounted) Navigator.pop(context, OwnSyncSetUp.joined);
    } on Object catch (e) {
      _show(step);
      _say(s.cloudError(e, _cloud));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final hasStopped = ref.watch(ownSyncProvider.select((v) => v.hasStopped));
    return ValueListenableBuilder(
      valueListenable: _view,
      builder: (context, view, _) => PopScope(
        // Closed while it works, it would finish out of sight.
        canPop: view.step is! _Working,
        child: Padding(
          padding: EdgeInsetsDirectional.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: StorageSheetChrome(
            s: s,
            icon: LucideIcons.refreshCw,
            title: switch (view.step) {
              _Open(:final found) || _Join(:final found) => found.isMine ? t.jo_title : t.jo_title_maybe,
              _ => t.on_title(s.cloudName(_cloud)),
            },
            footer: switch (view.step) {
              _TurnOn() => _Action(
                  s: s,
                  id: 'turnOn',
                  label: t.on_btn,
                  isBusy: view.isBusy,
                  blocked: !view.agrees
                      ? t.on_agree_first(s.gender)
                      : (_hasPassword && _password.text.isEmpty ? t.on_pw_first : null),
                  onTap: () => unawaited(_turnOn()),
                ),
              // No key comes by itself for a copy that may be somebody else's.
              _Open(:final found) when !found.hasPassword && !found.isMine => null,
              _Open(:final found) when !found.hasPassword =>
                _Action(s: s, id: 'retry', label: t.er_retry, onTap: () => unawaited(_look())),
              final _Open step => _Action(
                  s: s,
                  id: 'open',
                  label: t.jo_open,
                  isBusy: view.isBusy,
                  blocked: _password.text.isEmpty ? t.on_pw_first : null,
                  onTap: () => unawaited(_open(step.found)),
                ),
              _Join(preview: null, :final found, :final keys) => _Action(
                  s: s,
                  id: 'retry',
                  label: t.er_retry,
                  isBusy: view.isBusy,
                  onTap: () => unawaited(_readAgain(found, keys)),
                ),
              final _Join step => _Action(
                  s: s,
                  id: 'join',
                  label: t.jo_btn,
                  blocked: view.agrees ? null : t.on_agree_first(s.gender),
                  onTap: () => unawaited(_join(step)),
                ),
              _Failed() => _Action(s: s, id: 'retry', label: t.er_retry, onTap: () => unawaited(_look())),
              _Looking() || _Working() => null,
            },
            children: [
              ...switch (view.step) {
                _Looking() => [_Waiting(s: s, text: t.on_looking(s.cloudName(_cloud)))],
                _Working() => [OwnSyncStepLine(s: s), _Line(s: s, text: t.on_wait, isSpoken: true)],
                _Failed(:final message) => [_Line(s: s, text: message, isSpoken: true)],
                _TurnOn(:final hasOthers, :final isUnfinished) => [
                    if (isUnfinished) _Line(s: s, text: t.jo_unfinished, icon: LucideIcons.circleAlert, isSpoken: true),
                    _Point(s: s, icon: LucideIcons.smartphone, title: t.on_p1_t, text: t.on_p1_b(s.cloudName(_cloud))),
                    _Point(s: s, icon: LucideIcons.lock, title: t.on_p2_t, text: _whoCannotRead),
                    _Point(s: s, icon: LucideIcons.listChecks, title: t.on_p3_t, text: t.on_p3_b),
                    if (hasOthers) _Line(s: s, text: t.on_others),
                    if (hasStopped) _Line(s: s, text: t.on_rejoin),
                    _Line(
                      s: s,
                      text: switch (null) {
                        _ when _hasPassword => t.on_pw_have_b,
                        _ => _isPasswordOptional ? t.on_pw_icloud : t.on_pw_new,
                      },
                    ),
                    if (_syncsElsewhere && !_hasPassword) _Line(s: s, text: t.on_pw_all),
                    if (_hasPassword) _PasswordField(s: s, controller: _password),
                    _MobileData(s: s),
                    _Agreement(s: s, value: view.agrees, onChanged: _agree),
                    if (_isPasswordOptional)
                      _Second(
                        s: s,
                        id: 'noPassword',
                        label: t.on_no_password,
                        blocked: view.agrees ? null : t.on_agree_first(s.gender),
                        onTap: view.isBusy ? null : () => unawaited(_turnOn(hasPassword: false)),
                      ),
                  ],
                _Open(:final found) when !found.hasPassword => [
                    _Line(s: s, text: _whose(found)),
                    _Line(
                      s: s,
                      text: found.isMine ? t.jo_no_password : t.jo_no_password_code,
                      icon: LucideIcons.keyRound,
                      isSpoken: true,
                    ),
                    OwnSyncScanButton(s: s, onTap: () => unawaited(_scan(found))),
                    _Second(s: s, id: 'notMine', label: t.jo_own, onTap: _startOwn),
                  ],
                _Open(:final found) => [
                    _Line(s: s, text: _whose(found)),
                    _Line(s: s, text: t.jo_pw),
                    _PasswordField(s: s, controller: _password),
                    OwnSyncScanButton(s: s, onTap: view.isBusy ? null : () => unawaited(_scan(found))),
                    _Line(s: s, text: t.jo_pw_lost),
                    if (!found.isMine) _Second(s: s, id: 'notMine', label: t.jo_no, onTap: _startOwn),
                  ],
                _Join(preview: null, :final found) => [
                    _Line(s: s, text: _whose(found)),
                    _Line(s: s, text: t.jo_unread, icon: LucideIcons.circleAlert, isSpoken: true),
                    if (!found.isMine) _Second(s: s, id: 'notMine', label: t.jo_no, onTap: _startOwn),
                  ],
                final _Join step => [
                    _Line(s: s, text: _whose(step.found)),
                    StorageEyebrow(s: s, text: t.jo_what),
                    ..._previewLines(step.preview!).map((l) => _Line(s: s, text: l, icon: LucideIcons.arrowDownUp)),
                    if (hasStopped) _Line(s: s, text: t.on_rejoin),
                    _MobileData(s: s),
                    _Agreement(s: s, value: view.agrees, onChanged: _agree),
                    if (!step.found.isMine) _Second(s: s, id: 'notMine', label: t.jo_no, onTap: _startOwn),
                  ],
              },
              if (view.error case final error?)
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 12),
                  child: LiveMessage(
                    message: error,
                    child: Text(error, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.danger)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _startOwn() => _show(const _TurnOn(hasOthers: true));

  String get _whoCannotRead =>
      _cloud == StorageTarget.icloud ? s.strings.own_sync.on_p2_b_icloud : s.strings.own_sync.on_p2_b;

  String _whose(OwnSyncFound found) {
    final t = s.strings.own_sync;
    final when = s.syncDay(found.copy!.madeAt);
    return found.isMine ? t.jo_mine(s.cloudName(_cloud), when) : t.jo_maybe(s.cloudName(_cloud), when);
  }

  List<String> _previewLines(JoinPreview preview) {
    final t = s.strings.own_sync;
    String name(SyncKind kind) => DataCategory.values.byName(kind.name).label(s.strings.storage);
    final lines = [
      ...preview.arriving.entries.map((e) => t.jo_in(e.value, name(e.key))),
      ...preview.leaving.entries.map((e) => t.jo_out(e.value, name(e.key))),
    ];
    return lines.isEmpty ? [t.jo_same] : lines;
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({required this.s, required this.controller});
  final PatientAppState s;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final m = accountMessagesOf(s.lang.value);
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 12),
      child: Semantics(
        identifier: 'ownSync.password',
        container: true,
        child: BackupPasswordField(
          label: s.strings.own_sync.on_pw_have,
          controller: controller,
          showLabel: m.pwShow,
          hideLabel: m.pwHide,
        ),
      ),
    );
  }
}

/// The same choice as the backup's mobile-data switch.
class _MobileData extends StatelessWidget {
  const _MobileData({required this.s});
  final PatientAppState s;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 14),
      child: ListenableBuilder(
        listenable: s.backup,
        builder: (context, _) => Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.on_mobile,
                      style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    Text(t.on_mobile_sub, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ),
            Semantics(
              identifier: 'ownSync.mobileData',
              container: true,
              child: BackupSwitch(
                value: s.backup.cellular,
                label: '${t.on_mobile}. ${t.on_mobile_sub}',
                onChanged: (v) => unawaited(s.backup.setCellular(v)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The consent to sync, apart from the one to back up.
class _Agreement extends StatelessWidget {
  const _Agreement({required this.s, required this.value, required this.onChanged});
  final PatientAppState s;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
          child: BackupCheckRow(
            id: 'ownSync.agree',
            label: s.strings.own_sync.on_agree(s.gender),
            value: value,
            onChanged: onChanged,
          ),
        ),
      );
}

/// What else can be done, under the rest.
class _Second extends StatelessWidget {
  const _Second({required this.s, required this.id, required this.label, required this.onTap, this.blocked});
  final PatientAppState s;
  final String id;
  final String label;
  final VoidCallback? onTap;

  /// Why it cannot be tapped yet.
  final String? blocked;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 12),
        child: Semantics(
          identifier: 'ownSync.$id',
          container: true,
          child: PButton(
            label,
            block: true,
            variant: BtnVariant.ghost,
            accent: s.accent,
            ar: s.rtl,
            blockedReason: blocked,
            onTap: blocked == null ? onTap : null,
          ),
        ),
      );
}

class _Action extends StatelessWidget {
  const _Action({
    required this.s,
    required this.id,
    required this.label,
    required this.onTap,
    this.isBusy = false,
    this.blocked,
  });
  final PatientAppState s;
  final String id;
  final String label;
  final VoidCallback onTap;
  final bool isBusy;

  /// Why it cannot be tapped yet.
  final String? blocked;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: 'ownSync.$id',
        container: true,
        child: PButton(
          label,
          large: true,
          block: true,
          accent: s.accent,
          ar: s.rtl,
          loading: isBusy,
          blockedReason: blocked,
          onTap: blocked == null ? onTap : null,
        ),
      );
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.s, required this.text});
  final PatientAppState s;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.symmetric(vertical: 28),
        child: Column(
          children: [
            Spinner(color: s.accent.main),
            const SizedBox(height: 12),
            LiveMessage(message: text, child: Text(text, style: Typo.bodySm(ar: s.rtl))),
          ],
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.s, required this.text, this.icon, this.isSpoken = false});
  final PatientAppState s;
  final String text;
  final IconData? icon;
  final bool isSpoken;

  @override
  Widget build(BuildContext context) {
    final line = Text(text, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5));
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon case final icon?) ...[
            ExcludeSemantics(child: Icon(icon, size: 16, color: ContrastPalette.of(context).textTertiary)),
            const SizedBox(width: 10),
          ],
          Expanded(child: isSpoken ? LiveMessage(message: text, child: line) : line),
        ],
      ),
    );
  }
}

/// One thing sync does.
class _Point extends StatelessWidget {
  const _Point({required this.s, required this.icon, required this.title, required this.text});
  final PatientAppState s;
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 16),
        child: MergeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 20, color: s.accent.d)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                    Text(text, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
