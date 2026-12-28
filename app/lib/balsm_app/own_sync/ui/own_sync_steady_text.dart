import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// A text that changes while the patient chooses. There is room for the longest
/// of [others] from the start, so nothing around it moves when it does.
class OwnSyncSteadyText extends StatelessWidget {
  const OwnSyncSteadyText(this.text, {required this.style, super.key, this.others = const [], this.isWarning = false});
  final String text;
  final TextStyle style;

  /// What else may stand here in its place.
  final Iterable<String> others;

  /// Bold, with a warning sign before it.
  final bool isWarning;

  static const double _signSize = 13;
  static const double _signRoom = _signSize + 5;
  TextStyle get _bold => style.copyWith(fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final shown = isWarning
        ? Row(
            children: [
              ExcludeSemantics(child: Icon(LucideIcons.triangleAlert, size: _signSize, color: style.color)),
              const SizedBox(width: _signRoom - _signSize),
              Expanded(child: Text(text, style: _bold)),
            ],
          )
        : Text(text, style: style);
    if (others.isEmpty) return shown;
    return LayoutBuilder(
      builder: (context, box) => ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: others.map((o) => _heightOf(context, o, box.maxWidth - _signRoom)).reduce(math.max),
        ),
        child: shown,
      ),
    );
  }

  double _heightOf(BuildContext context, String other, double width) {
    final painter = TextPainter(
      text: TextSpan(text: other, style: DefaultTextStyle.of(context).style.merge(_bold)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }
}
