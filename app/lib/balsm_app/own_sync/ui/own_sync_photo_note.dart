import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';

/// Where a check-in's photo is, while photos do not sync yet.
class OwnSyncPhotoNote extends StatelessWidget {
  const OwnSyncPhotoNote({required this.s, required this.text, super.key});
  final PatientAppState s;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = ContrastPalette.of(context).textSecondary;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(LucideIcons.image, size: 16, color: color)),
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
