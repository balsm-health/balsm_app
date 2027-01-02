import 'dart:async';

import 'package:account/account.dart' show accountStrings, isolateBackupToken;
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../backup/app_backup_prefs.dart';
import '../widgets/backup_step.dart';
import 'restore_after_sign_in.dart' show phoneHasDataProvider;
import 'restore_flow.dart';

// ── Found later (design R3.9) ───────────────────────────────────────────────

/// This account's backup, found after sign-in carried on without it
/// ("Continue without waiting", or once back online).
class FoundLater {
  const FoundLater({required this.userId, required this.tag, required this.target, required this.candidate});

  final String userId;

  /// The account's owner tag, to remember the answer
  /// ([AppBackupPrefs.setRestoreAsked]).
  final String tag;
  final BackupTarget target;
  final BackupCandidate candidate;
}

/// The backup found later, for the Home card; null when there is none. Lives
/// for the app session only: holds no health data, only the backup's header.
class FoundLaterNotifier extends Notifier<FoundLater?> {
  @override
  FoundLater? build() => null;

  // A method, not a setter: it reads as an event ("found one"), like clear.
  // ignore: use_setters_to_change_properties
  void found(FoundLater f) => state = f;

  void clear() => state = null;
}

final foundLaterProvider = NotifierProvider<FoundLaterNotifier, FoundLater?>(FoundLaterNotifier.new);

/// After a restore opened for [later] closed with [exit]: remembered as
/// answered only when something was restored (its account may still have to be
/// set up). The patient who backed out, for example at the password, finds the
/// offer on Home.
Future<void> settleRestoreOffer(
  ProviderContainer container, {
  required AppBackupPrefs prefs,
  required FoundLater later,
  required RestoreExit? exit,
}) async {
  final isRestored = switch (exit) {
    null || RestoreExitFresh() => prefs.restoredAccountPending,
    RestoreExitDone() || RestoreExitDeviceOnly() || RestoreExitSignIn() => true,
  };
  if (isRestored) return prefs.setRestoreAsked(later.tag);
  container.read(foundLaterProvider.notifier).found(later);
}

/// Waits for [search] (a look sign-in stopped waiting for) and, if it finds
/// one of [userId]'s backups, offers it on Home. Nothing found is
/// remembered, as at sign-in; a failed look is not. Never throws.
void offerWhenFound(
  ProviderContainer container, {
  required Future<List<BackupCandidate>> search,
  required AppBackupPrefs prefs,
  required String userId,
  required String tag,
  required BackupTarget target,
}) {
  unawaited(() async {
    try {
      final found = await search;
      final yours = (await partitionBackupsByOwner(found.where((c) => !c.thisDevice).toList(), userId)).yours;
      if (yours.isEmpty) return await prefs.setRestoreAsked(tag);
      // Signed out (or into another account) meanwhile: not theirs to see.
      if (container.read(currentUserIdProvider)?.value != userId) return;
      container
          .read(foundLaterProvider.notifier)
          .found(FoundLater(userId: userId, tag: tag, target: target, candidate: yours.first));
    } on Object {
      // Offline again, or the cloud did not answer: the next sign-in looks.
    }
  }());
}

/// How long a look that could not reach the cloud waits before trying again
/// by itself, when the phone does not report coming back online (four times
/// as long when it was offline). Overridden in tests.
final lookAgainAfterProvider = Provider<Duration>((_) => const Duration(seconds: 30));

/// Looks again once the phone is back online ([offline]) or after a short
/// wait (the cloud did not answer), then offers what it finds on Home
/// ([offerWhenFound]). Never throws.
void lookAgainLater(
  ProviderContainer container, {
  required bool offline,
  required AppBackupPrefs prefs,
  required String userId,
  required String tag,
  required BackupTarget target,
}) {
  final online = Completer<void>();
  final sub = container.listen<AsyncValue<bool>>(onlineProvider, (previous, next) {
    if (previous?.value == false && next.value == true && !online.isCompleted) online.complete();
  });
  unawaited(() async {
    final wait = container.read(lookAgainAfterProvider);
    await Future.any([online.future, Future<void>.delayed(offline ? wait * 4 : wait)]);
    sub.close();
    if (container.read(currentUserIdProvider)?.value != userId) return;
    final Future<List<BackupCandidate>> search;
    try {
      search = container.read(restoreEngineForProvider)(target).discover();
    } on Object {
      return;
    }
    offerWhenFound(container, search: search, prefs: prefs, userId: userId, tag: tag, target: target);
  }());
}

// ── Unfinished restore (design R3.7, R3.8) ──────────────────────────────────

/// The backupId of a restore that was cut short, signed in; null when none
/// (or the flag is off). Refreshed after a restore flow ends.
final FutureProvider<String?> unfinishedRestoreProvider = FutureProvider.autoDispose<String?>((ref) async {
  if (ref.watch(currentUserIdProvider) == null) return null;
  try {
    return await ref.read(restoreEngineProvider).incompleteRestore();
  } on Object {
    return null;
  }
});

/// Opens the restore over this phone's data; it picks the unfinished one by
/// itself. Looks again once it closes.
Future<void> _finishRestore(BuildContext context, WidgetRef ref) async {
  await openRestoreFlow(context, replaceExisting: true);
  ref.invalidate(unfinishedRestoreProvider);
}

/// Home's backup cards (`BkHomeCard`): an unfinished restore
/// (`RestoreResumeCard`, R3.8), else this account's backup found later
/// (R3.9). Nothing otherwise.
class RestoreHomeCards extends ConsumerWidget {
  const RestoreHomeCards({required this.gutter, super.key});

