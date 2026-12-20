import 'package:flutter_test/flutter_test.dart';
import 'package:self_report/self_report.dart';

/// The reason a vital cannot be saved, so the screen can say it in words instead
/// of leaving Continue disabled without a word.
void main() {
  group('rangeIssue', () {
    test('nothing typed is not an error', () {
      expect(VitalLimits.rangeIssue(null, 60, 260), isNull);
    });

    for (final (value, expected) in [
      (59, VitalIssue.tooLow),
      (0, VitalIssue.tooLow),
      (-5, VitalIssue.tooLow),
      (60, null),
      (260, null),
      (261, VitalIssue.tooHigh),
      (9999, VitalIssue.tooHigh),
    ]) {
      test('systolic $value → $expected', () {
        expect(VitalLimits.rangeIssue(value, VitalLimits.systolicMin, VitalLimits.systolicMax), expected);
      });
    }

    for (final (value, expected) in [
      (0.4, VitalIssue.tooLow),
      (0.5, null),
      (500.0, null),
      (500.1, VitalIssue.tooHigh),
    ]) {
      test('weight $value kg → $expected', () {
        expect(VitalLimits.rangeIssue(value, VitalLimits.weightKgMin, VitalLimits.weightKgMax), expected);
      });
    }
  });

  group('bloodPressureIssue', () {
    for (final (sys, dia, expected) in <(int?, int?, (BpField, VitalIssue)?)>[
      (null, null, null),
      (120, null, null),
      (null, 80, null),
      (120, 80, null),
      (60, 30, null),
      (260, 160, null),
      (59, 80, (BpField.systolic, VitalIssue.tooLow)),
      (261, 80, (BpField.systolic, VitalIssue.tooHigh)),
      (120, 29, (BpField.diastolic, VitalIssue.tooLow)),
      (120, 161, (BpField.diastolic, VitalIssue.tooHigh)),
      // Both out of range: systolic is reported first, the box the user typed first.
      (261, 161, (BpField.systolic, VitalIssue.tooHigh)),
      // A swapped entry is in range on both numbers but still cannot be saved.
      (80, 120, (BpField.systolic, VitalIssue.systolicNotAboveDiastolic)),
      (100, 100, (BpField.systolic, VitalIssue.systolicNotAboveDiastolic)),
    ]) {
      test('$sys/$dia → $expected', () {
        expect(VitalLimits.bloodPressureIssue(sys, dia), expected);
      });
    }

    test('no issue exactly when bloodPressureOk, for every pair a keypad can type', () {
      final pairs = [
        for (var s = 0; s <= 999; s += 7)
          for (var d = 0; d <= 999; d += 11) (s, d),
      ];
      for (final (s, d) in pairs) {
        expect(
          VitalLimits.bloodPressureIssue(s, d) == null,
          VitalLimits.bloodPressureOk(s, d),
          reason: '$s/$d',
        );
      }
    });
  });

  group('canStillBecomeValid', () {
    for (final (typed, expected) in [
      ('', true),
      ('6', true),
      ('5', false),
      ('26', true),
      ('260', true),
      ('261', false),
      ('7', true),
      ('9', true),
      ('0', false),
    ]) {
      test('systolic "$typed" → $expected', () {
        expect(VitalLimits.canStillBecomeValid(typed, VitalLimits.systolicMin, VitalLimits.systolicMax), expected);
      });
    }
  });
}
