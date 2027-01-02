import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpException, SocketException;

import 'package:account/account.dart'
    show
        BackupCheckRow,
        BackupCloudIcon,
        BackupIconTile,
        BackupNote,
        BackupRowCard,
        BackupRowData,
        BackupSectionHeader,
        BackupSheetFrame,
        BackupTone,
        accountMessagesOf,
        accountProfileUseCaseProvider,
        accountStrings,
        formatBackupBytes,
        isolateBackupToken;
import 'package:auth/auth.dart'
    show OfflineAccountService, UserSignedOut, offlineAccountServiceProvider, signOutUseCaseProvider;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../update/update_gate_state.dart' show updateGateProvider;
import '../app_state.dart';
import '../auth/device_account_remover.dart' show kDeviceAccountFlowKeys, kDeviceAccountSessionTokens;
import '../auth/go_online_controller.dart' show GoOnlineController;
import '../backup/app_backup_prefs.dart';
import '../backup/backup_wiring.dart' show keptBackupIdProvider;
import '../kit.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_data_sheet.dart';
import '../own_sync/ui/own_sync_words.dart';
import '../prefs.dart';
import '../routes.dart';
import '../widgets/backup_step.dart';
import 'profile_subscreens.dart' show SubScreen;
import 'restore_mismatch.dart';

// ── What the welcome screen offers ─────────────────────────────────────────

/// The welcome screen's restore entry: none, or "Finish restore" for a
/// restore cut short (its database is in place but files are missing, or
/// its account was never set up). A new restore starts from signing in or
/// from "Use on this device only" (`device_only_detect.dart`).
enum RestoreOffer { none, finish }

/// Wrong passwords after which the unlock screen gives way to the
/// "That password doesn't open this backup" screen (`BK_ERRORS.wrongpw`).
const _kWrongPasswordScreen = 5;

/// No progress for this long while restoring: "Your connection is slow".
const _kSlowAfter = Duration(seconds: 12);

/// [RestoreOffer.finish] when a restored account is still to set up or a
/// restore was cut short; otherwise none. Searches no cloud. Never throws.
Future<RestoreOffer> restoreOfferFor(WidgetRef ref, {required AppBackupPrefs prefs}) async {
  try {
    if (prefs.restoredAccountPending) return RestoreOffer.finish;
    return await ref.read(restoreEngineProvider).incompleteRestore() != null ? RestoreOffer.finish : RestoreOffer.none;
  } on Object {
    return RestoreOffer.none;
  }
}

// ── The restored account the user still has to set up ──────────────────────

/// The account a restore brought back that is not set up on this phone yet,
/// so a restart in between still asks.
///
/// Set when a restore finishes and cleared once the account is entered,
/// kept as a device-only account, or discarded. Holds no health data, only
/// what the backup manifest says about the account, in the keychain; the
/// preferences only say whether to look there
/// ([AppBackupPrefs.restoredAccountPending]), so every sign-in does not cost
/// a keychain read. The flag is set before the record is written and cleared
/// after it is deleted: a kill in between leaves a flag with no record,
/// which the next read clears.
class RestoredAccountRecord {
  RestoredAccountRecord(this._keychain, this._prefs);

  static const storageKey = 'balsm.backup.restored_account';

  final SecureStorageWrapper _keychain;
  final AppBackupPrefs _prefs;

  Future<ManifestAccount?> read() async {
    if (!_prefs.restoredAccountPending) return null;
    final raw = await _keychain.readToken(storageKey);
    final account = _decode(raw);
    if (account == null) await _prefs.setRestoredAccountPending(false);
    return account;
  }

  Future<void> write(ManifestAccount a) async {
    await _prefs.setRestoredAccountPending(true);
    await _keychain.writeToken(storageKey, jsonEncode(a.toJson()));
  }

  Future<void> clear() async {
    await _keychain.deleteToken(storageKey);
    await _prefs.setRestoredAccountPending(false);
  }

  static ManifestAccount? _decode(String? raw) {
    if (raw == null) return null;
    try {
      return ManifestAccount.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }
}

/// Moves or deletes the rows and files a restore brought back for an account.
class RestoredData {
  RestoredData({
    required GeneratedDatabase Function() db,
    required UserFileStore Function() files,
    required Future<void> Function() reopen,
  })  : _db = db,
        _files = files,
        _reopen = reopen;

  final GeneratedDatabase Function() _db;
  final UserFileStore Function() _files;
  final Future<void> Function() _reopen;

  /// Hands [from]'s rows and files to [to]. The outbox is dropped: the
  /// restored rows belong to the old installation's sync, not [to]'s.
  /// [intoExisting]: [to] is the signed-in account, which may already own
  /// rows and files here. Its open screens resolved its self profile against
  /// the restored database before the rows were its own (creating an empty
  /// one), so [from]'s self profile is merged into it rather than becoming a
  /// second one, and the database is reopened: every provider re-reads it.
  Future<void> keep({required String from, required String to, bool intoExisting = false}) async {
    if (!intoExisting) {
      await rekeyOwner(_db(), from: from, to: to, dropOutbox: true);
      return _files().rekeyOwnerFiles(from: from, to: to);
    }
    await mergeOwner(_db(), from: from, to: to);
    await _files().mergeOwnerFiles(from: from, to: to);
    await _reopen();
  }

  /// Moves [from]'s rows and files into the signed-in account [to] as a
  /// separate family profile named [name] (`BkRestoreMismatch` "Add as a
  /// family profile"): nothing is merged into [to]'s own profile. The
  /// database is reopened, as for [keep] into an existing account.
  Future<void> adoptAsFamily({required String from, required String to, required String name}) async {
    await adoptOwnerAsDependent(_db(), from: from, to: to, displayName: name);
    await _files().mergeOwnerFiles(from: from, to: to);
    await _reopen();
  }

  /// Gives every provider a fresh connection to the database, after a merge
  /// restore wrote into it ("Add what's missing").
  Future<void> reopen() => _reopen();

  /// Deletes everything [owner] has on this phone.
  Future<void> discard(String owner) async {
    await discardOwner(_db(), owner: owner);
    await _files().deleteOwnerFiles(owner: owner);
  }
}

/// Read per call: a restore swaps the database underneath.
final restoredDataProvider = Provider<RestoredData>(
  (ref) => RestoredData(
    db: () => ref.read(appDatabaseProvider),
    files: () => ref.read(userFileStoreProvider),
    reopen: () async {
      await ref.read(reopenAppDatabaseProvider)();
      ref.invalidate(appDatabaseProvider);
    },
  ),
);

/// Gives `appDatabaseProvider` a fresh connection to the same file (the
/// app's `AppDatabaseHandle`). Overridden at bootstrap.
final reopenAppDatabaseProvider = Provider<Future<void> Function()>(
  (ref) => throw UnimplementedError('reopenAppDatabaseProvider must be overridden in bootstrap()'),
);

/// What [settleRestoredAccount] left the patient with.
enum SettleOutcome {
  /// Nothing waiting, or the choice was carried out: enter the app.
  enter,

  /// The choice could not be carried out: stay, and say so.
  failed,

  /// Signed out to sign in as the backup's owner: the sign-in screen is up.
  switched,
}

/// Run before entering the app after any sign-in: when a restored account is
/// waiting and the patient signed in to it, it is simply cleared. Signed in
/// to a different account, the patient chooses (`BkRestoreMismatch`): sign
/// in as the backup's owner, keep the data as a separate family profile, or
/// not restore it (it is removed from this phone; the backup in the cloud is
/// untouched). Back never discards: the choice stays until one is made.
Future<SettleOutcome> settleRestoredAccount(BuildContext context, WidgetRef ref, PatientAppState s) async {
  final record = RestoredAccountRecord(ref.read(secureStorageProvider), s.backup);
  final ManifestAccount restored;
  try {
    final pending = await record.read();
    if (pending == null) return SettleOutcome.enter;
    restored = pending;
  } on Object {
    return SettleOutcome.enter;
  }
  final current = ref.read(currentUserIdProvider)?.value;
  if (current == null) return SettleOutcome.enter;
  if (restored.id == current) {
    await record.clear();
    return SettleOutcome.enter;
  }
  if (!context.mounted) return SettleOutcome.failed;
  final nav = Navigator.of(context);
  final choice = await nav.push<MismatchChoice>(
    MaterialPageRoute<MismatchChoice>(
      settings: const RouteSettings(name: 'backup/restored_other_account'),
      builder: (ctx) => PopScope(
        canPop: false,
        child: RestoreMismatchPage(
          s: s,
          owner: restored,
          restored: true,
          canSignIn: restored.type == 'server' && s.accountMode != AccountMode.deviceOnly,
          onChoose: (c) => Navigator.pop(ctx, c),
        ),
      ),
    ),
  );
  if (choice == null) return SettleOutcome.failed;
  final data = ref.read(restoredDataProvider);
  final service = ref.read(backupServiceProvider);
  switch (choice) {
    case MismatchChoice.signIn:
      try {
        await ref.read(signOutUseCaseProvider).call();
      } on Object {
        // Tokens are cleared locally first; the record stays for the owner.
      }
      s
        ..resetForSignOut()
        ..setAccountMode(AccountMode.online)
        ..setAuthIntent(AuthIntent.signIn)
        ..setAuthContact(method: AuthMethod.email, email: restored.email ?? '')
        ..go(AppRoutes.phone);
      return SettleOutcome.switched;
    case MismatchChoice.family:
      try {
        await data.adoptAsFamily(from: restored.id, to: current, name: restoredOwnerName(restored));
        await record.clear();
      } on Object {
        return SettleOutcome.failed;
      }
      await _backUpAsOwn(service, s.backup);
      if (!nav.mounted) return SettleOutcome.enter;
      await nav.push<void>(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: 'backup/restored_family'),
          builder: (ctx) => RestoreFamilyDonePage(s: s, owner: restored, onContinue: () => Navigator.pop(ctx)),
        ),
      );
      return SettleOutcome.enter;
    case MismatchChoice.cancel:
      try {
        await data.discard(restored.id);
        await record.clear();
      } on Object {
        return SettleOutcome.failed;
      }
      return SettleOutcome.enter;
  }
}

/// The restored backup stays its owner's. When backup was on, the signed-in
/// account, which now holds that data as well, starts its own. Never throws:
/// the data is in place, and backup can be turned on again.
Future<void> _backUpAsOwn(BackupService service, AppBackupPrefs prefs) async {
  if (!prefs.isOnForOwner) return;
  try {
    await service.claim();
    await prefs.setEnabled(true);
    unawaited(service.flush().catchError((Object _) {}));
  } on Object {
    // Backup is off for this account.
  }
}

/// `BkRestoreDone asFamily`: the backup's owner is now a family profile of
/// the signed-in account; nothing was merged into its own. Back is Continue
/// (the flow's own scope, or this page's route popping).
class RestoreFamilyDonePage extends StatelessWidget {
  const RestoreFamilyDonePage({required this.s, required this.owner, required this.onContinue, super.key});

  final PatientAppState s;
  final ManifestAccount owner;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final name = restoredOwnerName(owner);
    return BackupStep(
      s: s,
      foot: [
        BackupStepButton(s: s, id: 'restore.familyDone', label: s.strings.common.continue_, onTap: onContinue),
      ],
      children: [
        const RestoreSuccessMark(),
        BackupStepHeading(s: s, title: r.family_done_title(name), body: r.family_done_body),
        RestoreWhoCard(s: s, name: name, detail: owner.email, color: AppColors.hueBlue, tag: r.sep_tag),
        const SizedBox(height: 14),
        BackupNote(body: r.family_done_note),
      ],
    );
  }
}

// ── The flow ────────────────────────────────────────────────────────────────

/// How the restore flow ended, for the screen that opened it.
sealed class RestoreExit {
  const RestoreExit();
}

/// Nothing restored to enter (Start fresh, or the patient backed out).
class RestoreExitFresh extends RestoreExit {
  const RestoreExitFresh();
}

/// The restored data now belongs to the account already on this phone.
class RestoreExitDone extends RestoreExit {
  const RestoreExitDone();
}

/// A device-only account now holds the restored data; enter the app.
class RestoreExitDeviceOnly extends RestoreExit {
  const RestoreExitDeviceOnly();
}

/// Sign in to the restored server account, [email] prefilled.
class RestoreExitSignIn extends RestoreExit {
  const RestoreExitSignIn({required this.email, this.provider});
  final String email;
  final String? provider;
}

/// How a backup is restored onto a phone that already has a journal
/// (`BkRestoreOnto`).
enum RestoreOntoChoice {
  /// "Add what's missing": keeps everything here, brings in what only the
  /// backup has.
  add,

  /// "Replace this phone's journal".
  replace,
}

/// Opens the restore flow over [context]; the result says what to do next.
/// See [RestoreFlow] for the parameters.
Future<RestoreExit?> openRestoreFlow(
  BuildContext context, {
  bool replaceExisting = false,
  bool replaceLockedAccount = false,
  bool deviceOnlySetup = false,
  BackupTarget? target,
  BackupCandidate? candidate,
  List<BackupCandidate>? found,
  int? generation,
  DateTime? generationAt,
}) =>
    Navigator.of(context).push<RestoreExit>(
      MaterialPageRoute<RestoreExit>(
        settings: const RouteSettings(name: 'backup/restore'),
        builder: (_) => RestoreFlow(
          replaceExisting: replaceExisting,
          replaceLockedAccount: replaceLockedAccount,
          deviceOnlySetup: deviceOnlySetup,
          target: target,
          candidate: candidate,
          found: found,
          generation: generation,
          generationAt: generationAt,
          exitOnSwitch: candidate != null,
        ),
      ),
    );

/// Backup history's Continue on an older copy (`BkHistory` → `BkRestoreOnto`):
/// finds this phone's own backup in the cloud it backs up to (the one the
/// key vault holds) and restores [version] of it, asking Add what's missing
/// or Replace first. Not found: says so, and nothing changes.
Future<void> restoreBackupVersion(BuildContext context, WidgetRef ref, BackupVersion version) async {
  final s = AppScope.of(context);
  final target = version.cloud ?? s.backup.target;
  final keptId = ref.read(keptBackupIdProvider);
  final engineFor = ref.read(restoreEngineForProvider);
  BackupCandidate? own;
  try {
    final id = await keptId();
    if (id != null) own = (await engineFor(target).discover()).where((c) => c.backupId == id).firstOrNull;
  } on Object {
    own = null;
  }
  if (!context.mounted) return;
  if (own == null) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(s.strings.restore.version_missing)));
    return;
  }
  await openRestoreFlow(
    context,
    replaceExisting: true,
    target: target,
    candidate: own,
    generation: version.generation,
    generationAt: version.createdAt,
  );
}

/// The owner's email as "This backup belongs to a Balsm account" shows it
/// (`BK_OWNER_MASKED`): its first letter, then dots, then the domain.
String maskedOwnerEmail(String email) {
  final at = email.indexOf('@');
  if (email.isEmpty || at == 0) return '••••';
  return '${email.substring(0, 1)}••••${at < 0 ? '' : email.substring(at)}';
}

