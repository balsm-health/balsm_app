import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// "Forms have visible labels (never placeholder-only)": the text field's own
/// node carries [label] — "Email address, edit box", still named once typed
/// in — and no other node on screen reads it a second time (the drawn label
/// is excluded, a hint used as the name is not spoken twice).
void expectNamedField(WidgetTester tester, Finder field, String label) {
  final node = tester.getSemantics(field);
  expect(node.flagsCollection.isTextField, isTrue);
  expect(node.label, contains(label));
  List<SemanticsNode> under(SemanticsNode n) {
    final kids = <SemanticsNode>[];
    n.visitChildren((c) {
      kids.add(c);
      return true;
    });
    return [n, ...kids.expand(under)];
  }

  SemanticsNode rootOf(SemanticsNode n) => n.parent == null ? n : rootOf(n.parent!);
  final root = rootOf(node);
  final named = under(root).where((n) => n.label.contains(label) && !n.isInvisible);
  expect(named.length, 1, reason: 'the drawn label must not be a second node: ${named.map((n) => n.label).toList()}');
  expect(node.label.split('\n').where((part) => part == label).length, 1, reason: 'the name is read once');
}
