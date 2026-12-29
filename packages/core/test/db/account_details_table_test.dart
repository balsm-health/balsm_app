import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

// Invented values only.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> add(String user, {String? first, String? bio}) => db.customStatement(
        'INSERT INTO account_details (user_id, first_name, bio, updated_at) VALUES (?, ?, ?, 1)',
        [user, first, bio],
      );

  Future<List<Map<String, Object?>>> rows() async =>
      (await db.customSelect('SELECT user_id, first_name, bio FROM account_details ORDER BY user_id').get())
          .map((r) => r.data)
          .toList();

  test('going online moves the row with its account', () async {
    await add('off', first: 'First');
    await rekeyOwner(db, from: 'off', to: 'srv', dropOutbox: false);
    expect(await rows(), [
      {'user_id': 'srv', 'first_name': 'First', 'bio': null},
    ]);
  });

  test('merging into an account with its own row fills only what that row left empty', () async {
    await add('off', first: 'First', bio: 'Older');
    await add('srv', first: '', bio: 'Newer');
    await mergeOwner(db, from: 'off', to: 'srv');
    expect(await rows(), [
      {'user_id': 'srv', 'first_name': 'First', 'bio': 'Newer'},
    ]);
  });

  test("someone else's details never become the account's own", () async {
    await add('off', first: 'First');
    await adoptOwnerAsDependent(db, from: 'off', to: 'srv', displayName: 'Name');
    expect(await rows(), isEmpty);
  });

  test('removing the account removes its details', () async {
    await add('off', first: 'First');
    await discardOwner(db, owner: 'off');
    expect(await rows(), isEmpty);
  });
}
