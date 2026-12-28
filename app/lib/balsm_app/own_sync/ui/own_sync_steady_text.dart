import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A text that changes while the patient chooses. There is room for the longest
/// of [others] from the start, so nothing around it moves when it does.
class OwnSyncSteadyText extends StatelessWidget {
  const OwnSyncSteadyText(this.text, {required this.style, super.key, this.others = const [], this.alignment});
  final String text;
  final TextStyle style;

  /// What else may stand here in its place.
  final Iterable<String> others;

  /// Where a shorter text stands in that room; at its top by default.
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    final shown = Text(text, style: style);
    if (others.isEmpty) return shown;
    return LayoutBuilder(
      builder: (context, box) => Container(
        alignment: alignment,
        constraints: BoxConstraints(minHeight: others.map((o) => _heightOf(context, o, box.maxWidth)).reduce(math.max)),
        child: shown,
      ),
    );
  }

  double _heightOf(BuildContext context, String other, double width) {
    final painter = TextPainter(
      text: TextSpan(text: other, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }
}
