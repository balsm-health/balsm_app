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

/// The recovery key as the screens need it: whether the backup's own key
/// syncs (null: unknown, show nothing) and the recovery key's status.
({bool? syncs, bool set, DateTime? savedAt}) _keyState(WidgetRef ref) {
  final syncs = ref.watch(backupKeySyncsProvider).value;
  final status = ref.watch(recoveryKeyStatusProvider).value;
  return (syncs: syncs, set: status?.set ?? false, savedAt: status?.savedAt);
}

/// "Save your recovery key" (`backup.jsx` BkKeyCard, frame 5.4) on Storage &
/// sync: only while backup is on, the backup's key does not sync by itself
/// and no recovery key is saved.
class BackupKeyCard extends ConsumerWidget {
  const BackupKeyCard({required this.m, required this.prefs, super.key});

  final Messages m;
  final BackupPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = _keyState(ref);
    if (!prefs.active || k.syncs != false || (k.set && k.savedAt != null)) return const SizedBox.shrink();
    final android = defaultTargetPlatform == TargetPlatform.android;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 10),
      child: Container(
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
                        android ? m.keyCardAndroid : m.keyCardIos,
                        style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Semantics(
              identifier: 'backup.recoveryKeyCard',
              container: true,
              child: PButton(m.keyCardButton, onTap: () => unawaited(openRecoveryKey(context))),
            ),
          ],
        ),
      ),
    );
  }
}

/// The key rows under the backup password (`BkSettings`): "Backup key" when
/// it syncs by itself and no recovery key is set (nothing to do), else
/// "Recovery key" (Needed until saved) and, with one set, "Remove recovery
/// key". Nothing while it is unknown whether the key syncs.
class BackupKeyRows extends ConsumerWidget {
  const BackupKeyRows({required this.m, super.key});

  final Messages m;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = _keyState(ref);
    final syncs = k.syncs;
    if (syncs == null) return const SizedBox.shrink();
    final android = defaultTargetPlatform == TargetPlatform.android;
    final saved = k.savedAt;
    final rows = syncs && !k.set
        ? [
            BackupRowData(
              id: 'backup.keyRow',
              icon: LucideIcons.keySquare,
              label: m.keyBackupTitle,
              sublabel: android ? m.keyBackupAndroid : m.keyBackupIos,
            ),
          ]
        : [
            BackupRowData(
              id: 'backup.recoveryKey',
              icon: LucideIcons.keySquare,
              label: m.recoveryKeyTitle,
              sublabel: k.set && saved != null ? m.recoveryKeySaved(formatBackupDay(m, saved)) : m.recoveryKeyNotSaved,
              trailing: k.set && saved != null ? null : BackupBadge(text: m.recoveryKeyNeeded, tone: BackupTone.warn),
              onTap: () => unawaited(openRecoveryKey(context)),
            ),
            if (k.set)
              BackupRowData(
                id: 'backup.recoveryKeyRemove',
                icon: LucideIcons.keyRound,
                label: m.recoveryKeyRemove,
                sublabel: m.recoveryKeyRemoveSub,
                danger: true,
                onTap: () => unawaited(BackupActions(context, ref, m).removeRecoveryKey()),
              ),
          ];
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 10),
      child: BackupRowCard(rows: rows),
    );
  }
}
