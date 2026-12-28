import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// A [title] with a text that changes while the patient chooses. There is room
/// for the longest of [others] from the start, so nothing around it moves when
/// it does; both stand in the middle of that room.
class OwnSyncSteadyText extends StatelessWidget {
  const OwnSyncSteadyText(
    this.text, {
    required this.title,
    required this.titleStyle,
    required this.style,
    super.key,
    this.others = const [],
    this.isWarning = false,
  });
  final String title;
  final TextStyle titleStyle;
  final String text;
  final TextStyle style;

  /// What else may stand here in its place.
  final Iterable<String> others;

  /// Bold, with a warning sign before it.
  final bool isWarning;

  static const double _signSize = 13;
  static const double _gap = 5;
  TextStyle get _bold => style.copyWith(fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final sign = MediaQuery.textScalerOf(context).scale(_signSize);
    final shown = isWarning
        ? Row(
            children: [
              ExcludeSemantics(child: Icon(LucideIcons.triangleAlert, size: sign, color: style.color)),
              const SizedBox(width: _gap),
              Expanded(child: Text(text, style: _bold)),
            ],
          )
        : Text(text, style: style);
    final both = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(title, style: titleStyle), shown],
    );
    if (others.isEmpty) return both;
    return LayoutBuilder(
      builder: (context, box) {
        final longest = others.map((o) => _heightOf(context, o, _bold, box.maxWidth - sign - _gap)).reduce(math.max);
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: _heightOf(context, title, titleStyle, box.maxWidth) + longest),
          child: both,
        );
      },
    );
  }

  double _heightOf(BuildContext context, String text, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }
}
