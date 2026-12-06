import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Grows [child]'s touch target to [BalsmWindow.touchTarget] without resizing [child].
class MinTapTarget extends StatelessWidget {
  const MinTapTarget({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minWidth: BalsmWindow.touchTarget, minHeight: BalsmWindow.touchTarget),
        // No size factors: those make Center shrink-wrap the child, which
        // hands back the very size the minimum was meant to raise.
        child: Center(child: child),
      );
}