/// One screen of the flow.
sealed class _RestoreView {
  const _RestoreView();
}

class _Loading extends _RestoreView {
  const _Loading([this.target]);

  /// Searching this cloud; null while working on something else.
  final BackupTarget? target;
}

/// Where to look: iCloud or Google Drive (iPhone, "Use on this device only").
class _PickCloud extends _RestoreView {
  const _PickCloud();
}

/// The backup chosen on "Use on this device only" is an online account's
/// ([account], `BkOwnedByAccount`): it is restored by signing in to it,
/// never as a device-only account. Nothing has been written.
class _OnlineOwner extends _RestoreView {
  const _OnlineOwner(this.account);
  final ManifestAccount account;
}

/// Google Drive may hold a backup, and looking needs Google's OK once
/// (`BkDriveAsk`, "This phone only"). Nothing is asked of Google yet.
class _DriveAsk extends _RestoreView {
  const _DriveAsk();
}

/// The backups found with no account on the phone (`BkFound` device mode):
/// one, or several to pick from, newest first. Whose it is shows after
/// unlocking.
class _Found extends _RestoreView {
  const _Found(this.found);
  final List<BackupCandidate> found;
}

/// Google Drive access was declined (`BkDriveDeclined`): nothing is lost,
/// and asking again is the patient's choice.
class _Declined extends _RestoreView {
  const _Declined();
}

/// The look could not be made (`BkCheckProblem`): [offline], or the cloud
/// did not answer. Never "no backup".
class _CheckProblem extends _RestoreView {
  const _CheckProblem({required this.offline});
  final bool offline;
}

/// The chosen backup is being opened with the key already on this phone
/// (`BkUnlocking`); a password is asked only if that fails.
class _Unlocking extends _RestoreView {
  const _Unlocking();
}

/// A device-only backup, unlocked, with no account on the phone
/// (`BkWhoseJournal`): whose journal it is, before anything is written.
class _Whose extends _RestoreView {
  const _Whose(this.account);
  final ManifestAccount account;
}

class _NoBackup extends _RestoreView {
  const _NoBackup(this.target);
  final BackupTarget target;
}

/// Several backups found with no account on the phone (a restore to finish,
/// or a locked account being replaced); the newest is picked.
class _Choose extends _RestoreView {
  const _Choose(this.yours);
  final List<BackupCandidate> yours;
}

/// Profile › Storage & sync › Restore from a backup, signed in
/// (`BkBackupsScreen`): this account's backups in [target], other accounts'
/// (and those of unknown owner) apart, and on iPhone a look in Google Drive
/// ([driveNone]: looked, nothing there).
class _Backups extends _RestoreView {
  const _Backups(this.target, this.yours, this.others, {this.driveNone = false});
  final BackupTarget target;
  final List<BackupCandidate> yours;
  final List<BackupCandidate> others;
  final bool driveNone;
}

/// Another account's backup, picked while signed in, unlocked and nothing
/// written yet (`BkSeparateProfile`): only ever added as a separate profile.
class _Separate extends _RestoreView {
  const _Separate(this.account);
  final ManifestAccount account;
}

/// The connection dropped while restoring (`BkRestoreProgress paused`):
/// carries on by itself once back online; nothing on the phone is lost.
class _Paused extends _RestoreView {
  const _Paused(this.stage, this.fraction);
  final String stage;
  final double fraction;
}

/// What a restore brought back, counted on the restored database once it is
/// in place (`BkRestoreDone` rows). A count of zero is left out.
class RestoredSummary {
  const RestoredSummary({this.profiles = 0, this.records = 0, this.files = 0, this.medicines = 0});
  final int profiles;
  final int records;
  final int files;
  final int medicines;
}

/// Counts what is on this phone now (right after a restore: what came back).
/// Counts only, never contents; null when the database cannot be read.
/// Overridden in tests.
final restoredSummaryProvider = Provider<Future<RestoredSummary?> Function()>(
  (ref) => () async {
    try {
      final db = ref.read(appDatabaseProvider);
      Future<int> live(String table) async {
        final columns = await db.customSelect('PRAGMA table_info("$table")').get();
        final soft = columns.any((c) => c.read<String>('name') == 'deleted_at');
        final row = await db
            .customSelect('SELECT COUNT(*) AS n FROM "$table"${soft ? ' WHERE deleted_at IS NULL' : ''}')
            .getSingle();
        return row.read<int>('n');
      }

      final files = await ref.read(userFileStoreProvider).listAll();
      return RestoredSummary(
        profiles: await live('health_profile'),
        records: await live('health_record'),
        files: files.length,
        medicines: await live('medications'),
      );
    } on Object {
      return null;
    }
  },
);

class _Password extends _RestoreView {
  const _Password({required this.wrong, this.tries = 0});
  final bool wrong;

  /// Wrong passwords so far; from the second the screen adds a hint.
  final int tries;
}

/// The password did not open the backup [tries] times (BkRestoreError
/// `wrongpw`), or the user said they forgot it ([tries] 0). Keep trying or
/// start fresh; the backup is never touched.
class _WrongPassword extends _RestoreView {
  const _WrongPassword({required this.tries});
  final int tries;
}

/// The backup has no password but a recovery key, or "Use your recovery
/// key" was picked (`BkRecoveryEnter`); [wrong]: the last key did not open it.
class _RecoveryKey extends _RestoreView {
  const _RecoveryKey({this.wrong = false});
  final bool wrong;
}

/// Replace was chosen with backup on: a copy of this phone is being saved to
/// its backup history first, so the replace can be undone.
class _SavingFirst extends _RestoreView {
  const _SavingFirst();
}

/// That copy could not be saved: try again, replace without it on purpose,
/// or cancel. Nothing on this phone has changed.
class _SaveFailed extends _RestoreView {
  const _SaveFailed();
}

/// The copy picked from the backup history is no longer in the backup.
class _VersionGone extends _RestoreView {
  const _VersionGone();
}

class _Unrecoverable extends _RestoreView {
  const _Unrecoverable();
}

class _Newer extends _RestoreView {
  const _Newer();
}

/// The backup's key was right but what it opens is not a usable backup: the
/// manifest or every database snapshot failed to decrypt or parse, or is
/// missing. Nothing on this phone was changed.
class _Damaged extends _RestoreView {
  const _Damaged();
}

class _Space extends _RestoreView {
  const _Space(this.neededBytes);
  final int neededBytes;
}

class _Busy extends _RestoreView {
  const _Busy();
}

/// A restore cut short earlier left the previous database aside on purpose.
/// Nothing here may delete it.
class _Blocked extends _RestoreView {
  const _Blocked();
}

class _Failed extends _RestoreView {
  const _Failed({this.searching = false, this.isSilent = false});

  /// iCloud gave no answer: the iPhone may want a password first.
  final bool isSilent;

  /// The cloud could not be searched (offline, or the account picker was
  /// cancelled): not "no backup", which is only said after a real look.
  final bool searching;
}

/// The restored data is in place and belongs to the account on this phone:
/// what came back, then Continue. [at] is when the backup was made, when
/// known.
class _Done extends _RestoreView {
  const _Done(this.at, {this.next, this.summary, this.backupTo, this.leftOut = 0});
  final DateTime? at;

  /// Shown on Continue instead of leaving: the device-only account's lock
  /// (`BkLockAfterRestore`), set right after "Everything's back".
  final _RestoreView? next;

  /// What came back; null when it could not be counted.
  final RestoredSummary? summary;

  /// Backup carries on to this cloud ("Getting the rest ready"); null when
  /// backup is off on this phone.
  final BackupTarget? backupTo;

  /// Items that were deleted while syncing, so they stay deleted.
  final int leftOut;
}

class _Progress extends _RestoreView {
  const _Progress(this.stage, this.fraction, {this.slow = false});
  final String stage;
  final double fraction;

  /// No progress for a while (`BkRestoreProgress slow`).
  final bool slow;
}

class _SignIn extends _RestoreView {
  const _SignIn(this.account);
  final ManifestAccount account;
}

/// Keep [account]'s restored data in a new device-only account, or discard
/// it (no account is signed in on this phone).
class _KeepOrDiscard extends _RestoreView {
  const _KeepOrDiscard(this.account);
  final ManifestAccount account;
}

/// The backup is [account]'s, and another account is signed in
/// (`BkRestoreMismatch`). [restored]: its data is already on this phone.
class _Mismatch extends _RestoreView {
  const _Mismatch(this.account, {required this.restored});
  final ManifestAccount account;
  final bool restored;
}

/// [account]'s data is now a family profile of the signed-in account
/// (`BkRestoreDone asFamily`).
class _FamilyDone extends _RestoreView {
  const _FamilyDone(this.account);
  final ManifestAccount account;
}

/// Set a password for the device-only account that keeps [account]'s data
/// (`BkLockAfterRestore`): its email comes from the backup; only the app
/// lock is new.
class _Lock extends _RestoreView {
  const _Lock(this.account, {this.error});
  final ManifestAccount account;
  final _LockError? error;
}

enum _LockError { short, failed }

/// The flow's logic. Never throws. Nothing new starts once the screen is
/// gone ([dispose]), but a restore already under way runs to its end.
class _RestoreFlowController extends ValueNotifier<_RestoreView> {
  _RestoreFlowController({
    required this.container,
    required this.prefs,
    required this.replaceExisting,
    required this.replaceLockedAccount,
    required this.chooseOnto,
    required this.exit,
    required this.forgetRecoveryKey,
    this.deviceOnlySetup = false,
    BackupTarget? target,
    this.preselected,
    List<BackupCandidate>? found,
    this.generation,
    this.generationAt,
  })  : _target = target ?? PatientAppPrefs.defaultBackupTarget(),
        _asked = target,
        _found = found ?? const [],
        super(const _Loading());

  /// The app's container, not the screen's `ref`: once the database swap has
  /// begun, invalidating the database and recording the restored account
  /// must happen even if the screen is gone.
  final ProviderContainer container;
  final AppBackupPrefs prefs;
  final bool replaceExisting;

  /// The phone's locked device-only account (Unlock's "Start over") is
  /// replaced: its credentials go once the backup is in place, and the
  /// restored account is set up as on a new phone.
  final bool replaceLockedAccount;

  /// "This phone already has your journal" (`BkRestoreOnto`) for the chosen
  /// backup: Add what's missing, Replace (confirmed), or null (Back).
  /// [canAdd]: an account is on this phone to add into.
  final Future<RestoreOntoChoice?> Function(BackupCandidate c, {required bool canAdd}) chooseOnto;
  final void Function(RestoreExit) exit;

  /// Clears the recovery key field once the key has opened the backup.
  final VoidCallback forgetRecoveryKey;

  /// A copy from the backup history to restore (`BkHistory`); null: the
  /// newest. [generationAt] is when it was made.
  final int? generation;
  final DateTime? generationAt;

  /// Opened from "Use on this device only" with no account on the phone: an
  /// online account's backup is not restored here (see [_OnlineOwner]).
  final bool deviceOnlySetup;

  /// The backup to restore, already found (the post-sign-in offer): no
  /// search, straight to its key.
  final BackupCandidate? preselected;

  BackupTarget _target;

  /// The cloud the flow was opened on; null: the platform's default (an
  /// iPhone with no account then asks where to look).
  final BackupTarget? _asked;

  /// With no account on the phone: the backups found (given, or searched),
  /// so "Choose another backup" can go back to them.
  List<BackupCandidate> _found;

  /// "Restore this journal" was tapped for the chosen backup
  /// (`BkWhoseJournal`).
  bool _whoseConfirmed = false;

  RestoreEngine? _engine;
  BackupCandidate? _candidate;
  BackupKeys? _keys;
  String _keySource = 'keychain';

  /// The restored accounts once the data is in place: from then on a retry
  /// goes back to setting them up, never to restoring again.
  List<ManifestAccount>? _restoredAccounts;

  /// The device-only account created for the restored data, so a retry
  /// after a later step failed does not try to create a second one.
  String? _deviceOnlyId;

  /// The backupId of a restore cut short: picked without asking, and not
  /// confirmed again (the phone already holds its database).
  String? _finishing;

  /// The restore being finished had put this phone's own data back, and the
  /// patient has been using it since: finishing asks like any other restore.
  bool _isOverOwnData = false;

  bool _finishes(BackupCandidate c) => c.backupId == _finishing && !_isOverOwnData;

  /// What the patient chose for another account's backup, once asked
  /// (`BkRestoreMismatch`); null until then.
  MismatchChoice? _choice;

  /// Wrong passwords typed for the chosen backup.
  int _wrongTries = 0;
  bool _disposed = false;

  /// How to restore onto this phone's data, once chosen for the chosen
  /// backup, so a retry after the connection dropped does not ask again.
  RestoreOntoChoice? _onto;

  /// Before a Replace: this phone's copy was saved, or the patient chose to
  /// replace without one.
  bool _saveSettled = false;

  /// Someone else's backup the patient chose to add as a separate profile
  /// (`BkSeparateProfile`), so a retry carries on without asking again.
  ManifestAccount? _separateOwner;

  /// The run adds to this phone ("Add what's missing", or a separate
  /// profile) rather than replacing it.
  bool get _adding => _onto == RestoreOntoChoice.add || _separateOwner != null;

  String get _mode => _adding ? 'add' : 'replace';

  /// Settings: the iCloud list, kept while Google Drive is looked in.
  _Backups? _list;

  /// Settings: the list last shown, for Back from a step after it.
  _Backups? _shownList;

  /// What came back, counted once the restore has ended.
  RestoredSummary? _summary;
  int _leftOut = 0;

  /// No progress for [_kSlowAfter]: the slow note.
  Timer? _slowTimer;

  /// While paused: carries on once the phone is back online.
  ProviderSubscription<AsyncValue<bool>>? _online;

  void _show(_RestoreView v) {
    if (!_disposed) value = v;
  }

  @override
  void dispose() {
    _disposed = true;
    _slowTimer?.cancel();
    _online?.close();
    super.dispose();
  }

  /// Signed in, from Profile › Storage & sync: the backups are listed
  /// (`BkBackupsScreen`), and Back from a step goes back to the list.
  bool get _settings => replaceExisting && preselected == null && _current != null;

  RestoredAccountRecord get _record => RestoredAccountRecord(container.read(secureStorageProvider), prefs);

  Future<void> start() async {
    ManifestAccount? pending;
    try {
      pending = await _record.read();
      if (pending == null) {
        final engine = container.read(restoreEngineProvider);
        _finishing = await engine.incompleteRestore();
        _isOverOwnData = _finishing != null && await engine.hasRolledBack();
      }
    } on Object {
      _finishing = null;
    }
    // The data is already restored; only its account is left to set up.
    if (pending != null) return _accounts([pending]);
    if (preselected case final c?) {
      try {
        _engine = container.read(restoreEngineForProvider)(_target);
      } on Object {
        return _show(const _Failed(searching: true));
      }
      return choose(c);
    }
    if (deviceOnlySetup && _finishing == null) {
      // Found quietly in iCloud ("Restore my journal"): offered as found.
      if (_found.isNotEmpty) {
        try {
          _engine = container.read(restoreEngineForProvider)(_target);
        } on Object {
          return _show(const _CheckProblem(offline: false));
        }
        return _show(_Found(_found));
      }
      // Google Drive asks first; an iPhone whose iCloud could not be looked
      // at picks the cloud.
      if (_asked == BackupTarget.drive) return _show(const _DriveAsk());
      if (_asked == null && defaultTargetPlatform == TargetPlatform.iOS) return _show(const _PickCloud());
    }
    await search(_target);
  }

