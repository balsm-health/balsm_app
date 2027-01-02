import 'dart:async';
import 'dart:io' show SocketException;

import 'package:account/account.dart' show BackupCloudIcon, BackupNote, accountStrings;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../backup/backup_wiring.dart' show localBackupOwners;
import '../prefs.dart';
import '../widgets/backup_step.dart';
import 'restore_flow.dart';
import 'restore_home.dart' show FoundLater, lookAgainLater, offerWhenFound, settleRestoreOffer;

/// How long the look may take before "This is taking longer than usual" and
/// "Continue without waiting" (`BkLooking slow`).
const _kSlowLook = Duration(seconds: 4);

/// Whether this phone already holds anyone's rows or files, so restoring
/// over it asks first ("This phone already has your journal"). Any doubt
/// counts as yes. Overridden in tests.
final phoneHasDataProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    try {
      return (await localBackupOwners(ref.read(appDatabaseProvider), ref.read(userFileStoreProvider))).isNotEmpty;
    } on Object {
      return true;
    }
  },
);

/// What [offerOwnBackupAfterSignIn] left the patient with.
enum SignInRestoreOutcome {
  /// Nothing to offer, Skip for now, or the restore ended: enter the app.
  enter,

  /// The backup turned out to be another account's and the patient chose to
  /// sign in as its owner: this account is signed out, the sign-in screen is
  /// up. Do not enter.
  switched,
}

/// Run after a sign-in to an online account, before entering the app (behind
/// the `cloud_backup` flag), as the design's R1.1–R1.4 and R1.10–R1.13:
///
/// - iPhone: "Looking for your backup…" in iCloud (about a second; after a
///   few seconds "Continue without waiting", which keeps looking and tells
///   on Home). Android: "Your backup may be in Google Drive" first, since
///   looking needs Google's OK; Look in Google Drive, or Skip for now.
/// - This account's backups (by the owner tags in the plaintext headers):
///   "Restore your backup?" (one) or "Choose a backup to restore" (several,
///   the newest picked). Another account's backup is never offered here; a
///   note says one is hidden. On iPhone "Backup in Google Drive? Look there".
/// - Nothing of this account's: straight in, no screen after the look.
/// - Drive declined: "Balsm couldn't look in Google Drive". Offline, or the
///   cloud did not answer: Try again or continue, and the app looks again
///   by itself later and tells on Home.
///
/// Asked once per account per install: Skip, a finished restore and "nothing
/// found" are remembered; a restore left before it brought anything back is
/// offered again on Home and at the next sign-in, and a look that could not run is tried again later (and at the
/// next sign-in). Never throws.
Future<SignInRestoreOutcome> offerOwnBackupAfterSignIn(BuildContext context, WidgetRef ref, PatientAppState s) async {
  final prefs = s.backup;
  if (!prefs.featureOn || s.accountMode == AccountMode.deviceOnly || prefs.restoredAccountPending) {
    return SignInRestoreOutcome.enter;
  }
  final userId = ref.read(currentUserIdProvider)?.value;
  if (userId == null) return SignInRestoreOutcome.enter;
  final String tag;
  try {
    tag = await backupOwnerTag(userId);
  } on Object {
    return SignInRestoreOutcome.enter;
  }
  if (prefs.restoreAsked(tag) || !context.mounted) return SignInRestoreOutcome.enter;

  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await accountStrings.loadFor(Locale(s.lang.value));
  } on Object {
    // The cards' dates fall back to English.
  }
  if (!context.mounted) return SignInRestoreOutcome.enter;
  final answer = await Navigator.of(context).push<SignInRestoreAnswer>(
    MaterialPageRoute<SignInRestoreAnswer>(
      settings: const RouteSettings(name: 'backup/found_yours'),
      builder: (_) => SignInRestorePage(
        s: s,
        userId: userId,
        discover: (t) async {
          try {
            return await container.read(restoreEngineForProvider)(t).discover();
          } on Object catch (e, st) {
            BackupTelemetry(container.read(analyticsLoggerProvider)).searchFailed(t.name, e, st);
            rethrow;
          }
        },
      ),
    ),
  );
  switch (answer) {
    case SignInRestoreRestore(:final candidate, :final target):
      if (!context.mounted) return SignInRestoreOutcome.enter;
      final hasData = await ref.read(phoneHasDataProvider)();
      if (!context.mounted) return SignInRestoreOutcome.enter;
      final exit = await openRestoreFlow(context, target: target, candidate: candidate, replaceExisting: hasData);
      await settleRestoreOffer(
        container,
        prefs: prefs,
        later: FoundLater(userId: userId, tag: tag, target: target, candidate: candidate),
        exit: exit,
      );
      return exit is RestoreExitSignIn ? SignInRestoreOutcome.switched : SignInRestoreOutcome.enter;
    case SignInRestoreWaiting(:final search, :final target):
      offerWhenFound(container, search: search, prefs: prefs, userId: userId, tag: tag, target: target);
    case SignInRestoreLookLater(:final offline, :final target):
      lookAgainLater(container, offline: offline, prefs: prefs, userId: userId, tag: tag, target: target);
    case SignInRestoreSkip() || null:
      // Skip for now, nothing of this account's, or Drive declined: the
      // backup stays in the cloud and can be restored from Settings.
      await prefs.setRestoreAsked(tag);
  }
  return SignInRestoreOutcome.enter;
}

