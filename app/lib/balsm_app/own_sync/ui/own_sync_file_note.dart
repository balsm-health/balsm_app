import 'package:collection/collection.dart';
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
      FileStanding.tooLarge => t.file_large(kSyncFileLimitMb),
      FileStanding.setAside => t.file_rest,
      FileStanding.setAsideThere => t.file_rest_there,
      FileStanding.notHere => t.file_not_here,
      FileStanding.nowhere => t.file_nowhere,
      FileStanding.notHereYet => t.file_away,
      FileStanding.damaged => t.file_damaged,
      FileStanding.tooLargeElsewhere => t.file_large_there(kSyncFileLimitMb),
    };
  }

  IconData get icon => switch (this) {
        FileStanding.uploading => LucideIcons.cloudUpload,
        FileStanding.tooLarge || FileStanding.nowhere => LucideIcons.cloudOff,
        FileStanding.setAside || FileStanding.setAsideThere => LucideIcons.clock,
        FileStanding.notHere => LucideIcons.fileX,
        FileStanding.notHereYet => LucideIcons.cloudDownload,
        FileStanding.damaged => LucideIcons.circleAlert,
        FileStanding.tooLargeElsewhere => LucideIcons.smartphone,
      };
}

/// Says where files of a record are: still uploading, not on this phone yet,
/// damaged, or too large to sync. Each thing is said once, of several files
/// with which of them it is; nothing when there is nothing to say.
class OwnSyncFileNote extends ConsumerWidget {
  const OwnSyncFileNote({required this.s, required this.paths, super.key});
  final PatientAppState s;
  final Iterable<String> paths;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final numbers = paths
        .mapIndexed((i, p) => (standing: ref.watch(fileStandingProvider(p)).value, number: i + 1))
        .where((f) => f.standing != null)
        .groupListsBy((f) => f.standing!);
    if (numbers.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: numbers.entries
          .map((e) => OwnSyncNote(s: s, icon: e.key.icon, text: _words(e.key, e.value.map((f) => f.number))))
          .toList(),
    );
  }

  String _words(FileStanding standing, Iterable<int> numbers) {
    final t = s.strings.own_sync;
    final total = paths.length;
    if (total == 1) return standing.words(s);
    if (standing == FileStanding.notHereYet) return t.file_away_n(numbers.length, numbers.join(t.comma), total);
    return t.file_which(numbers.length, numbers.join(t.comma), total, standing.words(s));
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
