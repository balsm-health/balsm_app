import 'dart:async';

import 'package:account/account.dart'
    show
        BackupActions,
        BackupCloudIcon,
        BackupNote,
        accountMessagesOf,
        accountStrings,
        chooseBackupProtection,
        connectBackupCloud,
        openRecoveryKey;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../backup/app_backup_prefs.dart';
import '../own_sync/ui/own_sync_texts.dart';
import '../prefs.dart';
import '../storage_target.dart';
import '../widgets/backup_step.dart';
import '../widgets/badges.dart';

/// Set once the prompt was offered in this process, so a remount of the
/// signed-in app (sign out and back in) does not offer it twice.
bool _offeredThisLaunch = false;

@visibleForTesting
void resetBackupConsentForTest() => _offeredThisLaunch = false;

/// The one-time ask to turn backup on (`backup.jsx` BkIntro), then where it
/// goes (BkWhere), then how it is locked (BkProtect / BkPassword).
///
/// Offered once the patient is in the app (after onboarding, and on launch
/// for anyone onboarded before it existed). Nothing happens when the backup
/// flag is off, backup is already on, consent was recorded, or the patient
/// said "Not now" before; leaving the ask (Back) counts as "Not now".
///
/// "Turn on backup" leads to the choice of cloud: iPhone offers iCloud
/// (first) and Google Drive, Android Google Drive; Balsm Cloud shows as
/// coming soon and cannot be picked. Continue first makes sure that cloud can
/// be reached (`connectBackupCloud`: Google Drive asks for its permission,
/// iCloud needs the device signed in; when it can't, a sheet says nothing was
/// backed up and offers to try again, the other cloud or "Not now", which
/// counts as declining), then asks how it is locked (`chooseBackupProtection`): on
/// iPhone "Locked with your phone's key" with an optional password and
/// recovery key, on Android the backup password, which is required there.
/// Only then is consent recorded and backup turned on with that cloud, and the
/// first backup starts. A chosen password is saved before that: when it cannot
/// be, backup stays off and a message says so.
Future<void> maybeShowBackupConsent(BuildContext context, WidgetRef ref) async {
  final s = AppScope.of(context);
  final prefs = s.backup;
  if (kIsWeb || _offeredThisLaunch) return;
  if (!prefs.featureOn || prefs.enabled || prefs.consentAt != null || prefs.consentDeclined) return;
  _offeredThisLaunch = true;
  final telemetry = BackupTelemetry(ref.read(analyticsLoggerProvider))..event(ProductEvent.backupOfferShown);
  Future<void> decline(String how) {
    telemetry.event(ProductEvent.backupOfferDeclined, props: {'result': how});
    return prefs.declineConsent();
  }

  final target = await Navigator.of(context).push<BackupTarget>(
    MaterialPageRoute<BackupTarget>(
      settings: const RouteSettings(name: 'backup/consent'),
      builder: (_) => Directionality(textDirection: s.dir, child: _ConsentFlow(s: s)),
    ),
  );
  if (target == null) return decline(ProductBackupDecline.notNow);
  if (!context.mounted) return;
  // Resolved now: the password sheet can outlive this widget's ref.
  final service = ref.read(backupServiceProvider);
  // The next steps are the account module's, in the app's language (Arabic is
  // a deferred library).
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  final m = accountMessagesOf(s.lang.value);
  // Paused (an account was removed from this phone, even before a reinstall:
  // the pause outlives the app): offer the restore before replacing the copy.
  final wasPaused = await service.isPaused();
  if (!context.mounted) return;
  if (wasPaused) {
    final replace = await BackupActions(context, ref, m).confirmReplacePaused(accent: s.accent);
    if (!replace || !context.mounted) return;
  }
  // Before anything is saved the cloud must be reachable; if it isn't, the
  // patient is told so there and then, and "Not now" there is a "Not now".
  final cloud = await connectBackupCloud(context, m: m, service: service, target: target, accent: s.accent);
  if (cloud == null) return decline(ProductBackupDecline.notConnected);
  if (!context.mounted) return;
  final protection = await chooseBackupProtection(context, m: m, service: service, accent: s.accent);
  // Back from the lock step: nothing saved, and the ask comes back next
  // launch (consent is not recorded).
  if (protection == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final now = await BackupActions(context, ref, m).mayUseMobileData(accent: s.accent);
  try {
    // Another account's backup stays as it is; this one gets its own.
    await service.claim();
  } on Object catch (e, st) {
    telemetry.unexpected(BackupStage.backup, e, st);
    messenger?.showSnackBar(SnackBar(content: Text(m.backupFailed)));
    return;
  }
  final before = prefs.target;
  await prefs.setTarget(cloud);
  if (protection.password case final password?) {
    // Before backup is on: it never runs without the lock the patient chose.
    try {
      // First: a password cannot be set on a backup that is not this phone's.
      if (wasPaused) await service.liftPause();
      await service.setPassword(password);
      await prefs.setPasswordSet(true);
    } on Object catch (e, st) {
      telemetry.unexpected(BackupStage.backup, e, st);
      await _undoFailedPassword(prefs, service, target: before, wasPaused: wasPaused);
      messenger?.showSnackBar(SnackBar(content: Text(s.strings.restore.consent_pw_failed)));
      return;
    }
  }
  await prefs.setEnabled(true);
  telemetry.event(ProductEvent.backupEnabled, props: {'target': cloud.name}, key: true);
  if (protection.recoveryKey && context.mounted) unawaited(openRecoveryKey(context, accent: s.accent));
  try {
    if (wasPaused && protection.password == null) await service.liftPause();
    await service.flush(manual: now);
  } on Object {
    // The backup status line reports what went wrong; nothing to add here.
  }
}

/// Puts the cloud and the pause back as they were, so an earlier backup is
/// still offered for restore before it is replaced.
Future<void> _undoFailedPassword(
  AppBackupPrefs prefs,
  BackupService service, {
  required BackupTarget target,
  required bool wasPaused,
}) async {
  try {
    if (wasPaused) await service.pauseAutomatic();
    await prefs.setTarget(target);
  } on Object {
    // Backup is off either way.
  }
}

/// "Back up to `<cloud>`" on a cloud's screen in Storage & sync (`BkFlow`
/// `onTurnOn(c)`): the same ask, then Where with [target] already picked.
/// Leaving it changes nothing (it is not the one-time prompt, so "Not now" is
/// not recorded). The chosen cloud then goes through the account module's
/// [BackupActions.turnOn], as the status card's "Turn on backup" does: a
/// paused backup is offered for restore before it is replaced, Google Drive
/// asks for its permission, and how it is locked follows.
Future<void> startBackupConsent(BuildContext context, WidgetRef ref, BackupTarget target) async {
  final s = AppScope.of(context);
  if (!s.backup.featureOn || s.backup.enabled) return;
  final picked = await Navigator.of(context).push<BackupTarget>(
    MaterialPageRoute<BackupTarget>(
      settings: const RouteSettings(name: 'backup/consent'),
      builder: (_) => Directionality(textDirection: s.dir, child: _ConsentFlow(s: s, initial: target)),
    ),
  );
  if (picked == null || !context.mounted) return;
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  await BackupActions(context, ref, accountMessagesOf(s.lang.value)).turnOn(picked);
}

/// Offers the backup prompt on the first frame after [child] mounts (the
/// signed-in app).
class BackupConsentOnLaunch extends ConsumerStatefulWidget {
  const BackupConsentOnLaunch({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<BackupConsentOnLaunch> createState() => _BackupConsentOnLaunchState();
}

class _BackupConsentOnLaunchState extends ConsumerState<BackupConsentOnLaunch> {
  // What decides when the ask can be offered: the saved choices and the
  // flag (which may arrive after launch), and the screen above the app (the
  // terms page closing after sign-up), which must be gone first.
  Listenable? _prefs;
  Animation<double>? _above;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final prefs = AppScope.of(context).backup;
    if (!identical(prefs, _prefs)) {
      _prefs?.removeListener(_offer);
      _prefs = prefs..addListener(_offer);
    }
    final above = ModalRoute.of(context)?.secondaryAnimation;
    if (!identical(above, _above)) {
      _above?.removeStatusListener(_onAbove);
      _above = above?..addStatusListener(_onAbove);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _offer());
  }

  void _onAbove(AnimationStatus _) => _offer();

  /// Offers the ask once nothing is on top of the app or still animating
  /// away: pushed earlier, it would open under or over a closing page, and a
  /// tap meant for that page could land on "Not now".
  void _offer() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && (!route.isCurrent || route.secondaryAnimation?.status != AnimationStatus.dismissed)) return;
    unawaited(maybeShowBackupConsent(context, ref));
  }

  @override
  void dispose() {
    _prefs?.removeListener(_offer);
    _above?.removeStatusListener(_onAbove);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The clouds this phone can pick, in the design's order; Balsm Cloud is
/// shown (as coming soon) but is not a backup target.
List<StorageTarget> _clouds() => [
      if (defaultTargetPlatform == TargetPlatform.iOS) StorageTarget.icloud,
      StorageTarget.gdrive,
      StorageTarget.balsmCloud,
    ];

/// Intro, then Where. Pops the chosen cloud, or null for "Not now".
class _ConsentFlow extends StatefulWidget {
  const _ConsentFlow({required this.s, this.initial});
  final PatientAppState s;

  /// The cloud Where starts on; else the platform's default.
  final BackupTarget? initial;

  @override
  State<_ConsentFlow> createState() => _ConsentFlowState();
}

class _ConsentFlowState extends State<_ConsentFlow> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  final _where = ValueNotifier<bool>(false);
  late final _pick = ValueNotifier<BackupTarget>(widget.initial ?? PatientAppPrefs.defaultBackupTarget());

  @override
  void dispose() {
    _where.dispose();
    _pick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: _where,
        builder: (context, where, _) => PopScope(
          // Back from Where returns to the ask; Back from the ask is "Not now".
          canPop: !where,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _where.value = false;
          },
          child: where
              ? _Where(s: widget.s, pick: _pick, onBack: () => _where.value = false)
              : _Intro(s: widget.s, onNext: () => _where.value = true),
        ),
      );
}