/// How [SignInRestorePage] ended.
sealed class SignInRestoreAnswer {
  const SignInRestoreAnswer();
}

/// Restore [candidate] from [target].
class SignInRestoreRestore extends SignInRestoreAnswer {
  const SignInRestoreRestore(this.candidate, this.target);
  final BackupCandidate candidate;
  final BackupTarget target;
}

/// Skip for now, nothing found, or Drive declined: remembered.
class SignInRestoreSkip extends SignInRestoreAnswer {
  const SignInRestoreSkip();
}

/// "Continue without waiting": [search] is still running.
class SignInRestoreWaiting extends SignInRestoreAnswer {
  const SignInRestoreWaiting(this.search, this.target);
  final Future<List<BackupCandidate>> search;
  final BackupTarget target;
}

/// Continued after the look could not run ([offline], or the cloud did not
/// answer): look again later. Not remembered.
class SignInRestoreLookLater extends SignInRestoreAnswer {
  const SignInRestoreLookLater({required this.offline, required this.target});
  final bool offline;
  final BackupTarget target;
}

/// One screen of [SignInRestorePage].
sealed class _View {
  const _View();
}

class _Looking extends _View {
  const _Looking(this.target, {this.slow = false});
  final BackupTarget target;
  final bool slow;
}

/// `BkDriveAsk` (online): looking in Google Drive needs Google's OK once.
class _DriveAsk extends _View {
  const _DriveAsk();
}

/// `BkDriveDeclined` (online).
class _Declined extends _View {
  const _Declined();
}

/// `BkCheckProblem`: [offline], or [target] did not answer.
class _Problem extends _View {
  const _Problem(this.target, {required this.offline});
  final BackupTarget target;
  final bool offline;
}

/// `BkFound` (online): this account's backups, newest first.
class _Found extends _View {
  const _Found(this.target, this.yours, {required this.hiddenOthers, this.driveNone = false});
  final BackupTarget target;
  final List<BackupCandidate> yours;

  /// Another account's backup is in the same cloud (never shown here).
  final bool hiddenOthers;

  /// Google Drive was looked in too, and has none of theirs.
  final bool driveNone;
}

class _Controller extends ValueNotifier<_View> {
  _Controller({required this.discover, required this.userId, required this.done})
      : super(
          PatientAppPrefs.defaultBackupTarget() == BackupTarget.drive
              ? const _DriveAsk()
              : _Looking(PatientAppPrefs.defaultBackupTarget()),
        );

