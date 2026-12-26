import 'package:app/balsm_app/backup/backup_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 26, 12);

  group('nextIosRun', () {
    test('the first request is a day away', () {
      expect(nextIosRun(null, now), DateTime(2026, 12, 27, 12));
    });

    test('opening the app again keeps the time already asked for', () {
      final asked = DateTime(2026, 12, 26, 20);
      expect(nextIosRun(asked, now), asked);
    });

    test('a time that has passed stays due', () {
      final asked = DateTime(2026, 12, 25, 20);
      expect(nextIosRun(asked, now), asked);
    });

    test('a time further than a day away is dropped', () {
      expect(nextIosRun(DateTime(2027), now), DateTime(2026, 12, 27, 12));
    });
  });

  group('backgroundRunNeeded', () {
    bool needed({bool owed = false, Duration? age, Duration? changedAgo}) => backgroundRunNeeded(
          owed: owed,
          last: age == null ? null : now.subtract(age),
          changedAt: changedAgo == null ? null : now.subtract(changedAgo),
          now: now,
        );

    test('never backed up: runs', () => expect(needed(), isTrue));

    test('owed: runs even after a recent backup', () {
      expect(needed(owed: true, age: const Duration(hours: 1), changedAgo: const Duration(hours: 2)), isTrue);
    });

    test('a recent backup: skipped', () {
      expect(needed(age: const Duration(hours: 1), changedAgo: Duration.zero), isFalse);
    });

    test('nothing written since the last backup: skipped', () {
      expect(needed(age: const Duration(days: 1), changedAgo: const Duration(days: 2)), isFalse);
    });

    test('something written since: runs', () {
      expect(needed(age: const Duration(days: 1), changedAgo: const Duration(hours: 1)), isTrue);
    });

    test('unchanged for three days: runs, so the backup never looks old', () {
      expect(needed(age: const Duration(days: 3), changedAgo: const Duration(days: 4)), isTrue);
    });
  });
}
