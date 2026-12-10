import 'package:core/core.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// PButton and AuthInput under enlarged system text: a label or hint that no
/// longer fits wraps instead of being cut off with "…"; at the default size
/// both keep their designed one-line, fixed-height look.
void main() {
  const label = 'Link to my current account instead of making a new one';

  Widget host(double scale, Widget child) => MediaQuery(
        data: MediaQueryData(size: const Size(320, 568), textScaler: TextScaler.linear(scale)),
        child: MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 280, child: child)))),
      );

  List<RenderParagraph> cut(WidgetTester tester) =>
      tester.renderObjectList<RenderParagraph>(find.byType(RichText)).where((p) => p.didExceedMaxLines).toList();

  testWidgets('PButton: one line and 52 tall at 1×', (tester) async {
    await tester.pumpWidget(host(1, PButton(label, block: true, onTap: () {})));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Pressable)).height, 52);
    expect(cut(tester), isNotEmpty, reason: 'the designed ellipsis at the default size');
  });

  testWidgets('PButton: wraps and grows at 2×, nothing cut off', (tester) async {
    await tester.pumpWidget(host(2, PButton(label, block: true, onTap: () {})));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Pressable)).height, greaterThan(52));
    expect(cut(tester), isEmpty);
  });

  testWidgets('AuthInput: the hint wraps at 2×', (tester) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(host(2, AuthInput(controller: ctrl, hint: 'you@example.com', accent: Accent.violet)));
    expect(tester.takeException(), isNull);
    expect(cut(tester), isEmpty);
  });
}