  final Future<List<BackupCandidate>> Function(BackupTarget) discover;
  final String userId;
  final void Function(SignInRestoreAnswer) done;

  Future<List<BackupCandidate>>? _pending;

  /// Found in iCloud, kept while Google Drive is looked in.
  _Found? _kept;
  BackupTarget _target = PatientAppPrefs.defaultBackupTarget();
  Timer? _slow;
  bool _disposed = false;

  void _show(_View v) {
    if (!_disposed) value = v;
  }

  @override
  void dispose() {
    _disposed = true;
    _slow?.cancel();
    super.dispose();
  }

  void start() {
    if (value case _Looking(:final target)) unawaited(look(target));
  }

  Future<void> look(BackupTarget target) async {
    _target = target;
    _show(_Looking(target));
    _slow?.cancel();
    final Future<List<BackupCandidate>> search;
    try {
      search = discover(target);
    } on Object {
      return _show(_Problem(target, offline: false));
    }
    _pending = search;
    _slow = Timer(_kSlowLook, () {
      if (value case _Looking(slow: false) when identical(_pending, search)) _show(_Looking(target, slow: true));
    });
    final List<BackupCandidate> found;
    try {
      found = await search;
    } on Object catch (e) {
      if (!identical(_pending, search) || _disposed) return;
      _slow?.cancel();
      return switch (e) {
        // Google Drive's access was declined (or its picker closed).
        BackupUnavailableException() when target == BackupTarget.drive => _show(const _Declined()),
        // No iCloud account on this iPhone: nothing to look in.
        BackupUnavailableException() => skip(),
        SocketException() || TimeoutException() => _show(_Problem(target, offline: true)),
        _ => _show(_Problem(target, offline: false)),
      };
    }
    // "Continue without waiting" was tapped: the look goes on without the page.
    if (!identical(_pending, search) || _disposed) return;
    _slow?.cancel();
    // The backup this installation wrote is already on this phone.
    final split = await partitionBackupsByOwner(found.where((c) => !c.thisDevice).toList(), userId);
    if (_disposed) return;
    if (split.yours.isEmpty) return leaveLook(driveNone: true);
    _show(_Found(target, split.yours, hiddenOthers: split.others.isNotEmpty));
  }

  void continueWithoutWaiting() {
    final search = _pending;
    _pending = null;
    _slow?.cancel();
    if (_kept != null) return leaveLook();
    if (search == null) return done(const SignInRestoreSkip());
    done(SignInRestoreWaiting(search, _target));
  }

  void lookInDrive() {
    if (value case final _Found found) _kept = found;
    _show(const _DriveAsk());
  }

  /// Ends the look on screen: back to what iCloud had, if anything, else in.
  void leaveLook({bool driveNone = false}) {
    final kept = _kept;
    if (kept == null) return skip();
    _kept = null;
    _target = kept.target;
    _show(_Found(kept.target, kept.yours, hiddenOthers: kept.hiddenOthers, driveNone: driveNone));
  }

  void restore(BackupCandidate c) => done(SignInRestoreRestore(c, _target));

  void skip() => done(const SignInRestoreSkip());

  void continueAfterProblem(bool offline) =>
      _kept != null ? leaveLook() : done(SignInRestoreLookLater(offline: offline, target: _target));

  /// The system Back: what the screen's own way out would do.
  void back() => switch (value) {
        _Looking() => continueWithoutWaiting(),
        _Problem(:final offline) => continueAfterProblem(offline),
        _DriveAsk() || _Declined() || _Found() => leaveLook(),
      };
}

/// Looks for the signed-in account's backup and offers it (see
/// [offerOwnBackupAfterSignIn]). Pops a [SignInRestoreAnswer].
class SignInRestorePage extends StatefulWidget {
  const SignInRestorePage({required this.s, required this.userId, required this.discover, super.key});