  /// Where to look, picked on [_PickCloud]: Google Drive explains Google's
  /// one-time OK first.
  Future<void> pick(BackupTarget target) async {
    if (target == BackupTarget.drive) {
      _target = target;
      return _show(const _DriveAsk());
    }
    await search(target);
  }

  /// Back to "You may have a Balsm backup in Google Drive" (Try again after
  /// access was declined).
  void askDrive() => _show(const _DriveAsk());

  /// Settings on iPhone: "Look in Google Drive", from the iCloud list.
  void lookInDrive() {
    if (value case final _Backups list) _list = list;
    _show(const _DriveAsk());
  }

  /// Back to the Settings list, if there is one; else whether to leave.
  bool backToList() {
    final list = _shownList;
    if (list == null) return false;
    _target = list.target;
    _show(list);
    return true;
  }

  /// More than one backup was found: "Choose another backup" can go back.
  bool get canChooseAnother => _found.length > 1;

  void chooseAnother() => _show(_Found(_found));

  /// "Restore this journal" (`BkWhoseJournal`): restores the chosen backup.
  Future<void> confirmWhose() async {
    _whoseConfirmed = true;
    _show(const _Loading());
    await _proceed();
  }

  /// Looks for backups in [target]. Google Drive may ask for an account.
  Future<void> search(BackupTarget target) async {
    _target = target;
    _show(_Loading(target));
    final List<BackupCandidate> found;
    try {
      _engine = container.read(restoreEngineForProvider)(target);
      found = await _engine!.discover();
    } on Object catch (e, st) {
      _telemetry.searchFailed(target.name, e, st);
      // Offline, or the Google account picker was cancelled: not "no backup".
      if (_settings && _list != null && e is BackupUnavailableException) return _show(const _Declined());
      if (!deviceOnlySetup) return _show(_Failed(searching: true, isSilent: e is BackupNotAnsweringException));
      return _show(
        switch (e) {
          // Google Drive's access was declined (or its picker closed).
          BackupUnavailableException() when target == BackupTarget.drive => const _Declined(),
          SocketException() || TimeoutException() => const _CheckProblem(offline: true),
          _ => const _CheckProblem(offline: false),
        },
      );
    }
    final finishing = found.where((c) => c.backupId == _finishing).toList();
    final candidates = finishing.isNotEmpty ? finishing : found;
    // Settings on iPhone, nothing in Google Drive: back to the iCloud list,
    // which now says so.
    if (_list case final list? when candidates.isEmpty && target == BackupTarget.drive) {
      _target = list.target;
      return _show(_list = _shownList = _Backups(list.target, list.yours, list.others, driveNone: true));
    }
    if (candidates.isEmpty) return _show(_NoBackup(target));
    final current = _current;
    // No account on the phone: what was found is shown, one or several;
    // whose it is shows once it is unlocked.
    if (deviceOnlySetup && current == null && finishing.isEmpty) {
      _found = candidates;
      return _show(_Found(candidates));
    }
    if (finishing.isNotEmpty || current == null) {
      if (candidates.length == 1) return choose(candidates.single);
      return _show(_Choose(candidates));
    }
    // Signed in: this account's backups first; other accounts' (and those of
    // unknown owner) are listed apart and only restored when picked.
    final split = await partitionBackupsByOwner(candidates, current);
    _show(_shownList = _Backups(target, split.yours, split.others));
  }

  Future<void> choose(BackupCandidate c) async {
    if (_candidate?.backupId != c.backupId) {
      _wrongTries = 0;
      _whoseConfirmed = false;
      _onto = null;
      _saveSettled = false;
      _separateOwner = null;
      _choice = null;
    }
    _candidate = c;
    _show(const _Unlocking());
    await _resolve(null);
  }

  Future<void> submitPassword(String password) async {
    if (password.isEmpty) return;
    _show(const _Loading());
    await _resolve(password);
  }

  /// "Forgot the password?": what that means, and the ways on.
  void forgotPassword() => _show(const _WrongPassword(tries: 0));

  /// Back to the password from the wrong-password screen.
  void askPasswordAgain() => _show(_Password(wrong: false, tries: _wrongTries));

  /// The chosen backup has a recovery key (`BkForgotPw` offers it).
  bool get hasRecoveryKey => _candidate?.header.recoveryKey != null;

  /// The chosen backup has a password to go back to.
  bool get hasPassword => _candidate?.header.wrappedKey != null;

  /// "Use your recovery key" (`BkRecoveryEnter`), always with an empty
  /// field (a key typed before is not carried back in).
  void useRecoveryKey() {
    forgetRecoveryKey();
    _show(const _RecoveryKey());
  }

  /// What the phone's Back does on [view] when its page's back arrow goes to
  /// an earlier step of this flow (the same step); null where Back leaves.
  VoidCallback? stepBack(_RestoreView view) => switch (view) {
        _WrongPassword(tries: 0) => askPasswordAgain,
        _RecoveryKey() when hasPassword => forgotPassword,
        _Separate() => cancelSeparate,
        _SaveFailed() => cancelReplace,
        _ => null,
      };

  /// The key was edited after a wrong one: the error goes.
  void recoveryKeyEdited() {
    if (value case _RecoveryKey(wrong: true)) _show(const _RecoveryKey());
  }

  /// Unlocks with the recovery key typed in [text]; nothing happens until it
  /// reads as a key. The key is never logged or kept.
  Future<void> submitRecoveryKey(String text) async {
    final key = RecoveryKey.tryParse(text);
    if (key == null) return;
    _show(const _Loading());
    await _resolve(null, recoveryKey: key);
  }

  /// The restored data is in place: says so, then [done] leaves.
  void _finished() => _show(_done());

  /// "Everything's back" for the chosen backup: what came back, and where
  /// backup carries on.
  _Done _done({_RestoreView? next}) => _Done(
        _backupAt,
        next: next,
        summary: _summary,
        leftOut: _leftOut,
        // Added to: this phone keeps backing up where it did.
        backupTo: prefs.enabled ? (_adding ? prefs.target : _target) : null,
      );

  /// When the copy being restored was made.
  DateTime? get _backupAt => generationAt ?? _candidate?.header.createdAt;

  /// Continue on the done screen: the step it leads to, else leave.
  void done() {
    if (value case _Done(next: final next?)) return _show(next);
    exit(const RestoreExitDone());
  }

  Future<void> _resolve(String? password, {RecoveryKey? recoveryKey}) async {
    final engine = _engine;
    final c = _candidate;
    if (engine == null || c == null || _disposed) return;
    final KeyResolution resolution;
    try {
      resolution = await engine.resolveKey(c, password: password, recoveryKey: recoveryKey);
    } on RestoreWrongRecoveryKeyException {
      return _show(const _RecoveryKey(wrong: true));
    } on RestoreWrongPasswordException {
      _wrongTries++;
      return _show(
        _wrongTries >= _kWrongPasswordScreen
            ? _WrongPassword(tries: _wrongTries)
            : _Password(wrong: true, tries: _wrongTries),
      );
    } on Object catch (e, st) {
      _telemetry.unexpected(BackupStage.restore, e, st);
      return _show(const _Failed());
    }
    switch (resolution) {
      // No password, only a recovery key: straight to it.
      case PasswordNeeded(password: false, recoveryKey: true):
        _show(const _RecoveryKey());
      case PasswordNeeded():
        _show(_Password(wrong: false, tries: _wrongTries));
      case Unrecoverable():
        _show(const _Unrecoverable());
      case KeyResolved(:final keys):
        _keys = keys;
        _keySource = switch ((password, recoveryKey)) {
          (_, _?) => 'recovery_key',
          (_?, null) => 'password',
          _ => 'keychain',
        };
        if (recoveryKey != null) forgetRecoveryKey();
        await _begin();
    }
  }

  /// Checks the backup fits and whose it is (another account's asks first,
  /// before anything is written), asks before replacing this phone's data,
  /// then restores.
  Future<void> _begin() async {
    final engine = _engine;
    final c = _candidate;
    final keys = _keys;
    if (engine == null || c == null || keys == null) return;
    final List<ManifestAccount> owners;
    try {
      owners = await engine.preflight(c, keys, generation: generation);
    } on Object catch (e, st) {
      return _failed(e, st);
    }
    if (_disposed) return;
    final current = _current;
    final owner = owners.firstOrNull;
    final finishing = _finishes(c);
    // Another account's backup, signed in: only ever a separate profile,
    // asked before anything is written.
    if (!finishing && _choice == null && current != null && owner != null && !owners.any((a) => a.id == current)) {
      if (_separateOwner case final chosen? when chosen.id == owner.id) return _mergeSeparate(chosen, current);
      return _show(_Separate(owner));
    }
    if (!finishing && deviceOnlySetup && current == null && owner != null) {
      // An online account's backup: restored only by signing in to it, so it
      // is never turned into a device-only account.
      if (owner.type == 'server') return _show(_OnlineOwner(owner));
      // A device-only journal: whose it is, before anything is written.
      if (!_whoseConfirmed) return _show(_Whose(owner));
    }
    await _proceed();
  }

  /// Asks how to restore onto this phone's data (`BkRestoreOnto`), then
  /// adds what's missing, or saves this phone first and replaces it.
  Future<void> _proceed() async {
    final engine = _engine;
    final c = _candidate;
    final keys = _keys;
    if (engine == null || c == null || keys == null) return;
    final finishing = _finishes(c);
    if ((replaceExisting || _isOverOwnData) && !finishing && _onto == null) {
      final choice = await chooseOnto(c, canAdd: _current != null);
      if (choice == null) {
        // Nothing chosen: nothing written. Back to the list, else leave.
        if (_disposed || backToList()) return;
        return exit(const RestoreExitFresh());
      }
      _onto = choice;
    }
    // The screen closed while the key was resolved or the page was up: stop
    // before anything is written.
    if (_disposed) return;
    if (_onto == RestoreOntoChoice.add) {
      final current = _current;
      if (current == null) return _show(const _Failed());
      // Nothing is replaced and no account changes: no target, takeover or
      // password to record; this phone keeps its own backup.
      if (!await _merge(engine, c, keys, MergeOwnAccount(current))) return;
      if (c.backupId == _finishing) await engine.forgetIncomplete();
      await _dropDetailsOfOnline();
      _summary = await container.read(restoredSummaryProvider)();
      return _finished();
    }
    // Replace with backup on: this phone as it is now goes to its backup
    // history first, so the replace can be undone.
    if (_onto == RestoreOntoChoice.replace && !_saveSettled && prefs.active) {
      _show(const _SavingFirst());
      final saved = await _saveFirst();
      if (_disposed) return;
      if (!saved) return _show(const _SaveFailed());
      _saveSettled = true;
    }
    _log(ProductEvent.restoreStarted, {'target': _target.name, 'mode': _mode});
    await _run(engine, c, keys);
  }

  /// Saves this phone to its backup history before a Replace; false when it
  /// could not be. A copy of this phone's own history about to be restored
  /// is kept by that run.
  Future<bool> _saveFirst() async {
    try {
      return await container.read(backupServiceProvider).saveBeforeReplace(keep: generation);
    } on Object catch (e, st) {
      _telemetry.unexpected(BackupStage.restore, e, st);
      return false;
    }
  }

  /// "Try again" on [_SaveFailed].
  Future<void> retrySave() async {
    _show(const _SavingFirst());
    await _proceed();
  }

  /// "Replace without a copy" on [_SaveFailed]: a deliberate choice.
  Future<void> replaceWithoutCopy() async {
    _saveSettled = true;
    _show(const _Loading());
    await _proceed();
  }

  /// Cancel on [_SaveFailed]: nothing was written. Back to the list, else
  /// leave; picking the backup again asks again.
  void cancelReplace() {
    _onto = null;
    _saveSettled = false;
    if (!backToList()) exit(const RestoreExitFresh());
  }

  /// "Add as a separate profile" (`BkSeparateProfile`): the backup's owner is
  /// added to this account as a separate family profile. Nothing on this
  /// phone is replaced, and nothing is merged into the patient's own profile.
  Future<void> addSeparate(ManifestAccount account) async {
    final current = _current;
    if (current == null) return _show(const _Failed());
    _separateOwner = account;
    await _mergeSeparate(account, current);
  }

  Future<void> _mergeSeparate(ManifestAccount account, String current) async {
    final engine = _engine;
    final c = _candidate;
    final keys = _keys;
    if (engine == null || c == null || keys == null || _disposed) return;
    final into = MergeAsSeparateProfile(from: account.id, to: current, displayName: restoredOwnerName(account));
    if (!await _merge(engine, c, keys, into)) return;
    _log(ProductEvent.restoreKeptAsFamily, {'target': _target.name});
    _show(_FamilyDone(account));
  }

  /// Cancel on [_Separate]: nothing was written. Back to the list, else leave.
  void cancelSeparate() {
    _separateOwner = null;
    if (!backToList()) exit(const RestoreExitFresh());
  }

  /// "Stop and finish later" while paused: the phone keeps what it had, and
  /// the restore is offered again (Home, next launch, Settings).
  void stopLater() => exit(const RestoreExitFresh());

  void _watchSlow(String stage, double fraction) {
    _slowTimer?.cancel();
    _slowTimer = Timer(_kSlowAfter, () {
      if (value case _Progress(slow: false)) _show(_Progress(stage, fraction, slow: true));
    });
  }

  /// The connection dropped while restoring: wait, and carry on by itself
  /// when the phone comes back online (or on Try now).
  void _paused(String stage, double fraction) {
    _slowTimer?.cancel();
    _show(_Paused(stage, fraction));
    _online?.close();
    _online = container.listen<AsyncValue<bool>>(onlineProvider, (previous, next) {
      if (previous?.value == false && next.value == true && value is _Paused) unawaited(retry());
    });
  }

  static bool _isNetwork(Object e) => e is SocketException || e is TimeoutException || e is HttpException;

  /// The answer on "This backup belongs to someone else". Before the
  /// restore: Don't restore leaves (nothing was written); the others
  /// restore, then sign in as the owner or keep it as a family profile.
  /// After it: Don't restore removes the restored data from this phone.
  Future<void> mismatch(ManifestAccount account, MismatchChoice choice, {required bool restored}) async {
    _choice = choice;
    if (!restored) {
      if (choice == MismatchChoice.cancel) return exit(const RestoreExitFresh());
      _show(const _Loading());
      return _proceed();
    }
    switch (choice) {
      case MismatchChoice.signIn:
        _show(_SignIn(account));
      case MismatchChoice.family:
        await _adopt(account);
      case MismatchChoice.cancel:
        await discard(account);
    }
  }

