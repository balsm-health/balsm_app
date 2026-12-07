import 'package:account/account.dart' show BackupNote;
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../backup/backup_wiring.dart' show localBackupOwners;
import '../prefs.dart';
import '../widgets/backup_step.dart';
import 'restore_flow.dart';

/// How long iCloud may take to list backups before sign-in carries on
/// without asking. Google Drive is not timed: its account picker may be up.
const _icloudSearchTimeout = Duration(seconds: 8);

/// Whether this phone already holds anyone's rows or files, so restoring
/// over it asks first ("Replace the data on this phone?"). Any doubt counts
/// as yes. Overridden in tests.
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
  /// Nothing to offer, Start fresh, or the restore ended: enter the app.
  enter,

  /// The backup turned out to be another account's and the patient chose to
  /// sign in as its owner: this account is signed out, the sign-in screen is
  /// up. Do not enter.
  switched,
}

/// Run after a sign-in to an online account, before entering the app (behind
/// the `cloud_backup` flag). Looks in the platform's cloud (iCloud on iPhone;
/// Google Drive, which asks for Drive access only, on Android) for a backup
/// this account made, by the owner tags in the backups' plaintext headers.
///
/// - One of this account's: "We found your backup from …", Restore or
///   Start fresh. Restore runs the restore flow on that backup (keychain key,
///   else its password); the owner is checked again once it is unlocked.
/// - Only other accounts' backups (or of unknown owner): nothing is asked;
///   they are under "Other backups" in Settings › Backup › Restore.
/// - None, Drive access declined, or no iCloud account: straight in.
///
/// Asked once per account per install: the answer, and "nothing found", are
/// remembered; a search that could not run (offline) is tried at the next
/// sign-in. Never throws.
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
  if (prefs.restoreAsked(tag)) return SignInRestoreOutcome.enter;

  final target = PatientAppPrefs.defaultBackupTarget();
  final List<BackupCandidate> found;
  try {
    final search = ref.read(restoreEngineForProvider)(target).discover();
    found = await (target == BackupTarget.icloud ? search.timeout(_icloudSearchTimeout) : search);
  } on BackupUnavailableException {
    // No iCloud account, or Google Drive access declined: carry on, and do
    // not ask for it at every sign-in.
    await prefs.setRestoreAsked(tag);
    return SignInRestoreOutcome.enter;
  } on Object {
    // Offline or slow: carry on; the next sign-in looks again.
    return SignInRestoreOutcome.enter;
  }
  // The backup this installation wrote is already on this phone.
  final newest = (await partitionBackupsByOwner(found.where((c) => !c.thisDevice).toList(), userId)).yours.firstOrNull;
  if (newest == null || !context.mounted) {
    await prefs.setRestoreAsked(tag);
    return SignInRestoreOutcome.enter;
  }

  final restore = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      settings: const RouteSettings(name: 'backup/found_yours'),
      builder: (ctx) => FoundYourBackupPage(
        s: s,
        target: target,
        candidate: newest,
        onRestore: () => Navigator.pop(ctx, true),
        onFresh: () => Navigator.pop(ctx, false),
      ),
    ),
  );
  // Start fresh (or Back) is remembered: the backup stays in the cloud and
  // can be restored from Settings › Backup.
  await prefs.setRestoreAsked(tag);
  if (restore != true || !context.mounted) return SignInRestoreOutcome.enter;

  final hasData = await ref.read(phoneHasDataProvider)();
  if (!context.mounted) return SignInRestoreOutcome.enter;
  final exit = await openRestoreFlow(context, target: target, candidate: newest, replaceExisting: hasData);
  return exit is RestoreExitSignIn ? SignInRestoreOutcome.switched : SignInRestoreOutcome.enter;
}

/// "We found your backup from …": this account's backup, found right
/// after signing in, with Restore (`restore.foundYours.restore`) and Start
/// fresh (`restore.foundYours.startFresh`). Back is Start fresh.
class FoundYourBackupPage extends StatelessWidget {
  const FoundYourBackupPage({
    required this.s,
    required this.target,
    required this.candidate,
    required this.onRestore,
    required this.onFresh,
    super.key,
  });

  final PatientAppState s;
  final BackupTarget target;
  final BackupCandidate candidate;
  final VoidCallback onRestore;
  final VoidCallback onFresh;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return BackupStep(
      s: s,
      onBack: onFresh,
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
          label: r.start_fresh,
          variant: BtnVariant.ghost,
          onTap: onFresh,
        ),
      ],
      children: [
        const BackupHero(icon: LucideIcons.sparkles, tone: BackupHeroTone.mint),
        BackupStepHeading(
          s: s,
          title: r.found_title(backupWhen(s, candidate.header.createdAt)),
          body: r.found_body,
        ),
        BackupFoundCard(s: s, target: target, header: candidate.header, thisDevice: candidate.thisDevice),
        const SizedBox(height: 14),
        BackupNote(body: r.offer_note),
      ],
    );
  }
}
