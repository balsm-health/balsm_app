import 'package:core/core.dart';
import 'package:core/src/own_sync/clock/sync_stamp.dart';
import 'package:core/src/own_sync/engine/sync_accounts.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the patient answers between runs is never stamped ahead of the
/// cloud's time.
void main() {
  final cloud = DateTime.utc(2026, 5, 3, 9);
  late AppDatabase db;
  late SyncAccounts accounts;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    accounts = SyncAccounts(db, 'user');
    await db.customStatement("INSERT INTO own_sync_account (user_id) VALUES ('user')");
  });
  tearDown(() => db.close());

  Future<void> measure(Duration ahead) =>
      accounts.keepClock(ClockCorrection.between(phone: cloud.add(ahead), cloud: cloud));

  for (final seconds in [1, 20, 30, 31, 3600]) {
    test('a phone $seconds s fast is corrected', () async {
      final ahead = Duration(seconds: seconds);
      await measure(ahead);
      expect((await accounts.cloudTime(cloud.add(ahead))).isAfter(cloud), isFalse);
    });
  }

  test('also one that got a little faster', () async {
    await measure(const Duration(seconds: 100));
    await measure(const Duration(seconds: 120));
    expect(await accounts.cloudTime(cloud.add(const Duration(seconds: 120))), cloud);
  });

  test('a slightly slow clock is not worth a write', () async {
    await measure(const Duration(seconds: -20));
    final slow = cloud.subtract(const Duration(seconds: 20));
    expect(await accounts.cloudTime(slow), slow);
  });
}
