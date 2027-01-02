import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import 'own_sync_file_note.dart';

/// In place of a document that is not on this phone: why, in words. Never an
/// empty page, and nothing to tap.
class OwnSyncAwayFile extends StatelessWidget {
  const OwnSyncAwayFile({required this.s, required this.standing, super.key, this.of, this.height = 120});
  final PatientAppState s;
  final FileStanding standing;

  /// "Photo attachment, from Lab report": which file it is, for a screen
  /// reader.
  final String? of;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final words = standing.words(s);
    return Semantics(
      container: true,
      label: [if (of case final of?) of, words].join('. '),
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 16),
        decoration: BoxDecoration(
          color: AppColors.cream100,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: palette.boxBorder,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(standing.icon, size: 26, color: palette.textSecondary),
            const SizedBox(height: 8),
            Text(
              words,
              textAlign: TextAlign.center,
              style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}
