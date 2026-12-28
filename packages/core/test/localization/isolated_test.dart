import 'package:core/core.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// An amount and a time are never torn apart by the direction of the line
/// around them. Invented amounts only.
void main() {
  /// [pieces] of [line] from left to right, as it is drawn.
  List<String> drawn(String line, List<String> pieces, TextDirection direction) {
    final painter = TextPainter(text: TextSpan(text: line), textDirection: direction)..layout();
    double leftOf(String piece) {
      final start = line.indexOf(piece);
      return painter
          .getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + piece.length))
          .map((b) => b.left)
          .reduce((a, b) => a < b ? a : b);
    }

    final order = [...pieces]..sort((a, b) => leftOf(a).compareTo(leftOf(b)));
    painter.dispose();
    return order;
  }

  String join(List<String> parts, TextDirection direction) => parts.map((p) => isolated(p, direction)).join(' · ');

  for (final (amount, pieces, direction, order) in const [
    ('5 mg', ['5', 'mg', '08:00'], TextDirection.rtl, ['08:00', '5', 'mg']),
    ('2.5 ml', ['2.5', 'ml', '08:00'], TextDirection.rtl, ['08:00', '2.5', 'ml']),
    ('500 مجم', ['500', 'مجم', '08:00'], TextDirection.rtl, ['08:00', 'مجم', '500']),
    ('5 mg', ['5', 'mg', '08:00'], TextDirection.ltr, ['5', 'mg', '08:00']),
    ('500 مجم', ['500', 'مجم', '08:00'], TextDirection.ltr, ['مجم', '500', '08:00']),
  ]) {
    test('$amount and a time in a line read ${direction.name}', () {
      expect(drawn(join([amount, '08:00'], direction), pieces, direction), order);
    });
  }

  test('a percentage after an Arabic word keeps its sign behind it', () {
    expect(drawn('الأكسجين ${isolated('98%', TextDirection.rtl)}', ['98', '%'], TextDirection.rtl), ['98', '%']);
  });

  test('an English line is left as it is', () => expect(isolated('5 mg', TextDirection.ltr), '5 mg'));
  test('nothing stays nothing', () => expect(isolated('', TextDirection.rtl), ''));

  test('each part of a line of several is kept', () {
    expect(isolatedParts('5 mg · 2×', TextDirection.rtl), '\u20685 mg\u2069 · \u20682×\u2069');
  });

  for (final (unit, direction) in [
    ('mg/dL', TextDirection.ltr),
    (null, TextDirection.ltr),
    ('كجم', null),
  ]) {
    test('a reading in $unit runs ${direction?.name ?? 'as the text around it'}', () => expect(readingDirection(unit), direction));
  }
}
