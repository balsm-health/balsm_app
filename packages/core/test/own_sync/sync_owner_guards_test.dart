import 'package:core/core.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Moving, merging or removing an account's rows is never a deletion or an
/// edit by the patient, so sync must not hear of it as one.
void main() {
  late AppDatabase db;

  Future<void> sql(String statement) => db.customStatement(statement);
  Future<List<Object?>> values(String query) async =>
      (await db.customSelect(query).get()).map((r) => r.data.values.first).toList();
  Future<void> person(String user) async {
    await sql("INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('p-$user', '$user', 1, '1')");
    await sql(
      'INSERT INTO allergy (id, health_profile_id, name, severity, created_at) '
      "VALUES ('a-$user', 'p-$user', 'Invented', 'mild', '2020-01-01')",
    );
  }

  Future<void> syncs(String user) async {
    await sql("INSERT INTO own_sync_account (user_id, full_scan) VALUES ('$user', 0)");
    await sql("INSERT INTO own_sync_cloud (user_id, cloud, set_id, policy) VALUES ('$user', 'drive', 's-$user', '{}')");
    await sql(
      'INSERT INTO own_sync_version (user_id, kind, entity, item_id, profile, bucket, state, rev) '
      "VALUES ('$user', 'medical', 'allergy', 'a-$user', 'self', 1, '{}', 1)",
    );
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await person('from');
    await person('to');
  });
  tearDown(() => db.close());

  final moves = <String, Future<void> Function()>{
    'going online': () => rekeyOwner(db, from: 'from', to: 'new', dropOutbox: false),
    'merging into an account': () => mergeOwner(db, from: 'from', to: 'to'),
    'adding as a family profile': () => adoptOwnerAsDependent(db, from: 'from', to: 'to', displayName: 'Invented'),
    'removing the account': () => discardOwner(db, owner: 'from'),
  };
  moves.entries.map((e) => (e.key, e.value)).forEach((move) {
    final (name, run) = move;
    test('$name records nothing', () async {
      await syncs('from');
      await syncs('to');
      await run();
      expect(await values('SELECT item_id FROM own_sync_dirty'), isEmpty);
    });
    test('$name leaves tracking on', () async {
      await syncs('from');
      await syncs('to');
      await run();
      expect(await values('SELECT id FROM own_sync_suspended'), isEmpty);
    });
  });

  test('going online carries the synced copy over', () async {
    await syncs('from');
    await moves['going online']!();
    expect(await values("SELECT set_id FROM own_sync_cloud WHERE user_id = 'new'"), ['s-from']);
  });

  test('going online does not pause sync', () async {
    await syncs('from');
    await moves['going online']!();
    expect(await values("SELECT paused FROM own_sync_account WHERE user_id = 'new'"), [null]);
  });

  test('removing the account ends its sync on this phone', () async {
    await syncs('from');
    await syncs('to');
    await moves['removing the account']!();
    expect(await values('SELECT user_id FROM own_sync_cloud'), ['to']);
  });

  test('moving an account into one that syncs has everything compared', () async {
    await syncs('to');
    await rekeyOwner(db, from: 'from', to: 'to', dropOutbox: false);
    expect(await values('SELECT full_scan FROM own_sync_account'), [1]);
  });

  test('moving an account that syncs into one with data has everything compared', () async {
    await syncs('from');
    await rekeyOwner(db, from: 'from', to: 'to', dropOutbox: false);
    expect(await values('SELECT full_scan FROM own_sync_account'), [1]);
  });

  test('merging two accounts that sync keeps the copy of the one that stays', () async {
    await syncs('from');
    await syncs('to');
    await moves['merging into an account']!();
    expect(await values('SELECT set_id FROM own_sync_cloud'), ['s-to']);
  });

  test('merging pauses until the choices have been shown again', () async {
    await syncs('to');
    await moves['merging into an account']!();
    expect(await values('SELECT paused FROM own_sync_account'), ['account']);
  });

  test('merging a syncing account into one that does not carries it over, paused', () async {
    await syncs('from');
    await moves['merging into an account']!();
    expect(await values("SELECT paused FROM own_sync_account WHERE user_id = 'to'"), ['account']);
  });

  test('a family profile added from another account is found by the next look', () async {
    await syncs('to');
    await moves['adding as a family profile']!();
    expect(await values('SELECT full_scan FROM own_sync_account'), [1]);
  });

  test("adding someone's rows as a family profile ends that account's sync here", () async {
    await syncs('from');
    await moves['adding as a family profile']!();
    expect(await values('SELECT user_id FROM own_sync_cloud'), isEmpty);
  });

  group('"Add what is missing" from a backup', () {
    test("leaves the backup's sync records behind", () async {
      final backup = AppDatabase(NativeDatabase.memory());
      addTearDown(backup.close);
      await backup.customStatement("INSERT INTO own_sync_account (user_id) VALUES ('other')");
      await mergeDatabase(into: db, from: backup);
      expect(await values('SELECT user_id FROM own_sync_account'), isEmpty);
    });
  });

  group('two phones after an account change on one of them', () {
    late SimPair pair;
    late SimPhone a;
    late SimPhone b;

    /// An account that never synced, on [a]'s phone, with a family member.
    late SimPhone offline;
    setUp(() async {
      pair = await SimPair.create();
      (a, b) = (pair.a, pair.b);
      offline = await pair.world.accountOn(a, 'offline');
      await a.addProvider('shared', phone: '1');
      await a.addAllergy('kept');
      await pair.settle();
      await offline.addProvider('moved');
      await offline.addMember('kid');
      await offline.addProvider('of-kid', profile: 'kid');
    });
    tearDown(() => pair.world.close());

    Future<void> include(String profile) => a.choose(pair.drive, (p, e) => e.member(p, profile, isOn: true));

    final changes = <String, Future<void> Function()>{
      'going online': () async {
        await rekeyOwner(a.db, from: a.user, to: 'user-online', dropOutbox: false);
        a.useAccount('user-online');
      },
      'another account moved in': () => rekeyOwner(a.db, from: offline.user, to: a.user, dropOutbox: false),
      'merging, then carrying on': () async {
        await mergeOwner(a.db, from: offline.user, to: a.user);
        await a.engine.resume();
      },
      'adding the other account as a family profile': () =>
          adoptOwnerAsDependent(a.db, from: offline.user, to: a.user, displayName: 'Invented'),
    };
    for (final MapEntry(key: name, value: change) in changes.entries) {
      test('$name: the other phone loses nothing', () async {
        await change();
        await pair.settle();
        expect(
          [
            await b.values("SELECT id FROM care_provider WHERE id = 'shared'"),
            await b.values('SELECT id FROM allergy'),
          ],
          [
            ['shared'],
            ['kept'],
          ],
        );
      });

      test('$name: an edit here reaches the other phone', () async {
        await change();
        await a.write("UPDATE care_provider SET phone = '2' WHERE id = 'shared'");
        await pair.settle();
        expect(await b.values("SELECT phone FROM care_provider WHERE id = 'shared'"), ['2']);
      });

      test('$name: an edit there reaches this phone', () async {
        await change();
        await b.write("UPDATE care_provider SET phone = '2' WHERE id = 'shared'");
        await pair.settle();
        expect(await a.values("SELECT phone FROM care_provider WHERE id = 'shared'"), ['2']);
      });

      test('$name: ends synced', () async {
        await change();
        await pair.settle();
        expect((await a.sync(pair.drive)).state, OwnSyncState.synced);
      });
    }

    for (final name in changes.keys.skip(1)) {
      test('$name: a family member that came with it syncs once chosen', () async {
        await changes[name]!();
        await a.sync(pair.drive);
        await include('kid');
        await pair.settle();
        expect(await b.values("SELECT id FROM care_provider WHERE health_profile_id = 'kid'"), ['of-kid']);
      });
    }

    test('another account moved in: what names no person reaches the other phone', () async {
      await a.write(
        'INSERT INTO appointment (id, user_id, clinician, specialty, location, kind, starts_at, created_at) VALUES '
        "('moved', 'user-offline', 'Invented', '', '', 'visit', '2020-07-01', '2020-01-01')",
      );
      // A run of this account's in between takes no notice of the other's rows.
      await pair.settle();
      await changes['another account moved in']!();
      await pair.settle();
      expect(await b.values('SELECT id FROM appointment'), ['moved']);
    });

    test("merging: the other account's own data reaches the other phone", () async {
      await changes['merging, then carrying on']!();
      await pair.settle();
      expect(await b.values("SELECT id FROM care_provider WHERE id = 'moved'"), ['moved']);
    });

    test('merging: nothing is sent before the patient carries on', () async {
      await mergeOwner(a.db, from: offline.user, to: a.user);
      await pair.settle();
      expect(await b.values("SELECT id FROM care_provider WHERE id = 'moved'"), isEmpty);
    });

    test('adding as a family profile: the person syncs under their own profile once chosen', () async {
      await changes['adding the other account as a family profile']!();
      await include('self-offline');
      await pair.settle();
      expect(await b.values("SELECT health_profile_id FROM care_provider WHERE id = 'moved'"), ['self-offline']);
    });

    test('removing the account: the other phone loses nothing', () async {
      await discardOwner(a.db, owner: a.user);
      await a.sync(pair.drive);
      await b.sync(pair.drive);
      expect(await b.values('SELECT id FROM care_provider'), ['shared']);
    });
  });
}
