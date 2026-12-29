import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// Only an account that is kept on the patient's phones alone syncs its
/// details. Invented data only.
void main() {
  late MemorySyncStore cloud;
  setUp(() => cloud = MemorySyncStore(now: () => DateTime.utc(2026, 5, 3, 9)));

  Future<List<String?>> namesOnSecondPhone(AccountMode first, AccountMode second) async {
    final a = await SyncPhone.create(cloud);
    final b = await SyncPhone.create(cloud, name: 'b');
    await a.tokens.writeToken(kAccountModeKey, first.name);
    await b.tokens.writeToken(kAccountModeKey, second.name);
    await a.sql("INSERT INTO account_details (user_id, first_name, updated_at) VALUES ('user', 'Test', 1)");
    await a.addProvider('x');
    await a.turnOn();
    await a.controller.choose({drive: true}, [SyncKind.medical]);
    await b.joinWith();
    final rows = await b.db.customSelect('SELECT first_name FROM account_details').get();
    return rows.map((r) => r.readNullable<String>('first_name')).toList();
  }

  test('a device-only account gets them', () async {
    expect(await namesOnSecondPhone(AccountMode.deviceOnly, AccountMode.deviceOnly), ['Test']);
  });

  test('an online account sends none', () async {
    expect(await namesOnSecondPhone(AccountMode.online, AccountMode.deviceOnly), isEmpty);
  });

  test('an online account is given none', () async {
    expect(await namesOnSecondPhone(AccountMode.deviceOnly, AccountMode.online), isEmpty);
  });
}