  /// Keeps [account]'s restored data in the signed-in account as a family
  /// profile.
  Future<void> _adopt(ManifestAccount account) async {
    final current = _current;
    if (current == null) return _show(_Mismatch(account, restored: true));
    _show(const _Loading());
    try {
      await container
          .read(restoredDataProvider)
          .adoptAsFamily(from: account.id, to: current, name: restoredOwnerName(account));
      await _record.clear();
    } on Object {
      return _show(const _Failed());
    }
    await _backUpAsOwn(container.read(backupServiceProvider), prefs);
    _log(ProductEvent.restoreKeptAsFamily, {'target': _target.name});
    _show(_FamilyDone(account));
  }

  /// Retries the last step that failed.
  Future<void> retry() async {
    _online?.close();
    _online = null;
    final restored = _restoredAccounts;
    if (restored != null) return _accounts(restored);
    if (_keys != null) return _begin();
    if (_candidate != null) return choose(_candidate!);
    await search(_target);
  }

  /// Follows a restore or a merge ([run]) to its end with progress; null
  /// when it stopped (paused, or failed), which is already shown.
  /// [swaps]: a restore, which may have replaced the database file.
  Future<List<ManifestAccount>?> _follow(Stream<RestoreProgress> Function() run, {required bool swaps}) async {
    var stage = 'manifest';
    var fraction = 0.0;
    _show(const _Progress('manifest', 0));
    _watchSlow(stage, fraction);
    List<ManifestAccount>? accounts;
    try {
      await for (final p in run()) {
        switch (p) {
          case RestoreStep():
            stage = p.stage;
            fraction = p.fraction;
            _show(_Progress(stage, fraction));
            _watchSlow(stage, fraction);
          case RestoreDone(accounts: final a, :final leftOut):
            accounts = a;
            _leftOut = leftOut;
        }
      }
    } on Object catch (e, st) {
      _slowTimer?.cancel();
      // The connection dropped: the engine put the phone back as it was and
      // keeps what it fetched; it carries on once back online.
      if (_isNetwork(e)) {
        _log(ProductEvent.restorePaused, {'target': _target.name});
        _paused(stage, fraction);
        return null;
      }
      _failed(e, st);
      return null;
    } finally {
      // The engine closed the database (if it got that far) and moved a
      // file into its place, or put the old one back: every provider
      // reopens whichever is there now.
      if (swaps) container.invalidate(appDatabaseProvider);
    }
    _slowTimer?.cancel();
    return accounts ?? const [];
  }

  /// "Add what's missing" ([into]: this account, or a separate profile):
  /// brings in what only the backup has, then reopens the database so every
  /// screen reads it. False when it stopped (already shown).
  Future<bool> _merge(RestoreEngine engine, BackupCandidate c, BackupKeys keys, MergeInto into) async {
    _log(ProductEvent.restoreStarted, {'target': _target.name, 'mode': _mode});
    final accounts = await _follow(() => engine.merge(c, keys, into: into, generation: generation), swaps: false);
    if (accounts == null) return false;
    try {
      await container.read(restoredDataProvider).reopen();
    } on Object {
      // The rows are in; screens read them once they next open the database.
    }
    _log(ProductEvent.restoreCompleted, {'target': _target.name, 'key_source': _keySource, 'mode': _mode});
    return true;
  }

  /// An online account's details are the server's: ones the backup held from
  /// when it was device-only are not kept.
  Future<void> _dropDetailsOfOnline() async {
    if (_current == null) return;
    try {
      final mode = await container.read(secureStorageProvider).readToken(kAccountModeKey);
      if (AccountMode.fromWire(mode) == AccountMode.deviceOnly) return;
      await container.read(accountProfileUseCaseProvider).dropLocal();
    } on Object {
      // Never read for an online account, so left unused at worst.
    }
  }

  Future<void> _run(RestoreEngine engine, BackupCandidate c, BackupKeys keys) async {
    final accounts = await _follow(() => engine.restore(c, keys, generation: generation), swaps: true);
    if (accounts == null) return;
    // The restored backup is this phone's now: later backups go on in the
    // cloud it came from (not a fresh copy in the default one), and deleting
    // the backup or an account reaches it.
    try {
      await prefs.setTarget(_target);
      final current = _current;
      final owner = accounts.any((a) => a.id == current) ? current : accounts.firstOrNull?.id;
      _wasOn = current != null && prefs.enabled;
      await container.read(backupServiceProvider).onRestored(_target, c.backupId, account: owner);
      await prefs.refreshOwner();
      await _carryOnBackingUp();
    } on Object catch (e, st) {
      // Backups would then start a copy in the saved target; the restored
      // one stays reachable from the restore flow.
      _telemetry.unexpected(BackupStage.restore, e, st);
    }
    await _dropDetailsOfOnline();
    _log(ProductEvent.restoreCompleted, {'target': _target.name, 'key_source': _keySource, 'mode': _mode});
    _summary = await container.read(restoredSummaryProvider)();
    if (replaceLockedAccount) {
      try {
        // Recorded first: a kill between the two still leaves the restored
        // account to finish setting up (Welcome's "Finish restore").
        final first = accounts.firstOrNull;
        if (first != null) await _record.write(first);
        await _dropLockedAccount(accounts);
      } on Object {
        // The restored data is in place; dropping the locked account's keys
        // is retried when the restored account is set up.
      }
    }
    // The backup carried on is the restored one, with its password if it has
    // one, however its key was found.
    if (_keySource == 'password' || c.header.wrappedKey != null) {
      try {
        await prefs.setPasswordSet(true);
      } on Object {
        // Only the settings' "Password: set" line depends on it.
      }
    }
    await _accounts(accounts);
  }

  /// Choosing a backup to restore answers the one-time "Back up to
  /// iCloud / Google Drive?" ask (`maybeShowBackupConsent`): the patient
  /// picked the cloud and agreed to it on the phone that made the backup. So
  /// backup is turned on, in the cloud restored from, which records consent
  /// and keeps the ask away. The restore already made the restored backupId
  /// this phone's and marked its takeover pending (`RestoreEngine.restore`),
  /// so backups carry on in that backup set, not a new one; nothing runs
  /// until the restored account is set up (`restoreUnsettled`), and the
  /// first run takes the backup over from the phone that wrote it (the
  /// spec's one-active-phone rule: that phone then stops). A patient who
  /// already answered the ask on this phone (backup on, turned off, or "Not
  /// now") keeps that answer.
  Future<void> _carryOnBackingUp() async {
    if (prefs.isOnForOwner || prefs.ownerConsentAt != null || prefs.consentDeclined) return;
    await prefs.setEnabled(true);
    _log(ProductEvent.backupEnabled, {'target': _target.name});
  }

  /// Sets up the restored account. A manifest holds the one account the
  /// phone had (the app keeps one account per phone, see
  /// `AppBackupAccountsReader`), so the first is the one to set up.
  Future<void> _accounts(List<ManifestAccount> accounts) async {
    _restoredAccounts = accounts;
    final account = accounts.firstOrNull;
    if (account == null) return _finished();
    final current = _current;
    if (current != null && accounts.any((a) => a.id == current)) {
      await _record.clear();
      return _finished();
    }
    await _record.write(account);
    if (current != null) {
      return switch (_choice) {
        MismatchChoice.family => _adopt(account),
        MismatchChoice.signIn when account.type == 'server' => _show(_SignIn(account)),
        _ => _show(_Mismatch(account, restored: true)),
      };
    }
    if (account.type == 'server') return _show(_SignIn(account));
    // From the device-only setup: "Everything's back", then the app lock.
    _show(deviceOnlySetup ? _done(next: _Lock(account)) : _Lock(account));
  }

  /// A signed-in account is on this phone: signing in to the restored one
  /// means signing out of it first.
  bool get hasCurrentAccount => _current != null;

  /// The patient signs in to the restored server account; the check that it
  /// is the same account runs after sign-in ([settleRestoredAccount]).
  void signIn(ManifestAccount account) =>
      exit(RestoreExitSignIn(email: account.email ?? '', provider: account.provider));

  /// With an account signed in here, back to the choice (keeping the data
  /// on this phone as a device-only account is only for a phone with none).
  void cantSignIn(ManifestAccount account) =>
      _show(_current != null ? _Mismatch(account, restored: true) : _KeepOrDiscard(account));

  void keepOnDevice(ManifestAccount account) => _show(_Lock(account));

  Future<void> discard(ManifestAccount account) async {
    _show(const _Loading());
    try {
      await container.read(restoredDataProvider).discard(account.id);
      await _record.clear();
    } on Object {
      return _show(const _Failed());
    }
    // The account here goes on without that data, and backs up as before.
    if (_wasOn) await _backUpAsOwn(container.read(backupServiceProvider), prefs);
    exit(const RestoreExitFresh());
  }

  /// The account already on this phone, if the restored data may go into
  /// it. A locked account being replaced never counts.
  String? get _current => replaceLockedAccount ? null : container.read(currentUserIdProvider)?.value;

  /// Whether the account here backed up before the restore, which made the
  /// backup the restored account's.
  bool _wasOn = false;

  bool _lockedDropped = false;

  /// Removes the locked device-only account the patient could not open: its
  /// credentials and flow keys, and its files unless the backup restored the
  /// same account (they are the restored ones then). Its rows went with the
  /// replaced database. Signed out, so nothing reads as that account.
  Future<void> _dropLockedAccount(List<ManifestAccount> restored) async {
    if (_lockedDropped) return;
    final keychain = container.read(secureStorageProvider);
    final pinned = await keychain.readToken(GoOnlineController.kLocalId);
    final locked =
        (pinned != null && pinned.isNotEmpty) ? pinned : await keychain.readToken(OfflineAccountService.kUserId);
    final hasLocked = locked != null && locked.isNotEmpty;
    if (hasLocked && !restored.any((a) => a.id == locked)) {
      await container.read(userFileStoreProvider).deleteOwnerFiles(owner: locked);
    }
    await Future.forEach([...kDeviceAccountFlowKeys, ...kDeviceAccountSessionTokens], keychain.deleteToken);
    await container.read(offlineAccountServiceProvider).wipe();
    _lockedDropped = true;
    if (hasLocked) container.read(eventBusProvider).publish(UserSignedOut(userId: UserId.value(locked)));
  }

  /// Creates the device-only account that keeps [account]'s data. A
  /// device-only account keeps its own id, so the data stays where it is and
  /// a later restore of this backup recognises the account as the same one.
  /// A server account the patient could not sign in to gets a new local id
  /// (its server id is not a device-only account's to take), and its rows and
  /// files move to it.
  Future<void> lock(ManifestAccount account, {required String email, required String password}) async {
    if (password.length < OfflineAccountService.minPasswordLength) {
      return _show(_Lock(account, error: _LockError.short));
    }
    _show(const _Loading());
    try {
      if (replaceLockedAccount && _deviceOnlyId == null) await _dropLockedAccount(_restoredAccounts ?? const []);
      final id = _deviceOnlyId ??= await container.read(offlineAccountServiceProvider).create(
            email: email,
            password: password,
            id: account.type == 'device_only' ? account.id : null,
          );
      await container.read(restoredDataProvider).keep(from: account.id, to: id);
      await container.read(backupServiceProvider).accountMoved(from: account.id, to: id);
      await prefs.refreshOwner();
      await _record.clear();
    } on Object {
      return _show(_Lock(account, error: _LockError.failed));
    }
    exit(const RestoreExitDeviceOnly());
  }

  void _failed(Object e, StackTrace stackTrace) {
    final (view, errorClass) = switch (e) {
      RestoreNewerVersionException() => (const _Newer(), 'newer_version'),
      RestoreInsufficientSpaceException(:final neededBytes) => (_Space(neededBytes), 'insufficient_space'),
      BackupBusyException() => (const _Busy(), 'busy'),
      RestoreVersionGoneException() => (const _VersionGone(), 'version_gone'),
      RestoreInterruptedException() => (const _Blocked(), 'interrupted'),
      // Past the key (a wrong password never gets here: [_resolve] reports
      // it), these are the backup's own content failing: a manifest that does
      // not decrypt or parse, or a missing manifest or snapshot, or no
      // snapshot that opens (the engine's StateErrors; [RestoreInterruptedException],
      // also a StateError, is matched above).
      BackupDecryptException() || StateError() => (const _Damaged(), 'damaged'),
      BackupUnavailableException() => (const _Failed(), 'unavailable'),
      BackupNotAnsweringException() => (const _Failed(isSilent: true), 'not_answering'),
      SocketException() || TimeoutException() => (const _Failed(), 'network'),
      _ => (const _Failed(), 'other'),
    };
    _telemetry
      ..unexpected(BackupStage.restore, e, stackTrace, errorClass: errorClass)
      // An error is not also a `key` event: crash reporting would hold it twice.
      ..event(
        ProductEvent.restoreFailed,
        props: {'target': _target.name, 'error_class': errorClass, 'mode': _mode},
        key: isExpectedBackupError(e),
      );
    _show(view);
  }

  /// "Update Balsm": this platform's store page from the update check, else
  /// the download page (the update sheet's own fallback).
  Future<void> openUpdate() async {
    try {
      await launchUrl(Uri.parse(container.read(updateGateProvider).info.url), mode: LaunchMode.externalApplication);
    } on Object {
      // Nothing to open it with; the screen stays.
    }
  }

  /// "Contact support": an email to Balsm support, with nothing about the
  /// backup in it.
  Future<void> contactSupport() async {
    try {
      await launchUrl(
        Uri(scheme: 'mailto', path: StatusScreen.supportEmail, query: 'subject=Balsm support'),
        mode: LaunchMode.externalApplication,
      );
    } on Object {
      // No mail app; the screen stays.
    }
  }

  void _log(String name, Map<String, Object?> props) => _telemetry.event(name, props: props, key: true);

  late final _telemetry = BackupTelemetry(container.read(analyticsLoggerProvider));
}

/// Restores a backup onto this phone: finds it (iPhone: iCloud first, with
/// Google Drive one tap away; Android: Google Drive, which asks for the
/// account), lets the patient pick one when there are several, gets its key
/// (keychain or password), restores with progress, then sets up the account
/// it holds.
///
/// [replaceExisting]: the phone already has data (Settings, or before
/// removing an account), so the patient confirms the replacement first. A
/// restore cut short is finished without asking again.
class RestoreFlow extends ConsumerStatefulWidget {
  const RestoreFlow({
    this.replaceExisting = false,
    this.replaceLockedAccount = false,
    this.deviceOnlySetup = false,
    this.target,
    this.candidate,
    this.found,
    this.generation,
    this.generationAt,
    this.exitOnSwitch = false,
    super.key,
  });

  /// A copy from the backup history (`BkHistory`) to restore instead of the
  /// newest, made at [generationAt].
  final int? generation;
  final DateTime? generationAt;

  final bool replaceExisting;

  /// Opened from Unlock's "Start over": the locked account is replaced by
  /// the restored one, which gets a new password.
  final bool replaceLockedAccount;

  /// Opened from "Use on this device only" (no account on the phone): on
  /// iPhone it first asks where to look; an online account's backup sends
  /// the patient to sign in instead of becoming a device-only account.
  final bool deviceOnlySetup;