  final double gutter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    if (!s.backup.featureOn) return const SizedBox.shrink();
    final unfinished = ref.watch(unfinishedRestoreProvider).value;
    final later = ref.watch(foundLaterProvider);
    final me = ref.watch(currentUserIdProvider)?.value;
    final Widget card;
    if (unfinished != null) {
      card = RestoreResumeCard(s: s, onResume: () => unawaited(_finishRestore(context, ref)));
    } else if (later != null && later.userId == me) {
      card = FoundLaterCard(s: s, later: later);
    } else {
      return const SizedBox.shrink();
    }
    return Padding(padding: EdgeInsetsDirectional.fromSTEB(gutter, 0, gutter, 14), child: card);
  }
}

/// `BkFoundLaterCard`: "We found your backup", from which phone and when,
/// Restore (`restore.later.restore`) and Not now (`restore.later.notNow`).
/// Not now is remembered, as at sign-in; Restore once something was restored
/// ([settleRestoreOffer]).
class FoundLaterCard extends ConsumerWidget {
  const FoundLaterCard({required this.s, required this.later, super.key});

  final PatientAppState s;
  final FoundLater later;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = s.strings.restore;
    final h = later.candidate.header;
    final date = backupWhen(s, h.createdAt);
    final body =
        h.deviceModel.isEmpty ? r.later_body_date(date) : r.later_body(isolateBackupToken(h.deviceModel), date);
    final offer = ref.read(foundLaterProvider.notifier);
    void notNow() {
      offer.clear();
      unawaited(s.backup.setRestoreAsked(later.tag));
    }

    // The card goes at once, so nothing after that may need its context.
    Future<void> restore() async {
      final container = ProviderScope.containerOf(context, listen: false);
      final nav = Navigator.of(context);
      offer.clear();
      final hasData = await container.read(phoneHasDataProvider)();
      try {
        await accountStrings.loadFor(Locale(s.lang.value));
      } on Object {
        // The dates fall back to English.
      }
      // Signed out (or into another account) meanwhile: not theirs to see.
      if (!nav.mounted || container.read(currentUserIdProvider)?.value != later.userId) return;
      final exit = await openRestoreFlow(
        nav.context,
        target: later.target,
        candidate: later.candidate,
        replaceExisting: hasData,
      );
      await settleRestoreOffer(container, prefs: s.backup, later: later, exit: exit);
    }

    return Semantics(
      identifier: 'restore.later',
      container: true,
      child: Container(
        padding: const EdgeInsetsDirectional.all(16),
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
              spacing: 12,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration:
                        BoxDecoration(color: s.accent.bg, borderRadius: BorderRadius.circular(AppRadii.control)),
                    child: Icon(LucideIcons.history, size: 21, color: s.accent.d),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(
                        r.later_title,
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                      ),
                      Text(body, style: Typo.bodySm(ar: s.rtl)),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: BackupStepButton(
                    s: s,
                    id: 'restore.later.restore',
                    label: r.offer_restore,
                    onTap: () => unawaited(restore()),
                  ),
                ),
                Expanded(
                  child: BackupStepButton(
                    s: s,
                    id: 'restore.later.notNow',
                    label: r.not_now,
                    variant: BtnVariant.ghost,
                    onTap: notNow,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows "Let's finish restoring your backup" once per app run, when the
/// signed-in app opens with a restore cut short (design R3.7).
class RestoreResumeOnLaunch extends ConsumerStatefulWidget {
  const RestoreResumeOnLaunch({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<RestoreResumeOnLaunch> createState() => _RestoreResumeOnLaunchState();
}

class _RestoreResumeOnLaunchState extends ConsumerState<RestoreResumeOnLaunch> {
  /// Once per app run: "Later" leaves the Home card to remind.
  static bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_offer()));
  }

  Future<void> _offer() async {
    if (_shown || !mounted) return;
    final s = AppScope.of(context);
    if (!s.backup.featureOn) return;
    final unfinished = await ref.read(unfinishedRestoreProvider.future);
    if (unfinished == null || _shown || !mounted) return;
    _shown = true;
    final go = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        settings: const RouteSettings(name: 'backup/restore_unfinished'),
        builder: (ctx) => RestoreLaunchPage(
          s: s,
          onContinue: () => Navigator.pop(ctx, true),
          onLater: () => Navigator.pop(ctx, false),
        ),
      ),
    );
    if (go == true && mounted) await _finishRestore(context, ref);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// `BkResumeLaunch`: the restore was cut short last time; Continue restoring
/// (`restore.launch.continue`) or Later (`restore.launch.later`), which keeps
/// what came back. How far it got is not shown: the restore records that it
/// is unfinished, not how far.
class RestoreLaunchPage extends StatelessWidget {
  const RestoreLaunchPage({required this.s, required this.onContinue, required this.onLater, super.key});

  final PatientAppState s;
  final VoidCallback onContinue;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onLater();
      },
      child: BackupStep(
        s: s,
        foot: [
          BackupStepButton(s: s, id: 'restore.launch.continue', label: r.launch_continue, onTap: onContinue),
          BackupStepButton(s: s, id: 'restore.launch.later', label: r.later, variant: BtnVariant.ghost, onTap: onLater),
        ],
        children: [
          const BackupHero(icon: LucideIcons.history),
          BackupStepHeading(s: s, title: r.launch_title, body: r.launch_body),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(2, 0, 2, 0),
            child: Text(r.launch_note, style: Typo.meta(ar: s.rtl)),
          ),
        ],
      ),
    );
  }
}
