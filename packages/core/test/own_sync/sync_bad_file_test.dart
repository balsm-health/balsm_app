import 'package:core/src/own_sync/crypto/sync_envelope.dart';
import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

typedef _Body = Map<String, Object?>;

/// One record says something of its file that cannot be. It is set aside and
/// said; everything else goes on. Invented data only.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  setUp(() async {
    pair = await SimPair.create(kinds: [SyncKind.labs, SyncKind.care, SyncKind.rx], hasFiles: true);
    (a, b) = (pair.a, pair.b);
  });
  tearDown(() => pair.world.close());

  /// The object with [item], with another word on where its file is.
  Future<void> say(String item, Object? attachment) async {
    final (:setId, :keys) = pair.world.copies[pair.drive]!;
    final (info, body) = await pair.world.objectWith(pair.drive, item);
    final items = body['i']! as _Body;
    final state = items[item]! as _Body;
    final groups = state['g']! as _Body;
    final version = (groups['attachment']! as List<Object?>).single! as _Body;
    final changed = {
      ...body,
      'i': {
        ...items,
        item: {
          ...state,
          'g': {
            ...groups,
            'attachment': [
              {...version, 'v': attachment},
            ],
          },
        },
      },
    };
    pair.world.pass(const Duration(seconds: 1));
    final bytes = await SyncEnvelope(keys).seal(changed, setId: setId, name: 'changed', tag: info.tag);
    await pair.drive.putNew(setId, name: 'changed', tag: info.tag, bytes: bytes);
    await pair.drive.delete(setId, info.name);
  }

  OwnSyncState stateOf(SyncRunResult result, SyncKind kind) =>
      result.scopes.firstWhere((s) => s.kind == kind.name).state;

  void goesOn((String, Map<String, Object?>) wrong) {
    final (what, value) = wrong;
    group('$what:', () {
      late SyncRunResult result;
      setUp(() async {
        await a.addFiled('good');
        await a.addFiled('bad', content: 'another scan');
        await a.addProvider('x');
        await a.sync(pair.drive);
        await say('health_record/bad', value);
        result = await b.sync(pair.drive);
      });

      test('the other record arrives in the same run', () async {
        expect(await b.values('SELECT id FROM health_record'), ['good']);
      });
      test('with its file', () async => expect(await b.contentOf('good'), 'invented scan'));
      test('another kind arrives', () async => expect(await b.values('SELECT id FROM care_provider'), ['x']));
      test('it is said', () => expect(stateOf(result, SyncKind.labs), OwnSyncState.someNotStored));
      test('another kind is synced', () => expect(stateOf(result, SyncKind.care), OwnSyncState.synced));
      test('it can be named', () async {
        expect((await b.engine.setAside()).map((i) => i.key.itemId), ['bad']);
      });
      test('the next run goes on too', () async {
        await a.addProvider('y');
        await a.sync(pair.drive);
        await b.sync(pair.drive);
        expect(await b.values('SELECT id FROM care_provider ORDER BY id'), ['x', 'y']);
      });
    });
  }

  const <(String, Map<String, Object?>)>[
    ('a path out of the store', {'file': null, 'text': '../../outside'}),
    ('a path instead of a file', {'file': null, 'text': 'elsewhere/file.enc'}),
    ('a number instead of a link', {'file': null, 'text': 5}),
    ('a list instead of a file', {'file': <Object?>[], 'text': null}),
    (
      'a file of no size',
      {
        'file': {'hash': 'h', 'size': 'large', 'name': 'n'},
        'text': null,
      },
    ),
  ].forEach(goesOn);

  test('a link of a prescription arrives as it is', () async {
    await a.write(
      'INSERT INTO prescription (id, user_id, health_profile_id, clinician, items, issued_at, title, source, '
      'attachment_kind, attachment_path, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'p',
        a.user,
        'self-a',
        'Invented Doctor',
        '[]',
        '2020-01-01',
        'Invented Title',
        'self',
        'url',
        'https://example.com/invented',
        '2020-01-01',
      ],
    );
    await pair.settle();
    expect(await b.values('SELECT attachment_path FROM prescription'), ['https://example.com/invented']);
  });

  test('a record here with a path that cannot be does not stop the others', () async {
    await b.addRecord('old');
    await b.write("UPDATE health_record SET file_path = '../../outside'");
    await a.addFiled('good');
    await a.sync(pair.drive);
    await b.sync(pair.drive);
    expect(await b.contentOf('good'), 'invented scan');
  });
}
