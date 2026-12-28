import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart';
import '../i18n/i18n.dart';
import 'backup_status_card.dart';
import 'backup_ui.dart';

/// The backup's size in the cloud, and Google Drive's space when Drive is
/// full; both only refine the status card's copy and the cloud's row. Refreshed
/// when the target or the last run changes. Never fails: unknown is null.
final FutureProvider<({int? bytes, CloudQuota? quota})> backupSpaceProvider =
    FutureProvider.autoDispose<({int? bytes, CloudQuota? quota})>((ref) async {
  final (active, target) = ref.watch(backupPrefsProvider.select((p) => (p.active, p.target)));
  final (state, _) = ref.watch(syncStatusProvider.select((s) => (s.state, s.lastSyncedAt)));
  if (!active) return (bytes: null, quota: null);
  final service = ref.watch(backupServiceProvider);
  Future<T?> quiet<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } on Object {
      return null;
    }
  }

  final bytes = await quiet(service.lastBackupBytes);
  final quota = state == SyncState.quotaFull && target == BackupTarget.drive ? await quiet(service.quota) : null;
  return (bytes: bytes, quota: quota);
});

/// The status card, Back up now and what protects the copy: "Cloud backup" on
/// the Storage & sync screen ([hub]), "Backup here" on the cloud that holds
/// the backup.
///
/// The hub also carries the reminder after "Not now", the iCloud password
/// banner and, with backup off, the kept backup's Restore row.
/// [onShowSpace] is "See what's using space" (phone almost full); without it
/// the card does not offer it.
class BackupStatusSection extends ConsumerWidget {
  const BackupStatusSection({
    required this.m,
    required this.prefs,
    required this.title,
    super.key,
    this.hub = false,
    this.onShowSpace,
    this.isSecond = false,
  });

  /// The second backup's card, on its cloud's page.
  final bool isSecond;

  final Messages m;
  final BackupPrefs prefs;
  final String title;
  final bool hub;
  final VoidCallback? onShowSpace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = prefs.enabled;
    // Without a password (iPhone only) the phone's key in iCloud Keychain locks it.
    final keyOnly = defaultTargetPlatform == TargetPlatform.iOS && !prefs.passwordSet;
    final second = prefs.second;
    final secondStatus = ref.watch(secondBackupStatusProvider);
    final status = isSecond ? secondStatus : ref.watch(syncStatusProvider);
    final target = isSecond ? second ?? prefs.target : prefs.target;
    final progress = ref.watch(backupProgressProvider);
    final space = ref.watch(backupSpaceProvider).value;
    final actions = BackupActions(context, ref, m);
    final showSpace = onShowSpace;
    // Only an iPhone has a second cloud to move the backup to.
    final other = defaultTargetPlatform == TargetPlatform.iOS && second == null
        ? (prefs.target == BackupTarget.icloud ? BackupTarget.drive : BackupTarget.icloud)
        : null;
    final plain = backupStatusView(
      m,
      enabled: on,
      status: status,
      target: target,
      progress: progress,
      backupBytes: isSecond ? null : space?.bytes,
      quota: isSecond ? null : space?.quota,
      places: !isSecond && second != null && secondStatus.state == SyncState.synced
          ? m.bothClouds(backupTargetName(m, target), backupTargetName(m, second))
          : null,
      canShowSpace: showSpace != null,
      otherCloud: other != null,
    );
    // An older phone's copy of this same backup: this one may replace it.
    final view = isSecond && status.state == SyncState.ownedElsewhere
        ? BackupStatusView(
            kind: plain.kind,
            tone: plain.tone,
            icon: plain.icon,
            title: m.secondOtherTitle,
            body: m.secondOtherBody(backupTargetName(m, target)),
            action: BackupStatusAction.backUpSeparately,
            actionLabel: m.secondReplace,
          )
        : plain;
    final running = view.kind == 'running';

    void act(BackupStatusAction a) => unawaited(
          switch (a) {
            BackupStatusAction.turnOn => actions.turnOn(prefs.target),
            BackupStatusAction.backUpNow => actions.backUpNow(),
            BackupStatusAction.allowMobileData => actions.setMobileData(true),
            BackupStatusAction.connectDrive => actions.connectDrive(),
            BackupStatusAction.addPassword => actions.setPassword(remove: false),
            BackupStatusAction.backUpSeparately => isSecond ? actions.replaceSecond() : actions.backUpSeparately(),
            BackupStatusAction.seeSpace => Future.sync(() => showSpace?.call()),
            BackupStatusAction.restore => Future.sync(() => openBackupRestore(context)),
            BackupStatusAction.replacePaused => actions.replacePaused(),
            BackupStatusAction.useAnotherAccount => other == null ? Future<void>.value() : actions.switchTarget(other),
          },
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupSectionHeader(icon: LucideIcons.cloudUpload, title: title),
        // "Not now" on the one-time prompt: a quiet reminder while backup is off.
        if (hub && !on && prefs.consentDeclined) ...[
          BackupNote(body: m.consentDeclinedNote),
          const SizedBox(height: 10),
        ],
        BackupStatusCard(view: view, onAction: act),
        if (view.kind == 'ok' || running) ...[
          const SizedBox(height: 10),
          Semantics(
            identifier: 'backup.backUpNow',
            container: true,
            child: PButton(
              running ? m.backingUp : m.backupNow,
              block: true,
              variant: BtnVariant.secondary,
              icon: LucideIcons.refreshCw,
              loading: running,
              onTap: actions.backUpNow,
            ),
          ),
        ],
        if (view.kind == 'ok') ...[
          const SizedBox(height: 8),
          BackupIncrementalLine(text: m.incrLine),
        ],
        if (on) ...[
          const SizedBox(height: 10),
          BackupNote(
            icon: LucideIcons.lock,
            tone: BackupTone.ok,
            title: m.privacyTitle,
            body: keyOnly ? m.privacyKeychain : m.privacyPassword,
          ),
        ],
        // Said before backup is turned on, not first in the password sheet.
        if (hub && !on) ...[
          const SizedBox(height: 10),
          BackupNote(
            icon: LucideIcons.keyRound,
            title: m.pwWhatTitle,
            body: defaultTargetPlatform == TargetPlatform.iOS ? m.pwWhatBodyIos : m.pwWhatBodyAndroid,
          ),
        ],
        if (hub && !on && prefs.hasKeptBackup) ...[
          const SizedBox(height: 10),
          BackupRowCard(
            rows: [
              BackupRowData(
                id: 'backup.keptRestore',
                icon: LucideIcons.cloudDownload,
                label: m.backupKept(backupTargetName(m, prefs.target)),
                trailing: Text(m.backupRestore),
                onTap: () => openBackupRestore(context),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
