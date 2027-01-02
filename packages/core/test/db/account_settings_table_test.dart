import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

// Invented values only.
void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customStatement("INSERT INTO account_settings (user_id, lang, updated_at) VALUES ('off', 'ar', 1)");
  });
  tearDown(() => db.close());

  Future<List<Map<String, Object?>>> rows() async =>
      (await db.customSelect('SELECT user_id, lang FROM account_settings').get()).map((r) => r.data).toList();

  test('going online moves the settings with their account', () async {
    await rekeyOwner(db, from: 'off', to: 'srv', dropOutbox: false);
    expect(await rows(), [
      {'user_id': 'srv', 'lang': 'ar'},
    ]);
  });

  test("merging keeps the other account's own", () async {
    await db.customStatement("INSERT INTO account_settings (user_id, lang, updated_at) VALUES ('srv', 'en', 1)");
    await mergeOwner(db, from: 'off', to: 'srv');
    expect(await rows(), [
      {'user_id': 'srv', 'lang': 'en'},
    ]);
  });

  test("someone else's never become the account's own", () async {
    await adoptOwnerAsDependent(db, from: 'off', to: 'srv', displayName: 'Name');
    expect(await rows(), isEmpty);
  });

  test('removing the account removes them', () async {
    await discardOwner(db, owner: 'off');
    expect(await rows(), isEmpty);
  });
}
