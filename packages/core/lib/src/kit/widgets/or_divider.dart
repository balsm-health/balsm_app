import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// auth.jsx `OrDivider`: the label between two ink-200 hairlines. Hidden from
/// screen readers, as in the design — the buttons and fields say it all.
class OrDivider extends StatelessWidget {
  const OrDivider({required this.label, super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final ar = Directionality.maybeOf(context) == TextDirection.rtl;
    return ExcludeSemantics(
      child: Row(
        children: [
          const Expanded(child: ColoredBox(color: AppColors.ink200, child: SizedBox(height: 1))),
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
            child: Text(label, style: Typo.meta(ar: ar)),
          ),
          const Expanded(child: ColoredBox(color: AppColors.ink200, child: SizedBox(height: 1))),
        ],
      ),
    );
  }
}