  /// The cloud to look in; null: the platform's default.
  final BackupTarget? target;

  /// A backup already found (the post-sign-in offer): restored without a
  /// search.
  final BackupCandidate? candidate;

  /// Backups already found with no account on the phone (iCloud, looked at
  /// quietly by the device-only setup): offered as found, no search.
  final List<BackupCandidate>? found;

  /// "Sign in as the owner" pops this flow with its [RestoreExitSignIn]
  /// (after signing the current account out), so the screen that opened it
  /// knows not to carry on as the signed-out account.
  final bool exitOnSwitch;

  @override
  ConsumerState<RestoreFlow> createState() => _RestoreFlowState();
}

class _RestoreFlowState extends ConsumerState<RestoreFlow> {
  /// Made on the first [didChangeDependencies]: it needs the app scope.
  late final _RestoreFlowController _c;
  bool _started = false;
  final _password = TextEditingController();
  final _email = TextEditingController();
  final _lockPassword = TextEditingController();

  /// The recovery key as typed: never logged or stored, cleared once it has
  /// opened the backup and when the flow closes.
  final _recoveryKey = TextEditingController();

  bool _emailSeeded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _c = _RestoreFlowController(
      container: ProviderScope.containerOf(context, listen: false),
      prefs: AppScope.of(context).backup,
      replaceExisting: widget.replaceExisting,
      replaceLockedAccount: widget.replaceLockedAccount,
      chooseOnto: _chooseOnto,
      exit: _exit,
      forgetRecoveryKey: _recoveryKey.clear,
      deviceOnlySetup: widget.deviceOnlySetup,
      target: widget.target,
      preselected: widget.candidate,
      found: widget.found,
      generation: widget.generation,
      generationAt: widget.generationAt,
    );
    // The device-only account's email starts as the restored account's.
    _c.addListener(() {
      final view = _c.value;
      if (view is _Lock && !_emailSeeded) {
        _emailSeeded = true;
        _email.text = view.account.email ?? '';
      }
    });
    // The backup cards' dates are the account module's formatting, in the
    // app's language (Arabic is a deferred library).
    unawaited(accountStrings.loadFor(Locale(AppScope.of(context).lang.value)).whenComplete(_c.start));
  }

  @override
  void dispose() {
    _c.dispose();
    _password.dispose();
    _email.dispose();
    _lockPassword.dispose();
    _recoveryKey
      ..clear()
      ..dispose();
    super.dispose();
  }

  void _exit(RestoreExit result) {
    if (!mounted) return;
    // Signed in to another account (Settings): "Sign in as <owner>" signs
    // that one out here, then opens sign-in with the owner's email. The
    // restored account waits in its record; signing in to it settles it.
    if (result is RestoreExitSignIn && _c.hasCurrentAccount) {
      unawaited(_switchAccount(result));
      return;
    }
    Navigator.of(context).pop(result);
  }

  Future<void> _switchAccount(RestoreExitSignIn to) async {
    final s = AppScope.of(context);
    final rootNav = Navigator.of(context, rootNavigator: true);
    try {
      await ref.read(signOutUseCaseProvider).call();
    } on Object {
      // Tokens are cleared locally first; a failed server sign-out does not
      // keep the patient here.
    }
    s
      ..resetForSignOut()
      ..setAccountMode(AccountMode.online)
      ..setAuthIntent(AuthIntent.signIn)
      ..setAuthContact(method: AuthMethod.email, email: to.email)
      ..go(AppRoutes.phone);
    if (widget.exitOnSwitch && mounted) Navigator.of(context).pop(to);
    rootNav.popUntil((route) => route.isFirst);
  }

  /// "This phone already has your journal" (`BkRestoreOnto`) as its own
  /// page: Add what's missing or Replace; closing it any other way restores
  /// nothing (null).
  Future<RestoreOntoChoice?> _chooseOnto(BackupCandidate c, {required bool canAdd}) async {
    if (!mounted) return null;
    final s = AppScope.of(context);
    return Navigator.of(context).push<RestoreOntoChoice>(
      MaterialPageRoute<RestoreOntoChoice>(
        settings: const RouteSettings(name: 'backup/restore_onto'),
        builder: (ctx) => RestoreOntoPage(
          s: s,
          at: widget.generationAt ?? c.header.createdAt,
          canAdd: canAdd,
          savesFirst: s.backup.active,
          syncedKinds: s.syncedKindNames(ProviderScope.containerOf(ctx).read(ownSyncProvider)),
          onOpenSync: () => unawaited(showOwnSyncData(ctx, s)),
          onContinue: (choice) => Navigator.pop(ctx, choice),
          onBack: () => Navigator.pop(ctx),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ValueListenableBuilder<_RestoreView>(
      valueListenable: _c,
      builder: (context, view, _) => PopScope(
        // Never leave once a backup is chosen until the restore has ended
        // (key, checks, swap), nor while restored data is being moved.
        // Searching can be left. Back while restoring asks "Stop restoring?",
        // which never discards; Back on the done screen is Continue; Back on
        // a step whose back arrow goes to an earlier step goes there too.
        canPop: _c.stepBack(view) == null &&
            view is! _Progress &&
            view is! _Paused &&
            view is! _Done &&
            view is! _FamilyDone &&
            view is! _Unlocking &&
            view is! _SavingFirst &&
            !(view is _Loading && view.target == null),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _c.stepBack(view)?.call();
          if (view is _Progress || view is _Paused) unawaited(_askStop(s));
          if (view is _Done || view is _FamilyDone) _c.done();
        },
        child: _ViewPage(
          s: s,
          view: view,
          c: _c,
          password: _password,
          email: _email,
          lockPassword: _lockPassword,
          recoveryKey: _recoveryKey,
          onStop: () => unawaited(_askStop(s)),
          onFresh: () => _exit(const RestoreExitFresh()),
        ),
      ),
    );
  }

  /// "Stop restoring?" (`BkRestoreProgress`'s dialog). The restore cannot be
  /// cut off halfway (the data is being put in place), so it explains and
  /// keeps going; nothing is ever discarded from here.
  Future<void> _askStop(PatientAppState s) async {
    final r = s.strings.restore;
    // Paused, nothing is being put in place: it can be left, and finished
    // later (`BkRestoreProgress` leave: "Stop and finish later").
    final paused = _c.value is _Paused;
    final later = await showAppSheet<bool>(
      context,
      name: 'restore/stop',
      textDirection: s.dir,
      builder: (ctx) => BackupSheetFrame(
        title: r.stop_title,
        closeLabel: s.strings.common.a11y_close,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 12),
            child: Text(
              paused ? r.stop_paused_body : r.stop_body,
              style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary),
            ),
          ),
          BackupNote(body: r.stop_note),
          const SizedBox(height: 16),
          BackupStepButton(s: s, id: 'restore.stopKeep', label: r.stop_keep, onTap: () => Navigator.pop(ctx)),
          if (paused)
            BackupStepButton(
              s: s,
              id: 'restore.stopLater',
              label: r.stop_later,
              variant: BtnVariant.ghost,
              onTap: () => Navigator.pop(ctx, true),
            ),
        ],
      ),
    );
    if (later == true && _c.value is _Paused) _c.stopLater();
  }
}

/// One screen of the flow, in the design's step layout (`backup.jsx`
/// BkRestoreSearch / Offer / Unlock / Progress / Done / BkRestoreError).
class _ViewPage extends StatelessWidget {
  const _ViewPage({
    required this.s,
    required this.view,
    required this.c,
    required this.password,
    required this.email,
    required this.lockPassword,
    required this.recoveryKey,
    required this.onStop,
    required this.onFresh,
  });

  final PatientAppState s;
  final _RestoreView view;
  final _RestoreFlowController c;
  final TextEditingController password;
  final TextEditingController email;
  final TextEditingController lockPassword;
  final TextEditingController recoveryKey;
  final VoidCallback onStop;
  final VoidCallback onFresh;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final target = c._target;
    void back() => Navigator.maybePop(context);
    // Settings: back to the list of backups; elsewhere: leave, nothing done.
    void backOrFresh() {
      if (!c.backToList()) onFresh();
    }

