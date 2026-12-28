import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../own_sync_files.dart';

extension FileStandingWords on FileStanding {
  String words(PatientAppState s) {
    final t = s.strings.own_sync;
    return switch (this) {
      FileStanding.uploading => t.file_uploading,
      FileStanding.tooLarge => t.file_large,
      FileStanding.notHereYet => t.file_away,
      FileStanding.damaged => t.file_damaged,
      FileStanding.tooLargeElsewhere => t.file_large_there,
    };
  }

  IconData get icon => switch (this) {
        FileStanding.uploading => LucideIcons.cloudUpload,
        FileStanding.tooLarge => LucideIcons.cloudOff,
        FileStanding.notHereYet => LucideIcons.cloudDownload,
        FileStanding.damaged => LucideIcons.circleAlert,
        FileStanding.tooLargeElsewhere => LucideIcons.smartphone,
      };
}

/// Says where files of a record are: still uploading, not on this phone yet,
/// damaged, or too large to sync. Each thing is said once; nothing when there
/// is nothing to say.
class OwnSyncFileNote extends ConsumerWidget {
  const OwnSyncFileNote({required this.s, required this.paths, super.key});
  final PatientAppState s;
  final Iterable<String> paths;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final standings = paths.map((p) => ref.watch(fileStandingProvider(p)).value).nonNulls.toSet();
    if (standings.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: standings.map((f) => OwnSyncNote(s: s, icon: f.icon, text: f.words(s))).toList(),
    );
  }
}

/// A line under a file: an icon and words.
class OwnSyncNote extends StatelessWidget {
  const OwnSyncNote({required this.s, required this.text, super.key, this.icon = LucideIcons.image});
  final PatientAppState s;
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final color = ContrastPalette.of(context).textSecondary;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 16, color: color)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Typo.meta(ar: s.rtl).copyWith(fontSize: FontSizes.meta, color: color, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
