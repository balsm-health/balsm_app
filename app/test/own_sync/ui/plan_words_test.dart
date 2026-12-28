import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_plan_words.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sync_reviews.dart';

/// A medicine's plan in words, for the question which of two is right: all of
/// it, in one order, and never a guess. Invented plans only.
void main() {
  const weekdays = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  final s = PatientAppState()..lang = LanguageCode.en;
  final now = DateTime(2026, 6);
  List<String> words(Map<String, Object?> but) => s.planWords(planOf(but), weekdays: weekdays, now: now);

  test('a plan has its name, amount, times, first and last day', () {
    expect(words(const {}), [
      'Inventol · 5 mg',
      'Every day at 08:00, 20:00',
      'First day: May 3, 2026',
      'No end date',
    ]);
  });

  group('when to take it:', () {
    for (final (type, config, said) in const [
      ('daily', '{"times":["20:00","08:00"]}', 'Every day at 08:00, 20:00'),
      ('weekly', '{"times":["09:00"],"days":[4,1]}', 'Monday, Thursday at 09:00'),
      ('custom', '{"times":["09:00"],"days":[7]}', 'Sunday at 09:00'),
      ('once', '{"times":["20:00"]}', 'Once, at 20:00'),
      ('everyHours', '{"times":["06:00"],"interval":8}', 'Every 8 hours from 06:00'),
      ('everyDays', '{"times":["08:00"],"interval":3}', 'Every 3 days at 08:00'),
      ('inANewerApp', '{"times":["08:00"]}', 'inANewerApp · {"times":["08:00"]}'),
      ('daily', 'not readable', 'daily · not readable'),
    ]) {
      test(said, () => expect(words({'schedule_type': type, 'schedule_config': config})[1], said));
    }
  });

  for (final (end, said) in const [
    ('2026-06-11T00:00:00.000', 'Last day: Jun 10, 2026'),
    ('2026-05-11T00:00:00.000', 'Stopped. Last day: May 10, 2026'),
    ('2026-05-05T10:00:00.000', 'Stopped. Last day: May 5, 2026'),
  ]) {
    test('an end at $end: $said', () => expect(words({'end_date': end}).last, said));
  }

  test('no amount is said', () => expect(words({'dose_amount': null}).first, 'Inventol · No amount'));

  test("the patient's own words come with it", () {
    expect(
      words({'schedule_config': '{"times":["08:00"],"frequency_note":"Invented words"}'}),
      contains('«Invented words»'),
    );
  });

  test('a controlled medicine is said', () => expect(words({'is_controlled': 1}).last, 'Controlled medicine'));

  group('what differs:', () {
    for (final (but, said) in const [
      ({'name': 'Inventol B'}, 'name'),
      ({'dose_amount': '10 mg'}, 'amount'),
      ({'schedule_config': '{"times":["08:00"]}'}, 'times'),
      ({'end_date': '2026-06-11'}, 'dates'),
      ({'is_controlled': 1}, 'controlled medicine'),
      ({'dose_amount': '10 mg', 'start_date': '2026-05-04'}, 'amount, dates'),
      (<String, Object?>{}, 'nothing Balsm can show'),
    ]) {
      test(said, () => expect(s.planDifferences([planOf(), planOf(but)]), said));
    }
  });
}
