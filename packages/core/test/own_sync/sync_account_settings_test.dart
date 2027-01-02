import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Language and country go with the account. Invented data only.
void main() {
  late SimWorld world;
  late SimPhone a;
  late SimPhone b;

  Future<void> say(SimPhone phone, String lang, int at) => phone.write(
        'INSERT INTO account_settings (user_id, lang, updated_at) VALUES (?, ?, ?) '
        'ON CONFLICT (user_id) DO UPDATE SET lang = excluded.lang, updated_at = excluded.updated_at',
        [phone.user, lang, at],
      );
  Future<List<Object?>> lang(SimPhone phone) =>
      phone.values("SELECT lang FROM account_settings WHERE user_id = '${phone.user}'");
  Future<void> syncAll(List<SimPhone> phones) => Future.forEach(phones, (p) => p.sync(world.drive));

  setUp(() async {
    world = SimWorld();
    a = await world.phone('a');
    b = await world.phone('b');
    // 'a' chose its language; 'b' only ever had what it started with.
    await say(a, 'ar', a.now.millisecondsSinceEpoch);
    await say(b, 'en', 0);
    await a.start(world.drive);
    await a.sync(world.drive);
    await b.join(world.drive);
    await syncAll([b, a, b]);
  });
  tearDown(() => world.close());

  test('a language that was chosen beats one that was not', () async => expect(await lang(b), ['ar']));

  test('the one who chose keeps it', () async => expect(await lang(a), ['ar']));

  test('nobody is asked', () async => expect(await b.engine.reviews(), isEmpty));

  test('a later change arrives', () async {
    await say(b, 'en', b.now.millisecondsSinceEpoch);
    await syncAll([b, a]);
    expect(await lang(a), ['en']);
  });
}