  final PatientAppState s;
  final String userId;
  final Future<List<BackupCandidate>> Function(BackupTarget) discover;

  @override
  State<SignInRestorePage> createState() => _SignInRestorePageState();
}

class _SignInRestorePageState extends State<SignInRestorePage> {
  late final _Controller _c = _Controller(discover: widget.discover, userId: widget.userId, done: _done);
  final _picked = ValueNotifier<int>(0);
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _c.start();
  }

  @override
  void dispose() {
    _c.dispose();
    _picked.dispose();
    super.dispose();
  }

  void _done(SignInRestoreAnswer answer) {
    if (_finished || !mounted) return;
    _finished = true;
    Navigator.of(context).pop(answer);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final r = s.strings.restore;
    Widget button(String id, String label, VoidCallback onTap, {BtnVariant v = BtnVariant.primary, IconData? icon}) =>
        BackupStepButton(s: s, id: id, label: label, onTap: onTap, variant: v, icon: icon);
    return ValueListenableBuilder<_View>(
      valueListenable: _c,
      builder: (context, view, _) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _c.back();
        },
        child: switch (view) {
          _Looking(:final target, :final slow) => BackupStep(
              s: s,
              foot: [
                if (slow) ...[
                  button(
                    'restore.continueWithoutWaiting',
                    r.si_continue_waiting,
                    _c.continueWithoutWaiting,
                    v: BtnVariant.secondary,
                  ),
                  Text(r.si_keep_looking, textAlign: TextAlign.center, style: Typo.meta(ar: s.rtl)),
                ],
              ],
              children: [
                RestoreSearching(s: s, title: r.search_title, body: r.search_in(backupCloudName(s, target))),
                if (slow) BackupNote(icon: LucideIcons.clock, body: r.si_slow),
              ],
            ),
          _DriveAsk() => BackupStep(
              s: s,
              foot: [
                button(
                  'restore.drive.look',
                  r.drive_ask_look,
                  () => unawaited(_c.look(BackupTarget.drive)),
                  icon: LucideIcons.search,
                ),
                button('restore.drive.skip', r.skip_now, _c.leaveLook, v: BtnVariant.ghost),
              ],
              children: [
                const Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(0, 4, 0, 18),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ExcludeSemantics(child: BackupCloudIcon(target: BackupTarget.drive, size: 64)),
                  ),
                ),
                BackupStepHeading(s: s, title: r.si_drive_title, body: r.drive_ask_body),
              ],
            ),
          _Declined() => _ProblemStep(
              s: s,
              icon: LucideIcons.folderX,
              title: r.declined_title,
              body: r.declined_body,
              note: r.si_declined_note,
              actions: [
                button('restore.tryAgain', r.try_again, _c.lookInDrive),
                button('restore.continueWithout', r.continue_without, _c.leaveLook, v: BtnVariant.ghost),
              ],
            ),
          _Problem(:final target, :final offline) => _ProblemStep(
              s: s,
              icon: offline ? LucideIcons.wifiOff : LucideIcons.cloudAlert,
              title: offline ? r.offline_title : r.unreached_title(backupCloudName(s, target)),
              body: offline ? r.si_offline_body : r.si_unreached_body(backupCloudName(s, target)),
              note: r.check_note,
              actions: [
                button('restore.tryAgain', r.try_again, () => unawaited(_c.look(target))),
                button(
                  'restore.continueWithout',
                  r.continue_without,
                  () => _c.continueAfterProblem(offline),
                  v: BtnVariant.ghost,
                ),
              ],
            ),
          _Found(:final target, :final yours, :final hiddenOthers, :final driveNone) => ValueListenableBuilder<int>(
              valueListenable: _picked,
              builder: (context, picked, _) => _FoundStep(
                s: s,
                target: target,
                yours: yours,
                hiddenOthers: hiddenOthers,
                picked: picked,
                onPick: (i) => _picked.value = i,
                onRestore: () => _c.restore(yours[picked.clamp(0, yours.length - 1)]),
                onSkip: _c.skip,
                driveNone: driveNone,
                onLookDrive: defaultTargetPlatform == TargetPlatform.iOS && target == BackupTarget.icloud && !driveNone
                    ? () {
                        _picked.value = 0;
                        _c.lookInDrive();
                      }
                    : null,
              ),
            ),
        },
      ),
    );
  }
}