    Widget button(
      String id,
      String label,
      VoidCallback onTap, {
      BtnVariant variant = BtnVariant.primary,
      IconData? icon,
    }) =>
        BackupStepButton(s: s, id: id, label: label, onTap: onTap, variant: variant, icon: icon);
    final tryAgain = button('restore.tryAgain', r.try_again, () => unawaited(c.retry()));
    return switch (view) {
      _Loading(target: final searching) => BackupStep(
          s: s,
          onBack: searching == null ? null : back,
          children: [
            RestoreSearching(
              s: s,
              title: searching == null ? r.title : r.search_title,
              body: searching == null ? null : r.search_in(backupCloudName(s, searching)),
            ),
          ],
        ),
      _PickCloud() => _PickCloudPage(
          s: s,
          onBack: back,
          onPick: (t) => unawaited(c.pick(t)),
        ),
      _DriveAsk() => BackupStep(
          s: s,
          onBack: back,
          foot: [
            button(
              'restore.drive.look',
              r.drive_ask_look,
              () => unawaited(c.search(BackupTarget.drive)),
              icon: LucideIcons.search,
            ),
            button('restore.drive.skip', r.skip_now, backOrFresh, variant: BtnVariant.ghost),
          ],
          children: [
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(0, 4, 0, 18),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ExcludeSemantics(child: BackupCloudIcon(target: BackupTarget.drive, size: 64)),
              ),
            ),
            BackupStepHeading(
              s: s,
              title: c.deviceOnlySetup ? r.drive_ask_title : r.si_drive_title,
              body: r.drive_ask_body,
            ),
          ],
        ),
      _Found(:final found) => _FoundPage(
          s: s,
          target: target,
          found: found,
          onBack: back,
          onRestore: (picked) => unawaited(c.choose(picked)),
          onSkip: onFresh,
        ),
      _Declined() => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.folderX,
          tone: BackupHeroTone.neutral,
          title: r.declined_title,
          body: r.declined_body,
          note: c.deviceOnlySetup ? r.declined_note : r.si_declined_note,
          actions: [
            button('restore.tryAgain', r.try_again, c.askDrive),
            button('restore.continueWithout', r.continue_without, backOrFresh, variant: BtnVariant.ghost),
          ],
        ),
      _CheckProblem(:final offline) => _ErrorPage(
          s: s,
          onBack: back,
          icon: offline ? LucideIcons.wifiOff : LucideIcons.cloudAlert,
          tone: BackupHeroTone.neutral,
          title: offline ? r.offline_title : r.unreached_title(backupCloudName(s, target)),
          body: offline ? r.offline_body : r.unreached_body(backupCloudName(s, target)),
          note: r.check_note,
          actions: [
            tryAgain,
            button('restore.continueWithout', r.continue_without, onFresh, variant: BtnVariant.ghost),
          ],
        ),
      _Unlocking() => BackupStep(
          s: s,
          children: [
            RestoreSearching(s: s, title: r.unlocking_title, body: ios ? r.unlocking_icloud : r.unlocking_google),
          ],
        ),
      _Whose(:final account) => BackupStep(
          s: s,
          onBack: back,
          foot: [
            button(
              'restore.whose.restore',
              r.whose_restore,
              () => unawaited(c.confirmWhose()),
              icon: LucideIcons.cloudDownload,
            ),
            if (c.canChooseAnother)
              button('restore.whose.other', r.choose_another, c.chooseAnother, variant: BtnVariant.ghost)
            else
              button('restore.whose.startFresh', r.whose_fresh, onFresh, variant: BtnVariant.ghost),
          ],
          children: [
            const BackupHero(icon: LucideIcons.bookHeart, tone: BackupHeroTone.emerald),
            BackupStepHeading(s: s, title: r.whose_title(restoredOwnerName(account)), body: r.whose_body),
            RestoreWhoCard(
              s: s,
              name: restoredOwnerName(account),
              detail: r.whose_on_phone,
              detailLtr: false,
              color: AppColors.hueEmerald,
            ),
            const SizedBox(height: 10),
            if (c._candidate case final chosen?) RestoreFoundRows(s: s, target: target, found: [chosen]),
            const SizedBox(height: 14),
            BackupNote(icon: LucideIcons.smartphone, body: r.whose_note),
          ],
        ),
      _OnlineOwner(:final account) => BackupStep(
          s: s,
          onBack: back,
          foot: [
            button('restore.onlineOwner.signIn', r.owned_signin, () => c.signIn(account), icon: LucideIcons.logIn),
            if (c.canChooseAnother)
              button('restore.onlineOwner.other', r.choose_another, c.chooseAnother, variant: BtnVariant.secondary),
            button('restore.onlineOwner.startFresh', r.start_fresh, onFresh, variant: BtnVariant.ghost),
          ],
          children: [
            const BackupHero(icon: LucideIcons.userRoundCog, tone: BackupHeroTone.warn),
            BackupStepHeading(s: s, title: r.owned_title, body: r.owned_body),
            _IconLineCard(
              s: s,
              icon: LucideIcons.atSign,
              title: maskedOwnerEmail(account.email ?? ''),
              sub: r.owned_account,
            ),
            const SizedBox(height: 14),
            BackupNote(icon: LucideIcons.shieldCheck, tone: BackupTone.ok, body: r.owned_note),
          ],
        ),
      _NoBackup(:final target) => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.searchX,
          tone: BackupHeroTone.neutral,
          title: r.none_title,
          body: r.none_body(backupCloudName(s, target)),
          note: r.none_note,
          actions: [
            if (ios && target == BackupTarget.icloud)
              button('restore.fromDrive', r.from_drive, () => unawaited(c.search(BackupTarget.drive)))
            else
              button('restore.searchAgain', r.search_other, () => unawaited(c.search(target))),
            button('restore.startFresh', r.start_fresh, onFresh, variant: BtnVariant.ghost),
          ],
        ),
      _Choose(:final yours) => _ChoosePage(
          s: s,
          target: target,
          yours: yours,
          onBack: back,
          onRestore: (picked) => unawaited(c.choose(picked)),
          onFresh: onFresh,
        ),
      _Backups() && final list => _BackupsPage(
          s: s,
          list: list,
          onPick: (picked) => unawaited(c.choose(picked)),
          onLookDrive: ios && list.target == BackupTarget.icloud && !list.driveNone ? c.lookInDrive : null,
        ),
      _Separate(:final account) => BackupStep(
          s: s,
          onBack: c.cancelSeparate,
          foot: [
            button(
              'restore.separate.add',
              r.sep_add,
              () => unawaited(c.addSeparate(account)),
              icon: LucideIcons.userPlus,
            ),
            button('restore.separate.cancel', s.strings.common.cancel, c.cancelSeparate, variant: BtnVariant.ghost),
          ],
          children: [
            const BackupHero(icon: LucideIcons.users, tone: BackupHeroTone.blue),
            BackupStepHeading(s: s, title: r.sep_title(restoredOwnerName(account)), body: r.sep_body),
            RestoreWhoCard(
              s: s,
              name: restoredOwnerName(account),
              detail: c._candidate == null ? null : _backupLine(s, c._candidate!),
              detailLtr: false,
              color: AppColors.hueBlue,
              tag: r.sep_tag,
            ),
          ],
        ),
      _Paused(:final stage, :final fraction) =>
        _ProgressPage(s: s, stage: stage, fraction: fraction, onStop: onStop, onTryNow: () => unawaited(c.retry())),
      _Password(:final wrong, :final tries) => _UnlockPage(
          s: s,
          target: target,
          header: c._candidate?.header,
          password: password,
          wrong: wrong,
          hint: tries > 1,
          onBack: back,
          onUnlock: () => unawaited(c.submitPassword(password.text)),
          onForgot: c.forgotPassword,
        ),
      // "Forgot the password?" (`BkForgotPw`).
      _WrongPassword(tries: 0) => BackupStep(
          s: s,
          onBack: c.askPasswordAgain,
          foot: [
            button('restore.startFresh', r.start_fresh, onFresh, variant: BtnVariant.secondary),
            Text(r.fresh_note, textAlign: TextAlign.center, style: Typo.meta(ar: s.rtl)),
          ],
          children: [
            const BackupHero(icon: LucideIcons.keyRound),
            BackupStepHeading(s: s, title: r.forgotpw_title, body: r.forgotpw_body),
            BackupRowCard(
              rows: [
                if (c.hasRecoveryKey)
                  BackupRowData(
                    id: 'restore.useRecoveryKey',
                    icon: LucideIcons.keySquare,
                    label: r.use_key,
                    sublabel: r.use_key_sub,
                    onTap: c.useRecoveryKey,
                  ),
                BackupRowData(
                  id: 'restore.tryAgain',
                  icon: LucideIcons.rotateCcw,
                  label: r.try_pw,
                  sublabel: r.try_pw_sub,
                  onTap: c.askPasswordAgain,
                ),
              ],
            ),
            const SizedBox(height: 14),
            BackupNote(
              icon: LucideIcons.lock,
              tone: BackupTone.warn,
              body: c.hasRecoveryKey
                  ? r.forgotpw_note_key(backupCloudName(s, target))
                  : r.forgotpw_note(backupCloudName(s, target)),
            ),
          ],
        ),
      _RecoveryKey(:final wrong) => _RecoveryKeyPage(
          s: s,
          controller: recoveryKey,
          wrong: wrong,
          onBack: c.hasPassword ? c.forgotPassword : back,
          onChanged: c.recoveryKeyEdited,
          onUnlock: () => unawaited(c.submitRecoveryKey(recoveryKey.text)),
        ),
      _SavingFirst() => BackupStep(
          s: s,
          children: [RestoreSearching(s: s, title: r.saving_first, body: r.saving_first_body)],
        ),
      _SaveFailed() => _ErrorPage(
          s: s,
          onBack: c.cancelReplace,
          icon: LucideIcons.cloudAlert,
          tone: BackupHeroTone.warn,
          title: r.save_failed_title,
          body: r.save_failed_body,
          actions: [
            button('restore.saveFailedRetry', r.try_again, () => unawaited(c.retrySave())),
            button(
              'restore.replaceWithoutCopy',
              r.replace_without_copy,
              () => unawaited(c.replaceWithoutCopy()),
              variant: BtnVariant.danger,
            ),
            button('restore.saveFailedCancel', s.strings.common.cancel, c.cancelReplace, variant: BtnVariant.ghost),
          ],
        ),
      _VersionGone() => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.history,
          tone: BackupHeroTone.neutral,
          title: r.version_gone,
          actions: [button('restore.versionGoneClose', s.strings.common.a11y_close, onFresh)],
        ),
      _WrongPassword(:final tries) => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.keyRound,
          tone: BackupHeroTone.warn,
          title: r.wrongpw_title,
          body: tries > 0 ? r.wrongpw_body('$tries') : r.wrongpw_forgot_body,
          actions: [
            button('restore.tryAgain', r.try_again, c.askPasswordAgain),
            button('restore.startFresh', r.start_fresh, onFresh, variant: BtnVariant.ghost),
          ],
        ),
      _Unrecoverable() => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.lockKeyhole,
          tone: BackupHeroTone.danger,
          title: r.unrecoverable_title,
          body: r.unrecoverable_body,
          actions: [
            if (ios && target == BackupTarget.icloud)
              button('restore.fromDrive', r.from_drive, () => unawaited(c.search(BackupTarget.drive))),
            button('restore.startFresh', r.start_fresh, onFresh),
          ],
        ),
      _Newer() => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.download,
          tone: BackupHeroTone.violet,
          title: r.newer_title,
          body: r.newer_body,
          actions: [
            button('restore.update', r.update_app, () => unawaited(c.openUpdate())),
            button('restore.later', r.later, onFresh, variant: BtnVariant.ghost),
          ],
        ),
      _Damaged() => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.fileX,
          tone: BackupHeroTone.danger,
          title: r.damaged_title,
          body: r.damaged_body,
          actions: [
            tryAgain,
            button(
              'restore.support',
              r.contact_support,
              () => unawaited(c.contactSupport()),
              variant: BtnVariant.ghost,
            ),
          ],
        ),
      _Space(:final neededBytes) => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.smartphone,
          tone: BackupHeroTone.warn,
          title: r.space_title,
          body: r.space(formatBackupBytes(neededBytes, m: accountMessagesOf(s.lang.value))),
          actions: [tryAgain, button('restore.later', r.later, onFresh, variant: BtnVariant.ghost)],
        ),
      _Busy() => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.refreshCw,
          tone: BackupHeroTone.neutral,
          title: r.busy,
          actions: [tryAgain],
        ),
      _Blocked() => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.lifeBuoy,
          tone: BackupHeroTone.danger,
          title: r.blocked_title,
          body: r.blocked_body,
        ),
      _Failed(searching: true, :final isSilent) => _ErrorPage(
          s: s,
          onBack: back,
          icon: isSilent ? LucideIcons.cloudAlert : LucideIcons.wifiOff,
          tone: BackupHeroTone.neutral,
          title: r.nosearch_title,
          body: isSilent ? s.strings.own_sync.er_icloud_silent : r.nosearch_body,
          note: r.nosearch_note,
          actions: [tryAgain, button('restore.startFresh', r.fresh_anyway, onFresh, variant: BtnVariant.ghost)],
        ),
      _Failed(:final isSilent) => _ErrorPage(
          s: s,
          onBack: back,
          icon: LucideIcons.cloudOff,
          tone: BackupHeroTone.neutral,
          title: r.failed,
          body: isSilent ? s.strings.own_sync.er_icloud_silent : null,
          actions: [tryAgain],
        ),
      _Progress(:final stage, :final fraction, :final slow) =>
        _ProgressPage(s: s, stage: stage, fraction: fraction, slow: slow, onStop: onStop),
      _Done(:final at, :final summary, :final backupTo, :final leftOut) => BackupStep(
          s: s,
          foot: [button('restore.done', s.strings.common.continue_, c.done)],
          children: [
            const RestoreSuccessMark(),
            BackupStepHeading(
              s: s,
              title: r.done_title,
              body: summary == null
                  ? (at == null ? null : r.done_body(backupWhen(s, at)))
                  : (at == null ? r.done_list_plain : r.done_list(backupWhen(s, at))),
            ),
            if (summary != null) _DoneRows(s: s, summary: summary),
            if (leftOut > 0)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 12),
                child: BackupNote(body: s.strings.own_sync.rs_left_out(leftOut)),
              ),
            if (backupTo != null) ...[
              BackupSectionHeader(icon: LucideIcons.sparkles, title: r.done_rest),
              BackupRowCard(
                rows: [
                  BackupRowData(
                    id: 'restore.done.backupOn',
                    icon: LucideIcons.cloudUpload,
                    label: r.done_backup_on(backupCloudName(s, backupTo)),
                    sublabel: r.done_backup_on_body,
                    trailing: const ExcludeSemantics(
                      child: Icon(LucideIcons.circleCheck, size: 18, color: AppColors.hueMint600),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      _SignIn(:final account) => BackupStep(
          s: s,
          foot: [
            button('restore.signIn', r.signin, () => c.signIn(account)),
            button('restore.cantSignIn', r.cant_signin, () => c.cantSignIn(account), variant: BtnVariant.ghost),
          ],
          children: [
            const BackupHero(icon: LucideIcons.userCheck, tone: BackupHeroTone.aqua),
            BackupStepHeading(s: s, title: r.signin_title, body: r.signin_body(account.email ?? account.displayName)),
            BackupNote(body: r.signin_note),
          ],
        ),
      _Mismatch(:final account, :final restored) => RestoreMismatchPage(
          key: ValueKey('mismatch-$restored'),
          s: s,
          owner: account,
          restored: restored,
          canSignIn: account.type == 'server' && s.accountMode != AccountMode.deviceOnly,
          onBack: back,
          onChoose: (choice) => unawaited(c.mismatch(account, choice, restored: restored)),
        ),
      _FamilyDone(:final account) => RestoreFamilyDonePage(s: s, owner: account, onContinue: c.done),
      _KeepOrDiscard(:final account) => BackupStep(
          s: s,
          foot: [
            button('restore.keep', r.keep_device, () => c.keepOnDevice(account)),
            BackupStepButton(
              s: s,
              id: 'restore.discard',
              label: r.discard,
              variant: BtnVariant.ghost,
              color: AppColors.danger,
              onTap: () => unawaited(c.discard(account)),
            ),
          ],
          children: [
            const BackupHero(icon: LucideIcons.archive),
            BackupStepHeading(s: s, title: r.keep_title, body: r.keep_body),
          ],
        ),
      _Lock(:final account, :final error) => BackupStep(
          s: s,
          foot: [
            // "Open Balsm" waits for a password of the minimum length.
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: lockPassword,
              builder: (_, value, __) => BackupStepButton(
                s: s,
                id: 'restore.lock',
                label: r.lock_open,
                onTap: value.text.length < OfflineAccountService.minPasswordLength
                    ? null
                    : () => unawaited(c.lock(account, email: email.text.trim(), password: lockPassword.text)),
              ),
            ),
          ],
          children: [
            const BackupHero(icon: LucideIcons.lockKeyhole),
            BackupStepHeading(s: s, title: r.lock_title, body: r.lock_body),
            // The email comes back with the journal; a field only when the
            // backup has none.
            if ((account.email ?? '').isEmpty)
              _Field(
                s: s,
                id: 'restore.lockEmail',
                label: r.email_label,
                controller: email,
                keyboard: TextInputType.emailAddress,
              )
            else ...[
              _LockAccountCard(s: s, account: account),
              const SizedBox(height: 16),
            ],
            _Field(s: s, id: 'restore.lockPassword', label: r.lock_pw_label, controller: lockPassword, obscure: true),
            Text(r.pw_short('${OfflineAccountService.minPasswordLength}'), style: Typo.meta(ar: s.rtl)),
            if (error != null)
              _ErrorLine(
                s: s,
                text: switch (error) {
                  _LockError.short => r.pw_short('${OfflineAccountService.minPasswordLength}'),
                  _LockError.failed => r.lock_failed,
                },
              ),
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 12),
              child: Text(r.lock_note, style: Typo.meta(ar: s.rtl)),
            ),
          ],
        ),
    };
  }
}

/// `BkRestoreSearch`: a spinner, what is being looked for and where.
/// A spinner and what is being looked for, in the step layout.
class RestoreSearching extends StatelessWidget {
  const RestoreSearching({required this.s, required this.title, this.body, super.key});
  final PatientAppState s;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 420),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(height: 14),
            Semantics(
              header: true,
              liveRegion: true,
              child: Text(title, textAlign: TextAlign.center, style: Typo.title(ar: s.rtl)),
            ),
            if (body case final body?)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 14),
                child: Text(body, textAlign: TextAlign.center, style: Typo.body(ar: s.rtl)),
              ),
          ],
        ),
      );
}

/// `BkRestoreError`: a toned icon, what happened, a note, and the ways on.
class _ErrorPage extends StatelessWidget {
  const _ErrorPage({
    required this.s,
    required this.onBack,
    required this.icon,
    required this.tone,
    required this.title,
    this.body,
    this.note,
    this.actions = const [],
  });

  final PatientAppState s;
  final VoidCallback onBack;
  final IconData icon;
  final BackupHeroTone tone;
  final String title;
  final String? body;
  final String? note;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => BackupStep(
        s: s,
        onBack: onBack,
        foot: actions,
        children: [
          BackupHero(icon: icon, tone: tone),
          BackupStepHeading(s: s, title: title, body: body),
          if (note case final note?) BackupNote(body: note),
        ],
      );
}

/// `BkRestoreUnlock`: the backup, its password field (`restore.password`),
/// what went wrong, a hint after two tries, and "Forgot the password?".
class _UnlockPage extends StatelessWidget {
  const _UnlockPage({
    required this.s,
    required this.target,
    required this.header,
    required this.password,
    required this.wrong,
    required this.hint,
    required this.onBack,
    required this.onUnlock,
    required this.onForgot,
  });

