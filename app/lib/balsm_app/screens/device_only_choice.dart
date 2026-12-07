import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../widgets/backup_step.dart';

/// "Use on this device only", first step: Start fresh (today's device-only
/// setup, `deviceOnly.startFresh`) or Restore from backup
/// (`deviceOnly.restore`), which looks in iCloud or Google Drive and makes
/// the restored account this phone's device-only account. Shown only when a
/// restore can be offered (see `restoreOfferFor`).
class DeviceOnlyChoicePage extends StatelessWidget {
  const DeviceOnlyChoicePage({
    required this.s,
    required this.onFresh,
    required this.onRestore,
    required this.onBack,
    super.key,
  });

  final PatientAppState s;
  final VoidCallback onFresh;
  final VoidCallback onRestore;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return BackupStep(
      s: s,
      onBack: onBack,
      foot: [
        BackupStepButton(s: s, id: 'deviceOnly.startFresh', label: r.device_fresh, onTap: onFresh),
        BackupStepButton(
          s: s,
          id: 'deviceOnly.restore',
          label: r.entry_restore,
          icon: LucideIcons.cloudDownload,
          variant: BtnVariant.secondary,
          onTap: onRestore,
        ),
      ],
      children: [
        const BackupHero(icon: LucideIcons.smartphone),
        BackupStepHeading(s: s, title: r.device_title, body: r.device_body),
      ],
    );
  }
}
