import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart';
import '../backup_format.dart';
import '../i18n/i18n.dart';
import '../screens/backup_cloud_screen.dart' show BackupBadge;
import '../screens/recovery_key_screen.dart';
import 'backup_ui.dart';

/// Asks again whether the phone's key syncs and whether a password is
/// needed (after the patient comes back from Settings).
void refreshBackupKeyState(WidgetRef ref) {
  ref
    ..invalidate(backupKeySyncsProvider)
    ..invalidate(backupPasswordRequiredProvider);
}

/// "Your backup needs a lock" (`backup.jsx` BkKeyCard, frame 5.4) on Storage
/// & sync: backup is on, the phone's key does not sync (iCloud Keychain off)
/// and no password is set. Turn on iCloud Keychain (iOS cannot open that
/// setting for an app: the card says where it is and checks again), or
/// choose a backup password.
///
/// Only on iPhone: on Android the password is always required, so the status
/// card's "Add a backup password" already asks for it.
class BackupKeyCard extends ConsumerWidget {
  const BackupKeyCard({required this.m, required this.prefs, super.key});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncs = ref.watch(backupKeySyncsProvider).value;
    if (!prefs.active || syncs != false || prefs.passwordSet || defaultTargetPlatform == TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 10),
      child: BackupNeedsLockCard(
        m: m,
        onTurnOn: () {
          refreshBackupKeyState(ref);
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(m.keychainHowTo)));
        },
        onPassword: () => unawaited(BackupActions(context, ref, m).setPassword(remove: false)),
      ),
    );
  }
}

/// The card itself: the warning, then the two ways out.
class BackupNeedsLockCard extends StatelessWidget {
  const BackupNeedsLockCard({required this.m, required this.onTurnOn, required this.onPassword, super.key});

  final Messages m;
  final VoidCallback onTurnOn;
  final VoidCallback onPassword;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: BackupTone.warn.background,
                      borderRadius: BorderRadius.circular(AppRadii.control),
                    ),
                    child: Icon(LucideIcons.keySquare, size: 21, color: BackupTone.warn.ink),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.keyCardTitle,
                        style: const TextStyle(
                          fontSize: FontSizes.body,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        m.keyCardIos,
                        style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Semantics(
              identifier: 'backup.keyCardTurnOn',
              container: true,
              child: PButton(m.keyCardTurnOn, onTap: onTurnOn),
            ),
            const SizedBox(height: 4),
            Semantics(
              identifier: 'backup.keyCardPassword',
              container: true,
              child: PButton(m.keyCardPassword, variant: BtnVariant.ghost, onTap: onPassword),
            ),
          ],
        ),
      );
}

/// "How it's locked" on the cloud that holds the backup (`BkSettings`,
/// frames 5.0, 5.5): the phone's key (On, or Off and why), the password
/// (Add, or Change and, when it is not required, Remove), the recovery key,
/// and why a password is required when it is.
///
/// "Remove recovery key" is the app's own row (not in the design): a saved
/// key that may have leaked can be made to stop working.
class BackupLockSection extends ConsumerWidget {
  const BackupLockSection({required this.m, required this.prefs, super.key});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = defaultTargetPlatform == TargetPlatform.android;
    final syncs = ref.watch(backupKeySyncsProvider).value;
    // Unknown counts as required, as BackupService.passwordRequired does.
    final required = ref.watch(backupPasswordRequiredProvider).value ?? true;
    final status = ref.watch(recoveryKeyStatusProvider).value;
    final saved = status?.savedAt;
    final keySet = status?.set ?? false;
    final actions = BackupActions(context, ref, m);
    final where = backupTargetName(m, prefs.target);

    final rows = [
      if (syncs != null)
        BackupRowData(
          id: 'backup.phoneKey',
          icon: android ? LucideIcons.fingerprint : LucideIcons.scanFace,
          label: m.phoneKeyTitle,
          sublabel: switch ((syncs, android)) {
            (true, true) => m.phoneKeyOnAndroid,
            (true, false) => m.phoneKeyOnIos,
            (false, true) => m.phoneKeyOffAndroid,
            (false, false) => m.phoneKeyOffIos,
          },
          trailing: BackupBadge(
            text: syncs ? m.phoneKeyOn : m.phoneKeyOff,
            tone: syncs ? BackupTone.ok : BackupTone.warn,
          ),
        ),
      if (prefs.passwordSet) ...[
        BackupRowData(
          id: 'backup.changePassword',
          icon: LucideIcons.keyRound,
          label: m.passwordChange,
          sublabel: m.passwordChangeSub,
          onTap: () => unawaited(actions.setPassword(remove: false)),
        ),
        if (!required)
          BackupRowData(
            id: 'backup.removePassword',
            icon: LucideIcons.lockOpen,
            label: m.passwordRemove,
            sublabel: m.passwordRemoveSub,
            onTap: () => unawaited(actions.setPassword(remove: true)),
          ),
      ] else
        BackupRowData(
          id: 'backup.addPassword',
          icon: LucideIcons.lock,
          label: m.passwordAdd,
          sublabel: !required
              ? m.passwordAddSub
              : android
                  ? m.passwordAddRequiredSub(where)
                  : m.passwordAddKeySub,
          onTap: () => unawaited(actions.setPassword(remove: false)),
        ),
      BackupRowData(
        id: 'backup.recoveryKey',
        icon: LucideIcons.keySquare,
        label: m.recoveryKeyTitle,
        sublabel: keySet && saved != null ? m.recoveryKeySaved(formatBackupDay(m, saved)) : m.recoveryKeyOptional,
        onTap: () => unawaited(openRecoveryKey(context)),
      ),
      if (keySet)
        BackupRowData(
          id: 'backup.recoveryKeyRemove',
          icon: LucideIcons.keyRound,
          label: m.recoveryKeyRemove,
          sublabel: m.recoveryKeyRemoveSub,
          danger: true,
          onTap: () => unawaited(actions.removeRecoveryKey()),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: LucideIcons.lock, title: m.secLock),
        BackupRowCard(rows: rows),
        if (required)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
            child: Text(
              android ? m.pwRequiredAndroid : m.pwRequiredIos,
              style: const TextStyle(fontSize: FontSizes.meta, height: 1.5, color: AppColors.textTertiary),
            ),
          ),
      ],
    );
  }
}
