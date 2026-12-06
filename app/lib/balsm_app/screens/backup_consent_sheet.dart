import 'dart:async';

import 'package:account/account.dart' show accountMessagesOf, accountStrings, showBackupPasswordSheet;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../prefs.dart';

/// Set once the prompt was offered in this process, so a remount of the
/// signed-in app (sign out and back in) does not offer it twice.
bool _offeredThisLaunch = false;

@visibleForTesting
void resetBackupConsentForTest() => _offeredThisLaunch = false;

/// The one-time "Back up to iCloud / Google Drive?" prompt.
///
/// Offered once the patient is in the app (after onboarding, and on launch
/// for anyone onboarded before it existed). Nothing happens when the backup
/// flag is off, backup is already on, consent was recorded, or the patient
/// said "Not now" before; a dismissed prompt counts as "Not now".
///
/// Accept first lets Google Drive ask for its permission (Android; a
/// cancelled prompt saves nothing and the prompt is offered again next
/// launch), then records consent and turns backup on to the platform's default
/// cloud, then asks for the backup password: required on Android (the key
/// has no synced keychain there), optional on iPhone + iCloud. Without a
/// password the first backup starts at once; with one, setting it starts it.
Future<void> maybeShowBackupConsent(BuildContext context, WidgetRef ref) async {
  final s = AppScope.of(context);
  final prefs = s.backup;
  if (kIsWeb || _offeredThisLaunch) return;
  if (!prefs.featureOn || prefs.enabled || prefs.consentAt != null || prefs.consentDeclined) return;
  _offeredThisLaunch = true;
  final target = PatientAppPrefs.defaultBackupTarget();
  final accepted = await showAppSheet<bool>(
    context,
    name: 'backup/consent',
    textDirection: s.dir,
    builder: (_) => _ConsentSheet(s: s, target: target),
  );
  if (accepted != true) return prefs.declineConsent();
  // Resolved now: the password sheet can outlive this widget's ref.
  final service = ref.read(backupServiceProvider);
  final analytics = ref.read(analyticsLoggerProvider);
  // Google Drive asks for its permission before anything is saved: a
  // cancelled prompt leaves backup off and the prompt is offered again next
  // launch (consent is not recorded).
  if (!await service.connect(target)) return;
  if (!context.mounted) return;
  await prefs.setTarget(target);
  await prefs.setEnabled(true);
  analytics.logEvent('backup_enabled', props: {'target': target.name}, key: true);
  // The password sheet is the account module's, in the app's language
  // (Arabic is a deferred library).
  await accountStrings.loadFor(Locale(s.lang.value));
  if (!context.mounted) return;
  final password = await showBackupPasswordSheet(
    context,
    required: service.passwordRequiredFor(target),
    m: accountMessagesOf(s.lang.value),
  );
  try {
    if (password == null) {
      // A required password left unset: the run reports it needs one and
      // Settings asks again.
      unawaited(service.flush(manual: true));
      return;
    }
    await service.setPassword(password);
    await prefs.setPasswordSet(true);
  } on Object {
    // The backup status line reports what went wrong; nothing to add here.
  }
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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(maybeShowBackupConsent(context, ref));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Pops true on Back up, false on Not now.
class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet({required this.s, required this.target});
  final PatientAppState s;
  final BackupTarget target;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.fromSTEB(20, 10, 20, sheetBottomInset(context, base: 24)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetGrab(),
            const SizedBox(height: 20),
            Icon(LucideIcons.cloudUpload, size: 32, color: s.accent.main),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: Text(
                target == BackupTarget.icloud ? r.consent_title_icloud : r.consent_title_drive,
                textAlign: TextAlign.center,
                style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              r.consent_body,
              textAlign: TextAlign.center,
              style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textTertiary, height: 1.5),
            ),
            const SizedBox(height: 20),
            PButton(
              r.consent_accept,
              block: true,
              accent: s.accent,
              ar: s.rtl,
              onTap: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            PButton(
              r.consent_decline,
              variant: BtnVariant.secondary,
              block: true,
              accent: s.accent,
              ar: s.rtl,
              onTap: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
  }
}
