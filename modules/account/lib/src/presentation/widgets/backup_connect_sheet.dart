import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_actions.dart' show backupTargetName;
import '../i18n/i18n.dart';
import 'backup_ui.dart';

/// Makes sure a backup being turned on can reach [target]
/// ([BackupService.connect]): Google Drive asks for its permission, iCloud
/// needs the device to be signed in to it.
///
/// When it cannot, says so at that moment instead of going on as if backup
/// had started: the device is signed out (or Google Drive was not allowed),
/// nothing was backed up and backup stays off. From there: try again, the
/// other cloud (iPhone and iPad), or not now.
///
/// Returns the cloud that is connected, which may be the other one; null for
/// "Not now". Nothing is saved here either way. Backup stays off rather than
/// waiting for a sign-in, because how it is locked (iCloud Keychain, or a
/// password) can only be settled once the account is there.
Future<BackupTarget?> connectBackupCloud(
  BuildContext context, {
  required Messages m,
  required BackupService service,
  required BackupTarget target,
  Accent? accent,
}) async {
  if (await service.connect(target)) return target;
  if (!context.mounted) return null;
  final next = await showAppSheet<BackupTarget>(
    context,
    name: 'backup/not_connected',
    accent: accent,
    builder: (_) => _NotConnectedSheet(m: m, target: target, retry: () => service.connect(target)),
  );
  if (next == null || next == target || !context.mounted) return next;
  return connectBackupCloud(context, m: m, service: service, target: next, accent: accent);
}

/// "This device is signed out of iCloud" / "Google Drive isn't connected".
/// Pops [target] once a retry connected it, the other cloud when chosen, and
/// null for "Not now".
class _NotConnectedSheet extends StatefulWidget {
  const _NotConnectedSheet({required this.m, required this.target, required this.retry});

  final Messages m;
  final BackupTarget target;
  final Future<bool> Function() retry;

  @override
  State<_NotConnectedSheet> createState() => _NotConnectedSheetState();
}

/// Where the sheet's "Try again" stands.
enum _Retry { none, running, failed }

class _NotConnectedSheetState extends State<_NotConnectedSheet> {
  // Not setState: view state lives in a listenable (CODING_STANDARDS §7).
  final _retry = ValueNotifier<_Retry>(_Retry.none);

  @override
  void dispose() {
    _retry.dispose();
    super.dispose();
  }

  Future<void> _again() async {
    _retry.value = _Retry.running;
    final ok = await widget.retry();
    if (!mounted) return;
    if (ok) return Navigator.pop(context, widget.target);
    _retry.value = _Retry.failed;
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final icloud = widget.target == BackupTarget.icloud;
    // Only an iPhone or iPad has a second cloud.
    final other = switch (widget.target) {
      _ when defaultTargetPlatform != TargetPlatform.iOS => null,
      BackupTarget.icloud => BackupTarget.drive,
      BackupTarget.drive => BackupTarget.icloud,
    };
    final still = icloud ? m.outIcloudStill : m.outDriveStill;
    return BackupSheetFrame(
      title: icloud ? m.stIcloudOutTitle : m.outDriveTitle,
      closeLabel: m.close,
      icon: BackupCloudIcon(target: widget.target, size: 32),
      children: [
        BackupIconLine(icon: LucideIcons.cloudOff, text: icloud ? m.outIcloudBody : m.outDriveBody),
        BackupIconLine(icon: LucideIcons.clock, text: m.outLater),
        const SizedBox(height: 6),
        ValueListenableBuilder<_Retry>(
          valueListenable: _retry,
          builder: (context, retry, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (retry == _Retry.failed)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 10),
                  child: LiveMessage(
                    message: still,
                    assertive: true,
                    child: Text(
                      still,
                      style: const TextStyle(
                        fontSize: FontSizes.bodySm,
                        fontWeight: FontWeight.w600,
                        color: AppColors.warningInk,
                      ),
                    ),
                  ),
                ),
              Semantics(
                identifier: 'backup.outRetry',
                container: true,
                child: PButton(
                  m.tryAgain,
                  block: true,
                  loading: retry == _Retry.running,
                  onTap: () => unawaited(_again()),
                ),
              ),
            ],
          ),
        ),
        if (other != null) ...[
          const SizedBox(height: 8),
          Semantics(
            identifier: 'backup.outUseOther',
            container: true,
            child: PButton(
              m.outUse(backupTargetName(m, other)),
              block: true,
              variant: BtnVariant.secondary,
              onTap: () => Navigator.pop(context, other),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Semantics(
          identifier: 'backup.outNotNow',
          container: true,
          child: PButton(m.passwordSkip, block: true, variant: BtnVariant.ghost, onTap: () => Navigator.pop(context)),
        ),
      ],
    );
  }
}
