import 'package:core/src/own_sync/clock/sync_stamp.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final noon = DateTime.utc(2020, 6, 1, 12);
  final later = noon.add(const Duration(hours: 1));

  group('order', () {
    test('a later edit sorts after an earlier one', () {
      expect(SyncStamp.next(later, 'a') > SyncStamp.next(noon, 'b'), isTrue);
    });

    test('an edit that has seen another sorts after it, though its clock is behind', () {
      final seen = SyncStamp.next(later, 'a');
      expect(SyncStamp.next(noon, 'b', after: [seen]) > seen, isTrue);
    });

    test('two edits of the same moment have one order', () {
      final a = SyncStamp.next(noon, 'a');
      final b = SyncStamp.next(noon, 'b');
      expect([a > b, b > a], [false, true]);
    });

    test('an edit beats a starting version of the same moment', () {
      final start = SyncStamp.starting(noon.millisecondsSinceEpoch, isEmpty: true, valueHash: 'ff');
      expect(SyncStamp.next(noon, 'a') > start, isTrue);
    });

    test('a filled starting version beats an empty one of the same date', () {
      const empty = SyncStamp.starting(5, isEmpty: true, valueHash: 'ff');
      const filled = SyncStamp.starting(5, isEmpty: false, valueHash: '00');
      expect(filled > empty, isTrue);
    });

    test('the same starting value gets the same stamp on every phone', () {
      expect(
        const SyncStamp.starting(5, isEmpty: false, valueHash: 'ab'),
        const SyncStamp.starting(5, isEmpty: false, valueHash: 'ab'),
      );
    });
  });

  group('a stamp from the future', () {
    test('is taken down to the time of its upload', () {
      final wild = SyncStamp.next(DateTime.utc(2030), 'a');
      expect(wild.clampedTo(noon).time, noon);
    });

    test('loses to an edit made after that upload', () {
      final wild = SyncStamp.next(DateTime.utc(2030), 'a').clampedTo(noon);
      expect(SyncStamp.next(later, 'b') > wild, isTrue);
    });

    test('an honest stamp is left alone', () {
      final honest = SyncStamp.next(noon, 'a');
      expect(honest.clampedTo(later), honest);
    });
  });

  group('text form', () {
    test('reads back the same', () {
      const stamp = SyncStamp(1590000000000, 3, 'abcd');
      expect(SyncStamp.parse(stamp.encode()), stamp);
    });

    test('reads a starting version back the same', () {
      const stamp = SyncStamp.starting(7, isEmpty: false, valueHash: 'abcd');
      expect(SyncStamp.parse(stamp.encode()).isStarting, isTrue);
    });

    ['', '5', '5.1', 'x.1.a', '-5.1.a', '5.-1.a', '5.1.'].forEach(_refuses);
  });

  group('correction', () {
    test('a phone two hours behind is moved forward', () {
      expect(ClockCorrection.between(phone: noon, cloud: noon.add(const Duration(hours: 2))).apply(noon).hour, 14);
    });

    test('a phone two hours ahead is moved back', () {
      expect(ClockCorrection.between(phone: noon, cloud: noon.subtract(const Duration(hours: 2))).apply(noon).hour, 10);
    });

    test('a phone a little off is corrected too', () {
      expect(ClockCorrection.between(phone: noon, cloud: noon.add(const Duration(minutes: 4))).apply(noon).minute, 4);
    });
  });

  test('phone ids are random', () {
    expect(SyncStamp.newPhoneId(), isNot(SyncStamp.newPhoneId()));
  });
}

void _refuses(String text) => test('refuses "$text"', () => expect(() => SyncStamp.parse(text), throwsFormatException));
