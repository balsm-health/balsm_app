import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:account/account.dart' show formatBackupBytes;
import 'package:auth/auth.dart' show OfflineAccountService, UserSignedOut, offlineAccountServiceProvider;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../auth/device_account_remover.dart' show kDeviceAccountFlowKeys, kDeviceAccountSessionTokens;
import '../auth/go_online_controller.dart' show GoOnlineController;
import '../backup/app_backup_prefs.dart';
import '../prefs.dart';

// ── What the welcome screen and Settings offer ─────────────────────────────

/// The restore entry a screen shows: none, "Restore from backup", or
/// "Finish restore" for a restore cut short (its database is in place but
/// files are missing, or its account was never set up).
enum RestoreOffer {
  none,
  restore,

  /// "Restore from Google Drive": the backup flag is off and Drive cannot be
  /// searched without asking the user to sign in, so the entry is offered
  /// (the flow asks for the account) rather than hidden.
  restoreDrive,
  finish,
}

/// How long the welcome screen waits for the cloud to answer before it hides
/// the restore entry.
const _discoverTimeout = Duration(seconds: 8);

/// Which restore entry to show. A restored account still to set up, or a
/// restore cut short, is "Finish restore". Otherwise, with the backup flag on
/// it is always offered; with it off, only when a backup is found in the
/// platform's default cloud (without asking the user to sign in to
/// anything) — or, when that cloud is Google Drive and Balsm has no Drive
/// permission yet, as "Restore from Google Drive" (turning the flag off must
/// never strand a backup). Never throws.
Future<RestoreOffer> restoreOfferFor(WidgetRef ref, {required AppBackupPrefs prefs}) async {
  try {
    if (prefs.restoredAccountPending) return RestoreOffer.finish;
    final featureOn = prefs.featureOn;
    final engine = ref.read(restoreEngineProvider);
    if (await engine.incompleteRestore() != null) return RestoreOffer.finish;
    if (featureOn) return RestoreOffer.restore;
    final found = await engine.discover().timeout(_discoverTimeout);
    return found.isEmpty ? RestoreOffer.none : RestoreOffer.restore;
  } on BackupUnavailableException {
    return PatientAppPrefs.defaultBackupTarget() == BackupTarget.drive ? RestoreOffer.restoreDrive : RestoreOffer.none;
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
  RestoredData({required GeneratedDatabase Function() db, required UserFileStore Function() files})
      : _db = db,
        _files = files;

  final GeneratedDatabase Function() _db;
  final UserFileStore Function() _files;

  /// Hands [from]'s rows and files to [to]. The outbox is dropped: the
  /// restored rows belong to the old installation's sync, not [to]'s.
  /// [intoExisting]: [to] may already own files on this phone.
  Future<void> keep({required String from, required String to, bool intoExisting = false}) async {
    await rekeyOwner(_db(), from: from, to: to, dropOutbox: true);
    await (intoExisting ? _files().mergeOwnerFiles(from: from, to: to) : _files().rekeyOwnerFiles(from: from, to: to));
  }

  /// Deletes everything [owner] has on this phone.
  Future<void> discard(String owner) async {
    await discardOwner(_db(), owner: owner);
    await _files().deleteOwnerFiles(owner: owner);
  }
}

/// Read per call: a restore swaps the database underneath.
final restoredDataProvider = Provider<RestoredData>(
  (ref) => RestoredData(db: () => ref.read(appDatabaseProvider), files: () => ref.read(userFileStoreProvider)),
);

/// Run before entering the app after any sign-in: when a restored account is
/// waiting and the patient signed in to it, it is simply cleared. Signed in
/// to a different account, the patient chooses to keep the restored data in
/// that account or discard it. Returns false only when the choice could not
/// be carried out (the patient stays where they are and can try again).
Future<bool> settleRestoredAccount(BuildContext context, WidgetRef ref, PatientAppState s) async {
  final record = RestoredAccountRecord(ref.read(secureStorageProvider), s.backup);
  final ManifestAccount restored;
  try {
    final pending = await record.read();
    if (pending == null) return true;
    restored = pending;
  } on Object {
    return true;
  }
  final current = ref.read(currentUserIdProvider)?.value;
  if (current == null) return true;
  if (restored.id == current) {
    await record.clear();
    return true;
  }
  if (!context.mounted) return false;
  final r = s.strings.restore;
  // Only an explicit choice counts: Back (or anything else that closes the
  // dialog without one) never discards the restored data, it asks again.
  bool? keep;
  while (keep == null) {
    if (!context.mounted) return false;
    keep = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      routeSettings: const RouteSettings(name: 'backup/restored_other_account'),
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(r.other_title),
          content: Text(r.other_body(restored.email ?? restored.displayName)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: Text(r.discard),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(r.other_keep)),
          ],
        ),
      ),
    );
  }
  final data = ref.read(restoredDataProvider);
  try {
    await (keep ? data.keep(from: restored.id, to: current, intoExisting: true) : data.discard(restored.id));
    await record.clear();
    return true;
  } on Object {
    return false;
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

/// Opens the restore flow over [context]; the result says what to do next.
Future<RestoreExit?> openRestoreFlow(
  BuildContext context, {
  bool replaceExisting = false,
  bool replaceLockedAccount = false,
}) =>
    Navigator.of(context).push<RestoreExit>(
      MaterialPageRoute<RestoreExit>(
        settings: const RouteSettings(name: 'backup/restore'),
        builder: (_) => RestoreFlow(replaceExisting: replaceExisting, replaceLockedAccount: replaceLockedAccount),
      ),
    );

/// One screen of the flow.
sealed class _RestoreView {
  const _RestoreView();
}

class _Loading extends _RestoreView {
  const _Loading([this.target]);

  /// Searching this cloud; null while working on something else.
  final BackupTarget? target;
}

class _NoBackup extends _RestoreView {
  const _NoBackup(this.target);
  final BackupTarget target;
}

class _Choose extends _RestoreView {
  const _Choose(this.candidates);
  final List<BackupCandidate> candidates;
}

class _Password extends _RestoreView {
  const _Password({required this.wrong});
  final bool wrong;
}

class _Unrecoverable extends _RestoreView {
  const _Unrecoverable();
}

class _Newer extends _RestoreView {
  const _Newer();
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
  const _Failed();
}

class _Progress extends _RestoreView {
  const _Progress(this.stage, this.fraction);
  final String stage;
  final double fraction;
}

class _SignIn extends _RestoreView {
  const _SignIn(this.account);
  final ManifestAccount account;
}

/// Keep or discard [account]'s restored data. [intoCurrent]: keep moves it
/// into the account already on this phone; otherwise into a new device-only
/// account.
class _KeepOrDiscard extends _RestoreView {
  const _KeepOrDiscard(this.account, {required this.intoCurrent});
  final ManifestAccount account;
  final bool intoCurrent;
}

/// Set a password for the device-only account that keeps [account]'s data.
class _Lock extends _RestoreView {
  const _Lock(this.account, {this.error});
  final ManifestAccount account;
  final _LockError? error;
}

enum _LockError { short, mismatch, failed }

/// The flow's logic. Never throws. Nothing new starts once the screen is
/// gone ([dispose]), but a restore already under way runs to its end.
class _RestoreFlowController extends ValueNotifier<_RestoreView> {
  _RestoreFlowController({
    required this.container,
    required this.prefs,
    required this.replaceExisting,
    required this.replaceLockedAccount,
    required this.confirmReplace,
    required this.exit,
  }) : super(const _Loading());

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
  final Future<bool> Function() confirmReplace;
  final void Function(RestoreExit) exit;

  BackupTarget _target = PatientAppPrefs.defaultBackupTarget();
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
  bool _disposed = false;

  void _show(_RestoreView v) {
    if (!_disposed) value = v;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  RestoredAccountRecord get _record => RestoredAccountRecord(container.read(secureStorageProvider), prefs);

  Future<void> start() async {
    ManifestAccount? pending;
    try {
      pending = await _record.read();
      if (pending == null) _finishing = await container.read(restoreEngineProvider).incompleteRestore();
    } on Object {
      _finishing = null;
    }
    // The data is already restored; only its account is left to set up.
    if (pending != null) return _accounts([pending]);
    await search(_target);
  }

  /// Looks for backups in [target]. Google Drive may ask for an account.
  Future<void> search(BackupTarget target) async {
    _target = target;
    _show(_Loading(target));
    final List<BackupCandidate> found;
    try {
      _engine = container.read(restoreEngineForProvider)(target);
      found = await _engine!.discover();
    } on Object {
      // Offline, or the Google account picker was cancelled: not "no backup".
      return _show(const _Failed());
    }
    final finishing = found.where((c) => c.backupId == _finishing).toList();
    final candidates = finishing.isNotEmpty ? finishing : found;
    if (candidates.isEmpty) return _show(_NoBackup(target));
    if (candidates.length == 1) return choose(candidates.single);
    _show(_Choose(candidates));
  }

  Future<void> choose(BackupCandidate c) async {
    _candidate = c;
    _show(const _Loading());
    await _resolve(null);
  }

  Future<void> submitPassword(String password) async {
    if (password.isEmpty) return;
    _show(const _Loading());
    await _resolve(password);
  }

  Future<void> _resolve(String? password) async {
    final engine = _engine;
    final c = _candidate;
    if (engine == null || c == null || _disposed) return;
    final KeyResolution resolution;
    try {
      resolution = await engine.resolveKey(c, password: password);
    } on RestoreWrongPasswordException {
      return _show(const _Password(wrong: true));
    } on Object {
      return _show(const _Failed());
    }
    switch (resolution) {
      case PasswordNeeded():
        _show(const _Password(wrong: false));
      case Unrecoverable():
        _show(const _Unrecoverable());
      case KeyResolved(:final keys):
        _keys = keys;
        _keySource = password == null ? 'keychain' : 'password';
        await _begin();
    }
  }

  /// Asks before replacing this phone's data, checks the backup fits, then
  /// restores.
  Future<void> _begin() async {
    final engine = _engine;
    final c = _candidate;
    final keys = _keys;
    if (engine == null || c == null || keys == null) return;
    final finishing = c.backupId == _finishing;
    if (replaceExisting && !finishing && !await confirmReplace()) return exit(const RestoreExitFresh());
    // The screen closed while the key was resolved or the dialog was up:
    // stop before anything is written.
    if (_disposed) return;
    _log('restore_started', {'target': _target.name});
    try {
      await engine.preflight(c, keys);
    } on Object catch (e) {
      return _failed(e);
    }
    if (_disposed) return;
    await _run(engine, c, keys);
  }

  /// Retries the last step that failed.
  Future<void> retry() async {
    final restored = _restoredAccounts;
    if (restored != null) return _accounts(restored);
    if (_keys != null) return _begin();
    if (_candidate != null) return choose(_candidate!);
    await search(_target);
  }

  Future<void> _run(RestoreEngine engine, BackupCandidate c, BackupKeys keys) async {
    _show(const _Progress('manifest', 0));
    List<ManifestAccount>? accounts;
    try {
      await for (final p in engine.restore(c, keys)) {
        switch (p) {
          case RestoreStep(:final stage, :final fraction):
            _show(_Progress(stage, fraction));
          case RestoreDone(accounts: final a):
            accounts = a;
        }
      }
    } on Object catch (e) {
      return _failed(e);
    } finally {
      // The engine closed the database (if it got that far) and moved a
      // file into its place, or put the old one back: every provider
      // reopens whichever is there now.
      container.invalidate(appDatabaseProvider);
    }
    _log('restore_completed', {'target': _target.name, 'key_source': _keySource});
    // The restored backup is this phone's now: later backups go on in the
    // cloud it came from (not a fresh copy in the default one), and deleting
    // the backup or an account reaches it.
    try {
      await prefs.setTarget(_target);
      await container.read(backupServiceProvider).onRestored(_target, c.backupId);
    } on Object {
      // Backups would then start a copy in the saved target; the restored
      // one stays reachable from the restore flow.
    }
    if (replaceLockedAccount) {
      try {
        // Recorded first: a kill between the two still leaves the restored
        // account to finish setting up (Welcome's "Finish restore").
        final first = accounts?.firstOrNull;
        if (first != null) await _record.write(first);
        await _dropLockedAccount(accounts ?? const []);
      } on Object {
        // The restored data is in place; dropping the locked account's keys
        // is retried when the restored account is set up.
      }
    }
    if (_keySource == 'password') {
      try {
        await prefs.setPasswordSet(true);
      } on Object {
        // Only the settings' "Password: set" line depends on it.
      }
    }
    await _accounts(accounts ?? const []);
  }

  /// Sets up the restored account. A manifest holds the one account the
  /// phone had (the app keeps one account per phone, see
  /// `AppBackupAccountsReader`), so the first is the one to set up.
  Future<void> _accounts(List<ManifestAccount> accounts) async {
    _restoredAccounts = accounts;
    final account = accounts.firstOrNull;
    if (account == null) return exit(const RestoreExitDone());
    final current = _current;
    if (current != null && accounts.any((a) => a.id == current)) {
      await _record.clear();
      return exit(const RestoreExitDone());
    }
    await _record.write(account);
    if (current != null) return _show(_KeepOrDiscard(account, intoCurrent: true));
    _show(account.type == 'server' ? _SignIn(account) : _Lock(account));
  }

  /// The patient signs in to the restored server account; the check that it
  /// is the same account runs after sign-in ([settleRestoredAccount]).
  void signIn(ManifestAccount account) =>
      exit(RestoreExitSignIn(email: account.email ?? '', provider: account.provider));

  void cantSignIn(ManifestAccount account) => _show(_KeepOrDiscard(account, intoCurrent: false));

  void keepOnDevice(ManifestAccount account) => _show(_Lock(account));

  Future<void> keepInCurrent(ManifestAccount account) async {
    final current = _current;
    if (current == null) return _show(_Lock(account));
    _show(const _Loading());
    try {
      await container.read(restoredDataProvider).keep(from: account.id, to: current, intoExisting: true);
      await _record.clear();
    } on Object {
      return _show(const _Failed());
    }
    exit(const RestoreExitDone());
  }

  Future<void> discard(ManifestAccount account) async {
    _show(const _Loading());
    try {
      await container.read(restoredDataProvider).discard(account.id);
      await _record.clear();
    } on Object {
      return _show(const _Failed());
    }
    exit(const RestoreExitFresh());
  }

  /// The account already on this phone, if the restored data may go into
  /// it. A locked account being replaced never counts.
  String? get _current => replaceLockedAccount ? null : container.read(currentUserIdProvider)?.value;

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

  /// Creates the device-only account that keeps [account]'s data (a new
  /// local id; the rows and files move to it).
  Future<void> lock(
    ManifestAccount account, {
    required String email,
    required String password,
    required String confirm,
  }) async {
    if (password.length < OfflineAccountService.minPasswordLength) {
      return _show(_Lock(account, error: _LockError.short));
    }
    if (password != confirm) return _show(_Lock(account, error: _LockError.mismatch));
    _show(const _Loading());
    try {
      if (replaceLockedAccount && _deviceOnlyId == null) await _dropLockedAccount(_restoredAccounts ?? const []);
      final id = _deviceOnlyId ??=
          await container.read(offlineAccountServiceProvider).create(email: email, password: password);
      await container.read(restoredDataProvider).keep(from: account.id, to: id);
      await _record.clear();
    } on Object {
      return _show(_Lock(account, error: _LockError.failed));
    }
    exit(const RestoreExitDeviceOnly());
  }

  void _failed(Object e) {
    final (view, errorClass) = switch (e) {
      RestoreNewerVersionException() => (const _Newer(), 'newer_version'),
      RestoreInsufficientSpaceException(:final neededBytes) => (_Space(neededBytes), 'insufficient_space'),
      BackupBusyException() => (const _Busy(), 'busy'),
      RestoreInterruptedException() => (const _Blocked(), 'interrupted'),
      BackupUnavailableException() => (const _Failed(), 'unavailable'),
      SocketException() || TimeoutException() => (const _Failed(), 'network'),
      _ => (const _Failed(), 'other'),
    };
    _log('restore_failed', {'target': _target.name, 'error_class': errorClass});
    _show(view);
  }

  void _log(String name, Map<String, Object?> props) {
    try {
      container.read(analyticsLoggerProvider).logEvent(name, props: props, key: true);
    } on Object {
      // Telemetry never stops a restore.
    }
  }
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
  const RestoreFlow({this.replaceExisting = false, this.replaceLockedAccount = false, super.key});

  final bool replaceExisting;

  /// Opened from Unlock's "Start over": the locked account is replaced by
  /// the restored one, which gets a new password.
  final bool replaceLockedAccount;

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
  final _lockConfirm = TextEditingController();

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
      confirmReplace: _confirmReplace,
      exit: _exit,
    );
    // The device-only account's email starts as the restored account's.
    _c.addListener(() {
      final view = _c.value;
      if (view is _Lock && !_emailSeeded) {
        _emailSeeded = true;
        _email.text = view.account.email ?? '';
      }
    });
    unawaited(_c.start());
  }

  @override
  void dispose() {
    _c.dispose();
    _password.dispose();
    _email.dispose();
    _lockPassword.dispose();
    _lockConfirm.dispose();
    super.dispose();
  }

  void _exit(RestoreExit result) {
    if (mounted) Navigator.of(context).pop(result);
  }

  Future<bool> _confirmReplace() async {
    if (!mounted) return false;
    final r = AppScope.of(context).strings.restore;
    final ok = await showDialog<bool>(
      context: context,
      routeSettings: const RouteSettings(name: 'backup/restore_replace'),
      builder: (ctx) => AlertDialog(
        title: Text(r.replace_title),
        content: Text(r.replace_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppScope.of(ctx).strings.common.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(r.replace_confirm),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ValueListenableBuilder<_RestoreView>(
      valueListenable: _c,
      builder: (context, view, _) => PopScope(
        // Never leave once a backup is chosen until the restore has ended
        // (key, checks, swap), nor while restored data is being moved.
        // Searching can be left.
        canPop: view is! _Progress && !(view is _Loading && view.target == null),
        child: Scaffold(
          backgroundColor: AppColors.cream50,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (view is! _Progress) BalsmAppBar(title: s.strings.restore.title),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.fromSTEB(24, 24, 24, 24),
                    child: _body(context, s, view),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, PatientAppState s, _RestoreView view) {
    final r = s.strings.restore;
    String targetName(BackupTarget t) =>
        t == BackupTarget.icloud ? s.strings.storage.store_icloud : s.strings.storage.store_gdrive;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    Widget driveButton() => _Secondary(s, r.from_drive, () => unawaited(_c.search(BackupTarget.drive)));
    Widget tryAgain() => _Primary(s, r.try_again, () => unawaited(_c.retry()));
    return switch (view) {
      _Loading(:final target) => _Message(
          s,
          icon: LucideIcons.cloudDownload,
          title: target == null ? r.title : r.searching(targetName(target)),
          busy: true,
        ),
      _NoBackup(:final target) => _Message(
          s,
          icon: LucideIcons.cloudOff,
          title: r.none(targetName(target)),
          actions: [
            if (ios && target == BackupTarget.icloud) driveButton(),
            if (!ios) _Primary(s, r.try_again, () => unawaited(_c.search(target))),
            _Secondary(s, r.start_fresh, () => _exit(const RestoreExitFresh())),
          ],
        ),
      _Choose(:final candidates) => _Message(
          s,
          icon: LucideIcons.history,
          title: r.choose,
          actions: [
            for (final c in candidates)
              _Secondary(
                s,
                r.candidate(
                  c.header.deviceModel,
                  MaterialLocalizations.of(context).formatFullDate(c.header.createdAt.toLocal()),
                ),
                () => unawaited(_c.choose(c)),
              ),
          ],
        ),
      _Password(:final wrong) => _Message(
          s,
          icon: LucideIcons.lock,
          title: r.pw_title,
          body: r.pw_body,
          error: wrong ? r.pw_wrong : null,
          fields: [_Field(label: r.pw_label, controller: _password, obscure: true)],
          actions: [_Primary(s, r.go_on, () => unawaited(_c.submitPassword(_password.text)))],
        ),
      _Unrecoverable() => _Message(
          s,
          icon: LucideIcons.lockKeyhole,
          title: r.unrecoverable_title,
          body: r.unrecoverable_body,
          actions: [
            if (ios && _c._target == BackupTarget.icloud) driveButton(),
            _Primary(s, r.start_fresh, () => _exit(const RestoreExitFresh())),
          ],
        ),
      _Newer() => _Message(
          s,
          icon: LucideIcons.download,
          title: r.newer_title,
          body: r.newer_body,
          actions: [_Secondary(s, s.strings.common.cancel, () => _exit(const RestoreExitFresh()))],
        ),
      _Space(:final neededBytes) => _Message(
          s,
          icon: LucideIcons.hardDrive,
          title: r.space(formatBackupBytes(neededBytes)),
          actions: [tryAgain()],
        ),
      _Busy() => _Message(s, icon: LucideIcons.refreshCw, title: r.busy, actions: [tryAgain()]),
      _Blocked() => _Message(s, icon: LucideIcons.lifeBuoy, title: r.blocked_title, body: r.blocked_body),
      _Failed() => _Message(s, icon: LucideIcons.cloudOff, title: r.failed, actions: [tryAgain()]),
      _Progress(:final stage, :final fraction) => _ProgressView(
          s,
          label: switch (stage) {
            'database' => r.stage_database,
            'files' => r.stage_files,
            _ => r.stage_manifest,
          },
          fraction: fraction,
        ),
      _SignIn(:final account) => _Message(
          s,
          icon: LucideIcons.userCheck,
          title: r.signin_title,
          body: r.signin_body(account.email ?? account.displayName),
          actions: [
            _Primary(s, r.signin, () => _c.signIn(account)),
            _Secondary(s, r.cant_signin, () => _c.cantSignIn(account)),
          ],
        ),
      _KeepOrDiscard(:final account, :final intoCurrent) => _Message(
          s,
          icon: LucideIcons.archive,
          title: intoCurrent ? r.other_title : r.keep_title,
          body: intoCurrent ? r.other_body(account.email ?? account.displayName) : r.keep_body,
          actions: [
            _Primary(
              s,
              intoCurrent ? r.other_keep : r.keep_device,
              () => intoCurrent ? unawaited(_c.keepInCurrent(account)) : _c.keepOnDevice(account),
            ),
            _Danger(s, r.discard, () => unawaited(_c.discard(account))),
          ],
        ),
      _Lock(:final account, :final error) => _lockView(s, account, error),
    };
  }

  Widget _lockView(PatientAppState s, ManifestAccount account, _LockError? error) {
    final r = s.strings.restore;
    return _Message(
      s,
      icon: LucideIcons.smartphone,
      title: r.lock_title,
      body: r.lock_body,
      error: switch (error) {
        null => null,
        _LockError.short => r.pw_short('${OfflineAccountService.minPasswordLength}'),
        _LockError.mismatch => r.pw_mismatch,
        _LockError.failed => r.lock_failed,
      },
      fields: [
        _Field(label: r.email_label, controller: _email, keyboard: TextInputType.emailAddress),
        _Field(label: r.pw_new, controller: _lockPassword, obscure: true),
        _Field(label: r.pw_confirm, controller: _lockConfirm, obscure: true),
      ],
      actions: [
        _Primary(
          s,
          r.go_on,
          () => unawaited(
            _c.lock(account, email: _email.text.trim(), password: _lockPassword.text, confirm: _lockConfirm.text),
          ),
        ),
      ],
    );
  }
}

// ── Pieces ──────────────────────────────────────────────────────────────────

class _Message extends StatelessWidget {
  const _Message(
    this.s, {
    required this.icon,
    required this.title,
    this.body,
    this.error,
    this.busy = false,
    this.fields = const [],
    this.actions = const [],
  });

  final PatientAppState s;
  final IconData icon;
  final String title;
  final String? body;
  final String? error;
  final bool busy;
  final List<Widget> fields;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ar = s.rtl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(icon, size: 36, color: s.accent.main),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (body != null) ...[
          const SizedBox(height: 8),
          Text(
            body!,
            textAlign: TextAlign.center,
            style: Typo.bodySm(ar: ar).copyWith(color: AppColors.textTertiary, height: 1.5),
          ),
        ],
        if (busy) ...[
          const SizedBox(height: 24),
          const Center(child: CircularProgressIndicator()),
        ],
        if (fields.isNotEmpty) ...[
          const SizedBox(height: 20),
          for (final f in fields) Padding(padding: const EdgeInsetsDirectional.only(bottom: 12), child: f),
        ],
        if (error != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 8),
            child: Text(
              error!,
              textAlign: TextAlign.center,
              style: Typo.bodySm(ar: ar).copyWith(color: AppColors.danger),
            ),
          ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 16),
          for (final a in actions) Padding(padding: const EdgeInsetsDirectional.only(bottom: 10), child: a),
        ],
      ],
    );
  }
}

class _ProgressView extends StatelessWidget {
  const _ProgressView(this.s, {required this.label, required this.fraction});
  final PatientAppState s;
  final String label;
  final double fraction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(LucideIcons.cloudDownload, size: 36, color: s.accent.main),
            const SizedBox(height: 16),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            LinearProgressIndicator(value: fraction.clamp(0, 1), semanticsLabel: label),
          ],
        ),
      );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.controller, this.obscure = false, this.keyboard});
  final String label;
  final TextEditingController controller;
  final bool obscure;
  final TextInputType? keyboard;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboard,
        autocorrect: false,
        enableSuggestions: !obscure,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      );
}

class _Primary extends StatelessWidget {
  const _Primary(this.s, this.label, this.onTap);
  final PatientAppState s;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PButton(label, block: true, accent: s.accent, ar: s.rtl, onTap: onTap);
}

class _Secondary extends StatelessWidget {
  const _Secondary(this.s, this.label, this.onTap);
  final PatientAppState s;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      PButton(label, variant: BtnVariant.secondary, block: true, accent: s.accent, ar: s.rtl, onTap: onTap);
}

class _Danger extends StatelessWidget {
  const _Danger(this.s, this.label, this.onTap);
  final PatientAppState s;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      PButton(label, variant: BtnVariant.danger, block: true, accent: s.accent, ar: s.rtl, onTap: onTap);
}