/// `BkIntro`: why back up, in three points, and the one-time choice.
class _Intro extends StatelessWidget {
  const _Intro({required this.s, required this.onNext});
  final PatientAppState s;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final points = [
      (LucideIcons.folderHeart, r.consent_p1_t, r.consent_p1_b),
      (LucideIcons.lock, r.consent_p2_t, r.consent_p2_b),
      (LucideIcons.smartphone, r.consent_p3_t, r.consent_p3_b),
    ];
    return BackupStep(
      s: s,
      top: Semantics(
        identifier: 'backup.consentLater',
        container: true,
        child: PButton(
          r.consent_decline,
          variant: BtnVariant.ghost,
          accent: s.accent,
          ar: s.rtl,
          onTap: () => Navigator.pop(context),
        ),
      ),
      foot: [
        BackupStepButton(
          s: s,
          id: 'backup.consentTurnOn',
          label: r.consent_accept,
          icon: LucideIcons.cloudUpload,
          onTap: onNext,
        ),
        Text(r.consent_foot, textAlign: TextAlign.center, style: Typo.meta(ar: s.rtl)),
      ],
      children: [
        const BackupHero(icon: LucideIcons.shieldCheck),
        BackupStepHeading(s: s, title: r.consent_title, body: r.consent_body),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: points.indexed
                .map(
                  (e) => Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
                    decoration: BoxDecoration(
                      border: e.$1 == 0 ? null : const Border(top: BorderSide(color: AppColors.ink100)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration:
                                BoxDecoration(color: s.accent.bg, borderRadius: BorderRadius.circular(AppRadii.md)),
                            child: Icon(e.$2.$1, size: 18, color: s.accent.d),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.$2.$2,
                                style: Typo.body(ar: s.rtl)
                                    .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                              ),
                              const SizedBox(height: 2),
                              Text(e.$2.$3, style: Typo.meta(ar: s.rtl)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

/// `BkWhere`: one radio card per cloud; Balsm Cloud is coming soon.
class _Where extends StatelessWidget {
  const _Where({required this.s, required this.pick, required this.onBack});
  final PatientAppState s;
  final ValueNotifier<BackupTarget> pick;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final android = defaultTargetPlatform != TargetPlatform.iOS;
    return BackupStep(
      s: s,
      onBack: onBack,
      foot: [
        BackupStepButton(
          s: s,
          id: 'backup.whereContinue',
          label: s.strings.common.continue_,
          onTap: () => Navigator.pop(context, pick.value),
        ),
      ],
      children: [
        BackupStepHeading(s: s, title: r.where_title, body: s.backupPlaceText),
        Semantics(
          label: r.where_label,
          container: true,
          child: ValueListenableBuilder<BackupTarget>(
            valueListenable: pick,
            builder: (context, picked, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: _clouds()
                  .map(
                    (t) => _CloudOption(
                      s: s,
                      target: t,
                      selected: t.toBackupTarget() == picked,
                      subtitle: switch (t) {
                        StorageTarget.icloud => r.where_icloud,
                        StorageTarget.gdrive => r.where_drive,
                        _ => r.where_balsm,
                      },
                      onTap: switch (t.toBackupTarget()) {
                        final target? => () => pick.value = target,
                        null => null,
                      },
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        if (android) ...[
          const SizedBox(height: 16),
          BackupNote(body: r.where_android),
        ],
      ],
    );
  }
}

/// A radio card: the cloud's mark, name and line, and the radio dot. Without
/// [onTap] it is the disabled "Coming soon" row.
class _CloudOption extends StatelessWidget {
  const _CloudOption({
    required this.s,
    required this.target,
    required this.selected,
    required this.subtitle,
    required this.onTap,
  });

  final PatientAppState s;
  final StorageTarget target;
  final bool selected;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final soon = onTap == null;
    final accent = s.accent.main;
    final engine = target.toBackupTarget();
    return Semantics(
      identifier: 'backup.where.${target.id}',
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: !soon,
      button: true,
      label: '${target.label(st)}. $subtitle',
      // The excluded InkWell's tap goes with it; the node carries its own.
      onTap: onTap,
      excludeSemantics: true,
      child: Opacity(
        opacity: soon ? 0.6 : 1,
        child: Material(
          color: selected ? s.accent.bg : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.tile),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadii.tile),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.tile),
                border: Border.all(color: selected ? accent : AppColors.ink100, width: 1.5),
              ),
              child: Row(
                children: [
                  if (engine != null)
                    BackupCloudIcon(target: engine)
                  else
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: storageCfg(target).bg,
                        borderRadius: BorderRadius.circular(AppRadii.control),
                      ),
                      child: StorageIcon(target, size: 22),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              target.label(st),
                              style: Typo.body(ar: s.rtl)
                                  .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                            ),
                            // A plain `.b-badge`: no fill, 12 px / 600.
                            if (soon)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                child: Text(
                                  st.store_coming_soon,
                                  style: Typo.bodyFace(s.rtl).copyWith(
                                    fontSize: FontSizes.meta,
                                    fontWeight: FontWeight.w600,
                                    height: 1.4,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(subtitle, style: Typo.meta(ar: s.rtl)),
                      ],
                    ),
                  ),
                  if (!soon) ...[
                    const SizedBox(width: 8),
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.surface,
                        border: selected
                            ? Border.all(color: accent, width: 7)
                            : Border.all(color: AppColors.textTertiary, width: 1.5),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
