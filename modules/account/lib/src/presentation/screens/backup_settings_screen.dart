import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart';
import '../i18n/i18n.dart';

/// Backup settings: turn cloud backup on or off, see where it stands, back up
/// now, use mobile data, the password and delete the backup. Choosing where
/// the backup goes is the Storage sheet's job; this screen shows the choice.
/// "Restore from backup" (or "Finish restore", for a restore cut short) opens
/// the app's restore flow, which asks before replacing this phone's data.
///
/// Status text is localized per state; the status message (an error class) is
/// never shown. With the feature flag off, backup cannot be turned on and the
/// screen only offers to restore a backup kept in the cloud.
class BackupSettingsScreen extends ConsumerWidget {
  const BackupSettingsScreen({super.key});

  /// A restore cut short on this phone; false when unknown.
  static final FutureProvider<bool> _incompleteRestore = FutureProvider.autoDispose<bool>((ref) async {
    try {
      return await ref.watch(restoreEngineProvider).incompleteRestore() != null;
    } on Object {
      return false;
    }
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(backupPrefsProvider);
    final m = ref.watch(accountStringsProvider);
    final actions = BackupActions(context, ref, m);

    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BalsmAppBar(title: m.backupTitle),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
                children: [
                  if (!prefs.featureOn)
                    ..._unavailable(context, m, prefs)
                  else
                    ..._body(context, ref, m, prefs, actions),
                  ..._restore(context, ref, m, prefs),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 16, 4, 0),
                    child: Text(
                      m.backupExplainer,
                      style: const TextStyle(fontSize: FontSizes.meta, height: 1.5, color: AppColors.textTertiary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Flag off: nothing can be turned on, but a backup kept in the cloud can
  /// still be restored. On Android a backup in Google Drive cannot be seen
  /// without asking the user to sign in, so "Restore from Google Drive" is
  /// always offered (the flow asks for the account): turning the flag off
  /// never strands a backup.
  List<Widget> _unavailable(BuildContext context, Messages m, BackupPrefs prefs) => [
        _Note(m.backupUnavailable),
        if (prefs.hasKeptBackup)
          BalsmListCard(
            children: [
              BalsmListRow(
                leading: const Icon(Icons.cloud_download_outlined),
                label: m.backupKept(_targetName(m, prefs.target)),
                trailing: Text(m.backupRestore),
                onTap: () => openBackupRestore(context),
              ),
            ],
          )
        else if (defaultTargetPlatform == TargetPlatform.android)
          BalsmListCard(
            children: [
              BalsmListRow(
                leading: const Icon(Icons.cloud_download_outlined),
                label: m.restoreFromDrive,
                onTap: () => openBackupRestore(context),
              ),
            ],
          ),
      ];

  /// "Finish restore" for a restore cut short; otherwise, with the flag on,
  /// "Restore from backup". The flow itself asks before replacing data.
  List<Widget> _restore(BuildContext context, WidgetRef ref, Messages m, BackupPrefs prefs) {
    final finish = ref.watch(_incompleteRestore).value ?? false;
    // Off with a kept backup, its own "Restore" row already offers this.
    if (!finish && (!prefs.featureOn || (!prefs.enabled && prefs.hasKeptBackup))) return const [];
    return [
      const SizedBox(height: 16),
      BalsmListCard(
        children: [
          BalsmListRow(
            leading: const Icon(Icons.restore),
            label: finish ? m.finishRestore : m.restoreTitle,
            sublabel: finish ? m.finishRestoreSub : null,
            onTap: () => openBackupRestore(context),
          ),
        ],
      ),
    ];
  }

  List<Widget> _body(BuildContext context, WidgetRef ref, Messages m, BackupPrefs prefs, BackupActions actions) {
    final on = prefs.enabled;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final iosIcloud = ios && prefs.target == BackupTarget.icloud;
    final status = ref.watch(syncStatusProvider);
    final progress = ref.watch(backupProgressProvider);
    final targetName = _targetName(m, prefs.target);
    final showBanner = on && iosIcloud && !prefs.passwordSet && !prefs.passwordBannerDismissed;

    return [
      // "Not now" on the one-time prompt: a quiet reminder while backup is off.
      if (!on && prefs.consentDeclined) _Note(m.consentDeclinedNote),
      if (showBanner) ...[
        _PasswordBanner(
          text: m.bannerPassword,
          add: m.bannerAdd,
          dismiss: m.bannerDismiss,
          onAdd: () => actions.setPassword(remove: false),
          onDismiss: prefs.dismissPasswordBanner,
        ),
        const SizedBox(height: 16),
      ],
      BalsmListCard(
        children: [
          BalsmListRow(
            leading: const Icon(Icons.cloud_outlined),
            label: m.backupSwitch,
            sublabel: on ? null : m.backupOffNote,
            trailing: Switch(
              value: on,
              onChanged: (v) => v ? actions.turnOn(prefs.target) : actions.turnOff(),
            ),
            showChevron: false,
          ),
        ],
      ),
      if (on) ...[
        const SizedBox(height: 16),
        BalsmListCard(
          children: [
            BalsmListRow(
              leading: const Icon(Icons.cloud_done_outlined),
              label: m.backupTargetRow,
              trailing: Text(targetName),
              showChevron: false,
            ),
            BalsmListRow(
              leading: const Icon(Icons.info_outline),
              label: m.backupStatus,
              sublabel: backupStatusText(m, status, targetName: targetName, progress: progress),
              showChevron: false,
            ),
            if (BackupService.needsDriveConnect(status, prefs.target))
              BalsmListRow(
                leading: const Icon(Icons.link),
                label: m.connectDrive,
                onTap: actions.connectDrive,
              ),
            if (status.state == SyncState.ownedElsewhere)
              BalsmListRow(
                leading: const Icon(Icons.phone_android),
                label: m.backUpSeparately,
                onTap: () async {
                  await ref.read(backupServiceProvider).backUpSeparately();
                },
              ),
            BalsmListRow(
              leading: const Icon(Icons.cloud_upload_outlined),
              label: m.backupNow,
              onTap: actions.backUpNow,
            ),
          ],
        ),
        const SizedBox(height: 16),
        BalsmListCard(
          children: [
            BalsmListRow(
              leading: const Icon(Icons.network_cell),
              label: m.cellularTitle,
              sublabel: m.cellularSub,
              trailing: Switch(value: prefs.cellular, onChanged: prefs.setCellular),
              showChevron: false,
            ),
            BalsmListRow(
              leading: const Icon(Icons.lock_outline),
              label: m.passwordRow,
              sublabel: prefs.passwordSet ? m.passwordIsSet : m.passwordNotSet,
              trailing: Text(prefs.passwordSet ? m.passwordChange : m.passwordAdd),
              onTap: () => actions.setPassword(remove: false),
            ),
            // Only where the key also lives in the synced keychain: on Android
            // and with Drive the password is what protects the backup.
            if (iosIcloud && prefs.passwordSet)
              BalsmListRow(
                leading: const Icon(Icons.lock_open_outlined),
                label: m.passwordRemove,
                onTap: () => actions.setPassword(remove: true),
              ),
          ],
        ),
        const SizedBox(height: 16),
        BalsmListCard(
          children: [
            BalsmListRow(
              leading: const Icon(Icons.delete_outline, color: AppColors.danger),
              label: m.deleteBackup,
              onTap: actions.deleteBackup,
            ),
          ],
        ),
      ],
      if (!on && prefs.hasKeptBackup) ...[
        const SizedBox(height: 16),
        BalsmListCard(
          children: [
            BalsmListRow(
              leading: const Icon(Icons.cloud_download_outlined),
              label: m.backupKept(targetName),
              trailing: Text(m.backupRestore),
              onTap: () => openBackupRestore(context),
            ),
          ],
        ),
      ],
    ];
  }

  String _targetName(Messages m, BackupTarget t) => backupTargetName(m, t);
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 4, 12),
        child: Text(text, style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textSecondary)),
      );
}

/// "Add a password so you can restore even if…": iPhone + iCloud keep the key
/// in the iCloud Keychain, which the user can lose access to.
class _PasswordBanner extends StatelessWidget {
  const _PasswordBanner({
    required this.text,
    required this.add,
    required this.dismiss,
    required this.onAdd,
    required this.onDismiss,
  });

  final String text;
  final String add;
  final String dismiss;
  final VoidCallback onAdd;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 8),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5)),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: onDismiss, child: Text(dismiss)),
                TextButton(onPressed: onAdd, child: Text(add)),
              ],
            ),
          ],
        ),
      );
}
