import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';

/// A small button that is only words ("All data", "Sync all"): drawn small,
/// with room to tap around it.
class OwnSyncTextButton extends StatelessWidget {
  const OwnSyncTextButton({
    required this.s,
    required this.id,
    required this.label,
    required this.icon,
    required this.onTap,
    super.key,
    this.fontSize = FontSizes.meta,
    this.iconSize = 13,
  });

  final PatientAppState s;
  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final double fontSize;
  final double iconSize;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: id,
        container: true,
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: BalsmWindow.touchTarget,
              minHeight: BalsmWindow.touchTarget,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: iconSize, color: s.accent.d),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    style: Typo.meta(ar: s.rtl)
                        .copyWith(fontSize: fontSize, fontWeight: FontWeight.w700, color: s.accent.d),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