  final PatientAppState s;
  final BackupTarget target;
  final ManifestHeader? header;
  final TextEditingController password;
  final bool wrong;
  final bool hint;
  final VoidCallback onBack;
  final VoidCallback onUnlock;
  final VoidCallback onForgot;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return BackupStep(
      s: s,
      onBack: onBack,
      foot: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: password,
          builder: (_, value, __) => BackupStepButton(
            s: s,
            id: 'restore.unlock',
            label: r.unlock,
            onTap: value.text.length < kMinBackupPasswordLength ? null : onUnlock,
          ),
        ),
      ],
      children: [
        const BackupHero(icon: LucideIcons.lock),
        BackupStepHeading(s: s, title: r.pw_title, body: r.pw_body),
        BackupFoundCard(s: s, target: target, header: header),
        const SizedBox(height: 16),
        _Field(
          s: s,
          id: 'restore.password',
          label: r.pw_label,
          hint: s.strings.auth.pw_ph,
          controller: password,
          obscure: true,
        ),
        if (wrong) _ErrorLine(s: s, text: r.pw_wrong),
        if (hint) ...[
          const SizedBox(height: 6),
          BackupNote(icon: LucideIcons.lightbulb, body: r.pw_hint),
        ],
        // `b-btn-ghost` with no inline padding, in the accent's 600: plain
        // text, not an underlined link.
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Semantics(
            identifier: 'restore.forgot',
            container: true,
            button: true,
            child: InkWell(
              onTap: onForgot,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  child: Text(
                    r.forgot,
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

/// `BkRestoreOffer` for more than one backup with no account on the phone:
/// each card is picked like a radio (the newest first, already picked), and
/// Restore brings back the one picked.
class _ChoosePage extends StatefulWidget {
  const _ChoosePage({
    required this.s,
    required this.target,
    required this.yours,
    required this.onBack,
    required this.onRestore,
    required this.onFresh,
  });

  final PatientAppState s;
  final BackupTarget target;
  final List<BackupCandidate> yours;
  final VoidCallback onBack;
  final ValueChanged<BackupCandidate> onRestore;
  final VoidCallback onFresh;

  @override
  State<_ChoosePage> createState() => _ChoosePageState();
}

class _ChoosePageState extends State<_ChoosePage> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  final _picked = ValueNotifier<int>(0);

  @override
  void dispose() {
    _picked.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final r = s.strings.restore;
    final all = widget.yours;
    return ValueListenableBuilder<int>(
      valueListenable: _picked,
      builder: (context, picked, _) => BackupStep(
        s: s,
        onBack: widget.onBack,
        foot: [
          BackupStepButton(
            s: s,
            id: 'restore.restoreChosen',
            label: r.offer_restore,
            icon: LucideIcons.cloudDownload,
            onTap: () => widget.onRestore(all[picked]),
          ),
          BackupStepButton(
            s: s,
            id: 'restore.startFresh',
            label: r.offer_fresh,
            variant: BtnVariant.ghost,
            onTap: widget.onFresh,
          ),
        ],
        children: [
          const BackupHero(icon: LucideIcons.sparkles, tone: BackupHeroTone.mint),
          BackupStepHeading(s: s, title: r.offer_title, body: r.choose),
          Semantics(
            label: r.choose,
            container: true,
            child: _CandidateCards(
              s: s,
              target: widget.target,
              candidates: all,
              from: 0,
              count: all.length,
              picked: picked,
              other: false,
              onPick: (i) => _picked.value = i,
            ),
          ),
          const SizedBox(height: 14),
          BackupNote(body: r.offer_note),
        ],
      ),
    );
  }
}

/// "`device` · `date`" for a backup (`BK_OTHER` on a row or person card).
String _backupLine(PatientAppState s, BackupCandidate c) => [
      if (c.header.deviceModel.isNotEmpty) isolateBackupToken(c.header.deviceModel),
      backupWhen(s, c.header.createdAt),
    ].join(' · ');

/// `BkBackupsScreen`: Profile › Storage & sync › Restore from a backup,
/// signed in. This account's backups in the cloud (`restore.candidate.<n>`,
/// newest first, each opens its restore), other accounts' backups apart
/// (`restore.otherBackups`; each only ever restored as a separate profile),
/// and on iPhone "Look in Google Drive" (`restore.lookDrive`).
class _BackupsPage extends StatelessWidget {
  const _BackupsPage({required this.s, required this.list, required this.onPick, this.onLookDrive});

  final PatientAppState s;
  final _Backups list;
  final ValueChanged<BackupCandidate> onPick;
  final VoidCallback? onLookDrive;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final target = list.target;
    final yours = list.yours;
    final others = list.others;
    return SubScreen(
      s: s,
      title: r.list_title,
      children: [
        if (yours.isNotEmpty) ...[
          BackupSectionHeader(
            icon: target == BackupTarget.icloud ? LucideIcons.cloud : LucideIcons.hardDrive,
            title: r.list_yours(backupCloudName(s, target)),
          ),
          RestoreFoundRows(s: s, target: target, found: yours, onOpen: (i) => onPick(yours[i])),
        ],
        if (others.isNotEmpty)
          Semantics(
            identifier: 'restore.otherBackups',
            container: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BackupSectionHeader(icon: LucideIcons.users, title: r.list_others),
                BackupRowCard(
                  rows: others.indexed
                      .map(
                        (e) => BackupRowData(
                          id: 'restore.candidate.${yours.length + e.$1}',
                          icon: LucideIcons.userRound,
                          label: r.list_other_title,
                          sublabel: r.list_other_body(_backupLine(s, e.$2)),
                          onTap: () => onPick(e.$2),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        if (list.driveNone || onLookDrive != null) ...[
          BackupSectionHeader(icon: LucideIcons.search, title: r.list_elsewhere),
          BackupRowCard(
            rows: [
              if (list.driveNone)
                BackupRowData(
                  id: 'restore.lookDrive',
                  icon: LucideIcons.hardDrive,
                  label: r.list_drive_none,
                  sublabel: r.list_drive_none_body,
                )
              else
                BackupRowData(
                  id: 'restore.lookDrive',
                  icon: LucideIcons.hardDrive,
                  label: r.list_look_drive,
                  sublabel: r.list_look_drive_body,
                  onTap: onLookDrive,
                ),
            ],
          ),
        ],
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              const ExcludeSemantics(child: Icon(LucideIcons.shieldCheck, size: 14, color: AppColors.textTertiary)),
              Flexible(child: Text(r.list_safe, style: Typo.meta(ar: s.rtl))),
            ],
          ),
        ),
      ],
    );
  }
}

/// `BkRestoreOnto` (R4.2, R4.6, R4.7): this phone already holds a journal,
/// so the patient chooses how to restore. "Add what's missing"
/// (`restore.ontoAdd`, recommended) is picked first; "Replace this phone's
/// journal" (`restore.ontoReplace`) waits for the box (`restore.replaceAck`)
/// before Continue (`restore.replaceConfirm`). [savesFirst]: backup is on, so
/// a copy of this phone is saved to its history before replacing; otherwise
/// the note says nothing is saved. Without an account to add into
/// ([canAdd] false) only Replace is offered. Back restores nothing.
class RestoreOntoPage extends StatefulWidget {
  const RestoreOntoPage({
    required this.s,
    required this.at,
    required this.onContinue,
    required this.onBack,
    this.canAdd = true,
    this.savesFirst = false,
    this.syncedKinds = '',
    this.onOpenSync,
    super.key,
  });

  /// The kinds that sync, by name: there the cloud's newer state wins.
  final String syncedKinds;

  /// Opens the sync choices, to turn a kind off first.
  final VoidCallback? onOpenSync;

  final PatientAppState s;

  /// When the backup (or the copy from its history) was made.
  final DateTime at;
  final ValueChanged<RestoreOntoChoice> onContinue;
  final VoidCallback onBack;
  final bool canAdd;
  final bool savesFirst;

  @override
  State<RestoreOntoPage> createState() => _RestoreOntoPageState();
}

class _RestoreOntoPageState extends State<RestoreOntoPage> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  late final _pick =
      ValueNotifier<RestoreOntoChoice>(widget.canAdd ? RestoreOntoChoice.add : RestoreOntoChoice.replace);
  final _ack = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pick.dispose();
    _ack.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final r = s.strings.restore;
    final date = backupWhen(s, widget.at);
    return ListenableBuilder(
      listenable: Listenable.merge([_pick, _ack]),
      builder: (context, _) {
        final pick = _pick.value;
        final replace = pick == RestoreOntoChoice.replace;
        final ok = !replace || _ack.value;
        return BackupStep(
          s: s,
          onBack: widget.onBack,
          foot: [
            BackupStepButton(
              s: s,
              id: 'restore.replaceConfirm',
              label: s.strings.common.continue_,
              onTap: ok ? () => widget.onContinue(pick) : null,
            ),
          ],
          children: [
            const BackupHero(icon: LucideIcons.gitMerge),
            BackupStepHeading(s: s, title: r.onto_title, body: r.onto_body),
            Semantics(
              label: r.onto_how,
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  if (widget.canAdd)
                    _OntoOption(
                      s: s,
                      id: 'restore.ontoAdd',
                      icon: LucideIcons.copyPlus,
                      title: r.onto_add,
                      body: r.onto_add_body,
                      on: pick == RestoreOntoChoice.add,
                      onTap: () => _pick.value = RestoreOntoChoice.add,
                    ),
                  _OntoOption(
                    s: s,
                    id: 'restore.ontoReplace',
                    icon: LucideIcons.replace,
                    title: r.onto_replace,
                    body: r.onto_replace_body(date),
                    on: replace,
                    onTap: () => _pick.value = RestoreOntoChoice.replace,
                  ),
                ],
              ),
            ),
            if (replace) ...[
              const SizedBox(height: 14),
              BackupNote(
                icon: LucideIcons.triangleAlert,
                tone: BackupTone.warn,
                body: widget.savesFirst ? r.onto_saved_note : r.onto_unsaved_note,
              ),
              if (widget.syncedKinds.isNotEmpty) ...[
                const SizedBox(height: 10),
                BackupNote(
                  icon: LucideIcons.refreshCw,
                  tone: BackupTone.warn,
                  body: s.strings.own_sync.rs_replace(widget.syncedKinds),
                ),
                const SizedBox(height: 10),
                Semantics(
                  identifier: 'restore.syncChoices',
                  container: true,
                  child: PButton(
                    s.strings.own_sync.rs_open,
                    variant: BtnVariant.secondary,
                    block: true,
                    accent: s.accent,
                    ar: s.rtl,
                    onTap: widget.onOpenSync,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              BackupCheckRow(
                id: 'restore.replaceAck',
                label: r.onto_ack(date),
                value: _ack.value,
                onChanged: (v) => _ack.value = v,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// One radio card on [RestoreOntoPage]: a toned icon, what it does, and the
/// ring at its end.
class _OntoOption extends StatelessWidget {
  const _OntoOption({
    required this.s,
    required this.id,
    required this.icon,
    required this.title,
    required this.body,
    required this.on,
    required this.onTap,
  });

  final PatientAppState s;
  final String id;
  final IconData icon;
  final String title;
  final String body;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = s.accent;
    return Semantics(
      identifier: id,
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: on,
      button: true,
      child: Material(
        color: on ? accent.bg : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: Container(
            padding: const EdgeInsetsDirectional.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(color: on ? accent.main : AppColors.ink100, width: 1.5),
            ),
            child: Row(
              spacing: 12,
              children: [
                BackupIconTile(icon: icon),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        title,
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                      Text(body, style: Typo.meta(ar: s.rtl)),
                    ],
                  ),
                ),
                ExcludeSemantics(
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.surface,
                      border: on
                          ? Border.all(color: accent.main, width: 7)
                          : Border.all(color: AppColors.textTertiary, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `BkRecoveryEnter` (R2.5, R2.6): the 24-character recovery key, typed left
/// to right in monospace with no autocorrect, suggestions or autofill
/// (`restore.recoveryKeyField`). Unlock (`restore.recoveryKeyUnlock`) waits
/// until it reads as a key; [wrong]: the last one did not open the backup.
class _RecoveryKeyPage extends StatelessWidget {
  const _RecoveryKeyPage({
    required this.s,
    required this.controller,
    required this.wrong,
    required this.onBack,
    required this.onChanged,
    required this.onUnlock,
  });

  final PatientAppState s;
  final TextEditingController controller;
  final bool wrong;
  final VoidCallback onBack;
  final VoidCallback onChanged;
  final VoidCallback onUnlock;

  static const _mono = TextStyle(fontFamily: 'monospace', fontFamilyFallback: ['Menlo', 'Courier'], letterSpacing: 0.6);

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final accent = s.accent;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: color, width: 1.5),
        );
    return BackupStep(
      s: s,
      onBack: onBack,
      foot: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (_, value, __) => BackupStepButton(
            s: s,
            id: 'restore.recoveryKeyUnlock',
            label: r.key_unlock,
            onTap: RecoveryKey.tryParse(value.text) == null ? null : onUnlock,
          ),
        ),
      ],
      children: [
        const BackupHero(icon: LucideIcons.keySquare),
        BackupStepHeading(s: s, title: r.key_title, body: r.key_body),
        ExcludeSemantics(
          child: Text(
            r.key_label,
            style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'restore.recoveryKeyField',
          container: true,
          label: r.key_label,
          child: TextField(
            controller: controller,
            onChanged: (_) => onChanged(),
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            // Null opts the field out of autofill (and password managers' saving).
            autofillHints: null,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            style: _mono.copyWith(fontSize: FontSizes.subhead, color: AppColors.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
              hintTextDirection: TextDirection.ltr,
              hintStyle: _mono.copyWith(fontSize: FontSizes.subhead, color: AppColors.textHint),
              filled: true,
              fillColor: AppColors.white,
              contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 16),
              enabledBorder: border(wrong ? AppColors.danger : AppColors.ink500),
              focusedBorder: border(wrong ? AppColors.danger : accent.main),
            ),
          ),
        ),
        if (wrong) _ErrorLine(s: s, text: r.key_wrong),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(2, 10, 2, 0),
          child: Text(r.key_hint, style: Typo.meta(ar: s.rtl)),
        ),
      ],
    );
  }
}

/// "Here's what came back" (`BkRestoreDone` rows): profiles, records,
/// attached files and medicines, counted on this phone; a count of zero is
/// left out.
class _DoneRows extends StatelessWidget {
  const _DoneRows({required this.s, required this.summary});

  final PatientAppState s;
  final RestoredSummary summary;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final n = summary;
    final rows = [
      if (n.profiles > 0) (LucideIcons.users, r.done_profiles(n.profiles, n.profiles - 1)),
      if (n.records > 0) (LucideIcons.folderHeart, r.done_records(n.records)),
      if (n.files > 0) (LucideIcons.paperclip, r.done_files(n.files)),
      if (n.medicines > 0) (LucideIcons.pill, r.done_meds(n.medicines)),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return BackupRowCard(
      rows: rows.indexed
          .map((e) => BackupRowData(id: 'restore.done.row.${e.$1}', icon: e.$2.$1, label: e.$2.$2))
          .toList(),
    );
  }
}

/// [count] backup cards of [candidates] from index [from], picked like
/// radios (`restore.candidate.<index>`).
class _CandidateCards extends StatelessWidget {
  const _CandidateCards({
    required this.s,
    required this.target,
    required this.candidates,
    required this.from,
    required this.count,
    required this.picked,
    required this.other,
    required this.onPick,
  });

  final PatientAppState s;
  final BackupTarget target;
  final List<BackupCandidate> candidates;
  final int from;
  final int count;
  final int picked;
  final bool other;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: List.generate(count, (k) => from + k)
            .map(
              (i) => BackupFoundCard(
                s: s,
                target: target,
                header: candidates[i].header,
                thisDevice: candidates[i].thisDevice,
                other: other,
                id: 'restore.candidate.$i',
                selected: i == picked,
                onTap: () => onPick(i),
              ),
            )
            .toList(),
      );
}

/// Where to look for the backup (iPhone, "Use on this device only"): iCloud
/// or Google Drive. Google Drive then asks only for Drive access.
class _PickCloudPage extends StatelessWidget {
  const _PickCloudPage({required this.s, required this.onBack, required this.onPick});

  final PatientAppState s;
  final VoidCallback onBack;
  final ValueChanged<BackupTarget> onPick;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return BackupStep(
      s: s,
      onBack: onBack,
      children: [
        const BackupHero(icon: LucideIcons.cloudDownload),
        BackupStepHeading(s: s, title: r.pick_title, body: r.pick_body),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            _CloudChoice(s: s, target: BackupTarget.icloud, detail: r.pick_icloud, onTap: onPick),
            _CloudChoice(s: s, target: BackupTarget.drive, detail: r.pick_drive, onTap: onPick),
          ],
        ),
      ],
    );
  }
}

/// One cloud on [_PickCloudPage]: its mark, its name and whose account it is
/// (`restore.pickCloud.<icloud|drive>`).
class _CloudChoice extends StatelessWidget {
  const _CloudChoice({required this.s, required this.target, required this.detail, required this.onTap});

  final PatientAppState s;
  final BackupTarget target;
  final String detail;
  final ValueChanged<BackupTarget> onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: 'restore.pickCloud.${target.name}',
        container: true,
        button: true,
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            side: const BorderSide(color: AppColors.border),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            onTap: () => onTap(target),
            child: Padding(
              padding: const EdgeInsetsDirectional.all(16),
              child: Row(
                children: [
                  BackupCloudIcon(target: target),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          backupCloudName(s, target),
                          style:
                              Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(detail, style: Typo.meta(ar: s.rtl)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ExcludeSemantics(child: Icon(forwardChevron(context), size: 20, color: AppColors.textTertiary)),
                ],
              ),
            ),
          ),
        ),
      );
}

/// `BkFound` with no account on the phone: "We found a Balsm backup" (or
/// several, picked like radios, the newest first and already picked),
/// Restore (`restore.found.restore`) and Skip for now
/// (`restore.found.skip`), which deletes nothing.
class _FoundPage extends StatefulWidget {
  const _FoundPage({
    required this.s,
    required this.target,
    required this.found,
    required this.onBack,
    required this.onRestore,
    required this.onSkip,
  });

  final PatientAppState s;
  final BackupTarget target;
  final List<BackupCandidate> found;
  final VoidCallback onBack;
  final ValueChanged<BackupCandidate> onRestore;
  final VoidCallback onSkip;

  @override
  State<_FoundPage> createState() => _FoundPageState();
}

class _FoundPageState extends State<_FoundPage> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  final _picked = ValueNotifier<int>(0);

  @override
  void dispose() {
    _picked.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final r = s.strings.restore;
    final found = widget.found;
    final many = found.length > 1;
    return ValueListenableBuilder<int>(
      valueListenable: _picked,
      builder: (context, picked, _) => BackupStep(
        s: s,
        onBack: widget.onBack,
        foot: [
          BackupStepButton(
            s: s,
            id: 'restore.found.restore',
            label: r.offer_restore,
            icon: LucideIcons.cloudDownload,
            onTap: () => widget.onRestore(found[picked]),
          ),
          BackupStepButton(
            s: s,
            id: 'restore.found.skip',
            label: r.skip_now,
            variant: BtnVariant.ghost,
            onTap: widget.onSkip,
          ),
        ],
        children: [
          const BackupHero(icon: LucideIcons.history),
          BackupStepHeading(
            s: s,
            title: many ? r.found_many(found.length) : r.detect_card_title,
            body: widget.target == BackupTarget.icloud ? r.found_in_icloud : r.found_in_drive,
          ),
          RestoreFoundRows(
            s: s,
            target: widget.target,
            found: found,
            picked: many ? picked : null,
            onPick: many ? (i) => _picked.value = i : null,
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(2, 14, 2, 0),
            child: Text(r.found_skip_note, style: Typo.meta(ar: s.rtl)),
          ),
        ],
      ),
    );
  }
}

/// `BkFoundRow`s in one card: the cloud's mark, the date in bold with
/// "Newest" on the first, and "From `device` · `size`"; radios when
/// [onPick] is given, or each row opens its backup with [onOpen]
/// (`restore.candidate.<index>`).
class RestoreFoundRows extends StatelessWidget {
  const RestoreFoundRows({
    required this.s,
    required this.target,
    required this.found,
    super.key,
    this.picked,
    this.onPick,
    this.onOpen,
  });

  final PatientAppState s;
  final BackupTarget target;
  final List<BackupCandidate> found;
  final int? picked;
  final ValueChanged<int>? onPick;
  final ValueChanged<int>? onOpen;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final accent = s.accent;
    final pick = onPick;
    final open = onOpen;
    Widget row(int i) {
      final h = found[i].header;
      final on = i == picked;
      final size = formatBackupBytes(h.sizeBytes, m: accountMessagesOf(s.lang.value));
      final from = [
        if (h.deviceModel.isNotEmpty) r.card_from(isolateBackupToken(h.deviceModel)),
        if (found[i].thisDevice) r.card_this_phone,
        if (size.isNotEmpty) size,
      ].join(' · ');
      final content = Container(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: on ? accent.bg : null,
          border: i == found.length - 1 ? null : const Border(bottom: BorderSide(color: AppColors.ink100)),
        ),
        child: Row(
          spacing: 12,
          children: [
            BackupCloudIcon(target: target, size: 38),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        backupWhen(s, h.createdAt),
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                      if (i == 0)
                        Container(
                          padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 3),
                          decoration:
                              BoxDecoration(color: accent.bg, borderRadius: BorderRadius.circular(AppRadii.pill)),
                          child: Text(
                            r.found_newest,
                            style: Typo.meta(ar: s.rtl).copyWith(color: accent.d, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                  if (from.isNotEmpty) Text(from, style: Typo.meta(ar: s.rtl)),
                ],
              ),
            ),
            if (pick != null)
              ExcludeSemantics(
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surface,
                    border: on
                        ? Border.all(color: accent.main, width: 7)
                        : Border.all(color: AppColors.textTertiary, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      );
      if (open != null) {
        return Semantics(
          identifier: 'restore.candidate.$i',
          container: true,
          button: true,
          child: Material(color: Colors.transparent, child: InkWell(onTap: () => open(i), child: content)),
        );
      }
      if (pick == null) return content;
      return Semantics(
        identifier: 'restore.candidate.$i',
        container: true,
        button: true,
        inMutuallyExclusiveGroup: true,
        checked: on,
        child: Material(color: Colors.transparent, child: InkWell(onTap: () => pick(i), child: content)),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: List.generate(found.length, row),
      ),
    );
  }
}

/// A card with an icon in a round tile, a left-to-right [title] (an email)
/// and a line under it (`BkOwnedByAccount`'s account card).
class _IconLineCard extends StatelessWidget {
  const _IconLineCard({required this.s, required this.icon, required this.title, required this.sub});

  final PatientAppState s;
  final IconData icon;
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.tile),
          border: Border.all(color: AppColors.ink100),
        ),
        child: Row(
          spacing: 12,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(color: AppColors.ink50, shape: BoxShape.circle),
                child: Icon(icon, size: 20, color: AppColors.textSecondary),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    textDirection: TextDirection.ltr,
                    style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                  Text(sub, style: Typo.meta(ar: s.rtl)),
                ],
              ),
            ),
          ],
        ),
      );
}