/// `BkFound` signed in: "Restore your backup?" / "Choose a backup to
/// restore", this account's backups (`restore.candidate.<n>` when several),
/// the hidden-backup note, Restore (`restore.foundYours.restore`) and Skip
/// for now (`restore.foundYours.startFresh`), which deletes nothing.
class _FoundStep extends StatelessWidget {
  const _FoundStep({
    required this.s,
    required this.target,
    required this.yours,
    required this.hiddenOthers,
    required this.picked,
    required this.onPick,
    required this.onRestore,
    required this.onSkip,
    required this.driveNone,
    this.onLookDrive,
  });

  final PatientAppState s;
  final BackupTarget target;
  final List<BackupCandidate> yours;
  final bool hiddenOthers;
  final int picked;
  final ValueChanged<int> onPick;
  final VoidCallback onRestore;
  final VoidCallback onSkip;
  final bool driveNone;
  final VoidCallback? onLookDrive;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final many = yours.length > 1;
    final email = s.authEmail.trim();
    final lookDrive = onLookDrive;
    return BackupStep(
      s: s,
      foot: [
        BackupStepButton(
          s: s,
          id: 'restore.foundYours.restore',
          label: r.offer_restore,
          icon: LucideIcons.cloudDownload,
          onTap: onRestore,
        ),
        BackupStepButton(
          s: s,
          id: 'restore.foundYours.startFresh',
          label: r.skip_now,
          variant: BtnVariant.ghost,
          onTap: onSkip,
        ),
      ],
      children: [
        const BackupHero(icon: LucideIcons.history),
        BackupStepHeading(
          s: s,
          title: many ? r.si_title_many : r.si_title_one,
          body: many ? r.si_body_many : (email.isEmpty ? r.si_body_one_plain : r.si_body_one(email)),
        ),
        RestoreFoundRows(
          s: s,
          target: target,
          found: yours,
          picked: many ? picked : null,
          onPick: many ? onPick : null,
        ),
        if (hiddenOthers) ...[
          const SizedBox(height: 12),
          BackupNote(icon: LucideIcons.eyeOff, body: r.si_hidden_others),
        ],
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(2, 14, 2, 0),
          child: Text(r.found_skip_note, style: Typo.meta(ar: s.rtl)),
        ),
        if (driveNone) ...[
          const SizedBox(height: 14),
          LiveMessage(message: r.list_drive_none, child: BackupNote(body: r.list_drive_none)),
        ],
        if (lookDrive != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              identifier: 'restore.foundYours.drive',
              container: true,
              button: true,
              child: InkWell(
                onTap: lookDrive,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: 1,
                    child: Text(
                      r.si_drive_link,
                      style: Typo.bodyFace(s.rtl)
                          .copyWith(fontSize: FontSizes.body, fontWeight: FontWeight.w600, color: s.accent.d),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// `BkDriveDeclined` / `BkCheckProblem`: a grey icon, what happened, a note,
/// and the ways on.
class _ProblemStep extends StatelessWidget {
  const _ProblemStep({
    required this.s,
    required this.icon,
    required this.title,
    required this.body,
    required this.note,
    required this.actions,
  });

  final PatientAppState s;
  final IconData icon;
  final String title;
  final String body;
  final String note;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => BackupStep(
        s: s,
        foot: actions,
        children: [
          BackupHero(icon: icon, tone: BackupHeroTone.neutral),
          BackupStepHeading(s: s, title: title, body: body),
          BackupNote(body: note),
        ],
      );
}
