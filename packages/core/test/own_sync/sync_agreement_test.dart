import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Who agreed to syncing is kept with its date, per account.
void main() {
  late AppDatabase db;
  final first = DateTime.utc(2020, 6, 1, 12);
  var now = first;
  OwnSyncEngine engine(String user) => OwnSyncEngine(db: db, userId: user, allowed: () => true, now: () => now);
  setUp(() {
    now = first;
    db = AppDatabase(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  test('nobody has agreed at first', () async => expect(await engine('u').agreements(), isEmpty));

  test('the time is kept', () async {
    await engine('u').agree('p');
    expect(await engine('u').agreements(), {'p': first});
  });

  test('agreeing again keeps the first time', () async {
    await engine('u').agree('p');
    now = first.add(const Duration(days: 1));
    await engine('u').agree('p');
    expect(await engine('u').agreements(), {'p': first});
  });

  test('another account has not agreed', () async {
    await engine('u').agree('p');
    expect(await engine('other').agreements(), isEmpty);
  });

  test('it moves with the account, also over one that agreed before', () async {
    await engine('offline').agree('self');
    await engine('online').agree('self');
    await rekeyOwner(db, from: 'offline', to: 'online', dropOutbox: true);
    expect((await engine('online').agreements()).keys, ['self']);
  });
}