/// The restored account on the lock step (`BkLockAfterRestore`): its
/// initials, the email that came back with it, and where it lives now.
class _LockAccountCard extends StatelessWidget {
  const _LockAccountCard({required this.s, required this.account});

  final PatientAppState s;
  final ManifestAccount account;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.tile),
          border: Border.all(color: AppColors.ink100),
        ),
        child: Row(
          spacing: 12,
          children: [
            Avatar(
              initials: accountInitials(restoredOwnerName(account)),
              color: AppColors.hueEmerald,
              size: 38,
              fontSize: FontSizes.description,
              ar: s.rtl,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.email ?? '',
                    textDirection: TextDirection.ltr,
                    style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                  Text(s.strings.restore.lock_from, style: Typo.meta(ar: s.rtl)),
                ],
              ),
            ),
          ],
        ),
      );
}

/// The success mark's whole run, in ms: the design's own keyframes (`smIn
/// .42s`, `smDraw .38s` after .2s, `smRing .9s` after .25s) end at 1.15 s.
/// Used by this one mark only, so it is not a `Motion` token.
final int _kSuccessMarkMs = Motion.successMark.inMilliseconds;

/// `.success-mark`: a 64 px mint circle whose check draws itself in, with a
/// ring that pulses out once. Still (the check drawn) when the system asks
/// for less motion.
class RestoreSuccessMark extends StatefulWidget {
  const RestoreSuccessMark({super.key});

  @override
  State<RestoreSuccessMark> createState() => _SuccessMarkState();
}

class _SuccessMarkState extends State<RestoreSuccessMark> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: Motion.successMark);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _t.value = 1;
    } else {
      _t.forward();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  /// [start]..[end] in ms of the whole run, eased out.
  Animation<double> _phase(int start, int end) => CurvedAnimation(
        parent: _t,
        curve: Interval(start / _kSuccessMarkMs, end / _kSuccessMarkMs, curve: Motion.easeOut),
      );

  late final Animation<double> _in = _phase(0, 420);
  late final Animation<double> _draw = _phase(200, 580);
  late final Animation<double> _ring = _phase(250, _kSuccessMarkMs);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 8, 0, 18),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ExcludeSemantics(
            child: AnimatedBuilder(
              animation: _t,
              builder: (context, _) => SizedBox.square(
                dimension: 64,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // The ring grows out from the circle and fades.
                    if (_ring.value > 0 && _ring.value < 1)
                      Positioned.fill(
                        child: Transform.scale(
                          scale: 1 + 0.5 * _ring.value,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.hueMint.withValues(alpha: 0.6 * (1 - _ring.value)),
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned.fill(
                      child: Transform.scale(
                        scale: 0.6 + 0.4 * _in.value,
                        child: Opacity(
                          opacity: _in.value.clamp(0.0, 1.0),
                          child: DecoratedBox(
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.hueMint50),
                            child: Center(
                              child: CustomPaint(
                                size: const Size.square(30),
                                painter: _CheckPainter(progress: _draw.value, color: AppColors.hueMint600),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// The check `M5 12.5l4.5 4.5L19 7.5` on a 24-unit box, stroke 2.6, drawn up
/// to [progress] of its length.
class _CheckPainter extends CustomPainter {
  const _CheckPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final path = Path()
      ..moveTo(5 * k, 12.5 * k)
      ..lineTo(9.5 * k, 17 * k)
      ..lineTo(19 * k, 7.5 * k);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0)), paint);
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress || old.color != color;
}

/// `BkRestoreProgress`: what is coming back, as the restore reports it (the
/// current stage and how far into it), with Stop in the corner. [slow]: the
/// slow-connection note. With [onTryNow] it is paused for the connection
/// ("Waiting for the internet…", Try now `restore.tryNow`).
class _ProgressPage extends StatelessWidget {
  const _ProgressPage({
    required this.s,
    required this.stage,
    required this.fraction,
    required this.onStop,
    this.slow = false,
    this.onTryNow,
  });
  final PatientAppState s;
  final String stage;
  final double fraction;
  final VoidCallback onStop;
  final bool slow;
  final VoidCallback? onTryNow;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final label = switch (stage) {
      'database' => r.stage_database,
      'files' => r.stage_files,
      _ => r.stage_manifest,
    };
    final files = stage == 'files';
    final rows = [
      (r.progress_records, files ? _Phase.done : _Phase.now),
      (r.progress_files, files ? _Phase.now : _Phase.wait),
    ];
    return BackupStep(
      s: s,
      top: Semantics(
        identifier: 'restore.stop',
        container: true,
        child: PButton(r.stop, variant: BtnVariant.ghost, accent: s.accent, ar: s.rtl, onTap: onStop),
      ),
      children: [
        if (onTryNow != null) ...[
          const BackupHero(icon: LucideIcons.wifiOff, tone: BackupHeroTone.neutral),
          BackupStepHeading(s: s, title: r.paused_title, body: r.paused_body),
        ] else ...[
          const BackupHero(icon: LucideIcons.cloudDownload),
          BackupStepHeading(s: s, title: r.progress_title, body: r.progress_body),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                label,
                style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                child: LinearProgressIndicator(
                  value: fraction.clamp(0, 1),
                  minHeight: 8,
                  semanticsLabel: label,
                  color: s.accent.main,
                  backgroundColor: AppColors.ink100,
                ),
              ),
              const SizedBox(height: 12),
              ...rows.map(
                (row) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          switch (row.$2) {
                            _Phase.done => LucideIcons.circleCheck,
                            _Phase.now => LucideIcons.loaderCircle,
                            _Phase.wait => LucideIcons.circle,
                          },
                          size: 17,
                          color: switch (row.$2) {
                            _Phase.done => AppColors.hueMint600,
                            _Phase.now => s.accent.main,
                            _Phase.wait => AppColors.textHint,
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          row.$1,
                          style: Typo.bodySm(ar: s.rtl).copyWith(
                            color: row.$2 == _Phase.wait ? AppColors.textTertiary : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (slow && onTryNow == null) ...[
          const SizedBox(height: 12),
          BackupNote(icon: LucideIcons.clock, body: r.slow_note),
        ],
        if (onTryNow case final tryNow?) ...[
          const SizedBox(height: 14),
          BackupStepButton(
            s: s,
            id: 'restore.tryNow',
            label: r.try_now,
            icon: LucideIcons.refreshCw,
            variant: BtnVariant.secondary,
            onTap: tryNow,
          ),
        ],
      ],
    );
  }
}

enum _Phase { done, now, wait }

/// A red line under a field.
class _ErrorLine extends StatelessWidget {
  const _ErrorLine({required this.s, required this.text});
  final PatientAppState s;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 6, bottom: 4),
        child: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              const ExcludeSemantics(child: Icon(LucideIcons.circleAlert, size: 15, color: AppColors.danger)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  text,
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
}

/// `.field`: the label above a boxed input (`.b-input`); a password field
/// has the show/hide eye at its end (`PwInput`).
class _Field extends StatefulWidget {
  const _Field({
    required this.s,
    required this.id,
    required this.label,
    required this.controller,
    this.hint = '',
    this.obscure = false,
    this.keyboard,
  });
  final PatientAppState s;
  final String id;
  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final TextInputType? keyboard;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  final _shown = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          ExcludeSemantics(
            child: Text(
              widget.label,
              style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textSecondary),
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _shown,
            builder: (context, shown, _) => Semantics(
              identifier: widget.id,
              container: true,
              child: AuthInput(
                controller: widget.controller,
                // The field's own node carries its name, so it outlives typing.
                semanticsLabel: widget.label,
                hint: widget.hint,
                accent: s.accent,
                // `.b-input`: the control border, as the backup password sheet.
                borderColor: AppColors.ink500,
                keyboard: widget.keyboard,
                obscure: widget.obscure && !shown,
                forceLtr: widget.obscure || widget.keyboard == TextInputType.emailAddress,
                suffixIcon: widget.obscure
                    ? Semantics(
                        button: true,
                        label: shown ? s.strings.common.a11y_hide_pw : s.strings.common.a11y_show_pw,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _shown.value = !shown,
                          child: Icon(
                            shown ? LucideIcons.eyeOff : LucideIcons.eye,
                            size: 17,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `BkResumeCard`: a restore cut short (its data is partly in place, or its
/// account was never set up), and the way to finish it. The design's
/// percentage is left out: the restore records that it is unfinished, not
/// how far it got.
class RestoreResumeCard extends StatelessWidget {
  const RestoreResumeCard({required this.s, required this.onResume, super.key});

  final PatientAppState s;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.warningBackground,
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                  child: const Icon(LucideIcons.history, size: 21, color: AppColors.warningInk),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.resume_title,
                      style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Text(r.resume_body, style: Typo.bodySm(ar: s.rtl)),
                  ],
                ),
              ),
            ],
          ),
          BackupStepButton(s: s, id: 'restore.resume', label: r.entry_finish, onTap: onResume),
        ],
      ),
    );
  }
}
