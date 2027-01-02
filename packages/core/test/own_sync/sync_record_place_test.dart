import 'package:core/src/own_sync/clock/sync_stamp.dart';
import 'package:core/src/own_sync/crypto/sync_envelope.dart';
import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

typedef _Body = Map<String, Object?>;

/// An object in the cloud says which kind of which profile it is. It is taken
/// in only where that is what it was fetched as. Invented data only.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;

  /// What the copy says of medicine "m", from when medicines synced.
  late _Body medicines;

  /// The object of the care team, which syncs all along.
  late _Body care;
  late String careTag;

  Future<void> put(String tag, _Body body, {String name = 'misplaced'}) async {
    final (:setId, :keys) = pair.world.copies[pair.drive]!;
    pair.world.pass(const Duration(seconds: 1));
    final bytes = await SyncEnvelope(keys).seal(body, setId: setId, name: name, tag: tag);
    await pair.drive.putNew(setId, name: name, tag: tag, bytes: bytes);
  }

  /// A later moment than anything that happened so far.
  String later() => SyncStamp(pair.world.now.millisecondsSinceEpoch, 0, 'ffff').encode();

  _Body medicine() => (medicines['i']! as _Body)['medication/m']! as _Body;
  _Body plan() => ((medicine()['g']! as _Body)['plan']! as List<Object?>).single! as _Body;
  _Body changedMedicine() => {
        'medication/m': {
          'g': {
            'plan': [
              {
                's': later(),
                'n': [plan()['s']],
                'v': {...plan()['v']! as _Body, 'dose_amount': '9'},
              },
            ],
          },
        },
      };
  _Body deletedMedicine() => {
        'medication/m': {
          'd': {
            's': later(),
            'n': [
              plan()['s'],
              ...((medicine()['g']! as _Body)['notes']! as List<Object?>).map((v) => (v! as _Body)['s']),
            ],
          },
        },
      };
  _Body provider(String id) => {
        'care_provider/$id': {
          'g': Map.fromEntries(
            {'type': 'doctor', 'name': 'Invented Clinic', 'created_at': 1577836800000}.entries.map(
                  (f) => MapEntry(f.key, [
                    {
                      's': later(),
                      'v': {f.key: f.value},
                    },
                  ]),
                ),
          ),
        },
      };

  Future<List<Object?>> dosesOf(SimPhone phone) => phone.values('SELECT dose_amount FROM medications');
  Future<List<Object?>> providersOf(SimPhone phone) => phone.values('SELECT id FROM care_provider ORDER BY id');
  OwnSyncState stateOf(SyncRunResult result, SyncKind kind) =>
      result.scopes.firstWhere((s) => s.kind == kind.name).state;

  setUp(() async {
    pair = await SimPair.create(kinds: [SyncKind.care, SyncKind.meds]);
    (a, b) = (pair.a, pair.b);
    await a.addProvider('x');
    await a.addMedicine('m');
    await pair.settle();
    medicines = (await pair.world.objectWith(pair.drive, 'medication/m')).$2;
    final (info, body) = await pair.world.objectWith(pair.drive, 'care_provider/x');
    (careTag, care) = (info.tag, body);
    await a.choose(pair.drive, (p, e) => e.all(p, SyncKind.meds, isOn: false));
    await pair.settle();
  });
  tearDown(() => pair.world.close());

  test('one of its own place is taken in', () async {
    await put(careTag, {...care, 'i': provider('new')});
    await b.sync(pair.drive);
    expect(await providersOf(b), ['new', 'x']);
  });

  test('one of a kind that is off changes nothing', () async {
    await put(careTag, {...medicines, 'i': changedMedicine()});
    await b.sync(pair.drive);
    expect(await dosesOf(b), ['1']);
  });

  test('nor does it delete anything', () async {
    await put(careTag, {...medicines, 'i': deletedMedicine()});
    await b.sync(pair.drive);
    expect(await dosesOf(b), ['1']);
  });

  test('an item of a kind that is off changes nothing from within another kind', () async {
    await put(careTag, {...care, 'i': changedMedicine()});
    await b.sync(pair.drive);
    expect(await dosesOf(b), ['1']);
  });

  test('nor is it deleted from there', () async {
    await put(careTag, {...care, 'i': deletedMedicine()});
    await b.sync(pair.drive);
    expect(await dosesOf(b), ['1']);
  });

  test('one of another profile adds nothing to it', () async {
    await b.addMember('kid');
    await put(careTag, {...care, 'p': 'kid', 'i': provider('new')});
    await b.sync(pair.drive);
    expect(await providersOf(b), ['x']);
  });

  test("a profile's own details are not changed from another profile", () async {
    final other = await SimPair.create(kinds: [SyncKind.medical]);
    addTearDown(other.world.close);
    pair = other;
    await other.a.write('UPDATE health_profile SET weight_kg = 50');
    await other.settle();
    await other.b.addMember('kid');
    final (info, body) = await other.world.objectWith(other.drive, 'profile_medical/self');
    await put(info.tag, {
      ...body,
      'i': {
        'profile_medical/kid': {
          'g': {
            'weight_kg': [
              {
                's': later(),
                'v': {'weight_kg': 99.0},
              },
            ],
          },
        },
      },
    });
    await other.b.sync(other.drive);
    expect(await other.b.values("SELECT weight_kg FROM health_profile WHERE id = 'kid'"), [null]);
  });

  test('a lab test is not filed under a kind that is off', () async {
    final other = await SimPair.create(kinds: [SyncKind.labs, SyncKind.scans]);
    addTearDown(other.world.close);
    pair = other;
    await other.a.addRecord('lab');
    await other.a.addRecord('scan', type: 'scan', title: 'Invented Scan');
    await other.settle();
    final (_, scans) = await other.world.objectWith(other.drive, 'health_record/scan');
    final (info, labs) = await other.world.objectWith(other.drive, 'health_record/lab');
    await other.a.choose(other.drive, (p, e) => e.all(p, SyncKind.scans, isOn: false));
    await other.settle();
    final items = scans['i']! as _Body;
    final scan = items['health_record/scan']! as _Body;
    final groups = scan['g']! as _Body;
    await put(info.tag, {
      ...labs,
      'i': {
        'health_record/scan': {
          ...scan,
          'g': {
            ...groups,
            'title': [
              {
                's': later(),
                'v': {'title': 'Something else'},
              },
            ],
          },
        },
      },
    });
    await other.b.sync(other.drive);
    expect(await other.b.values("SELECT title FROM health_record WHERE id = 'scan'"), ['Invented Scan']);
  });

  group('one that does not belong there', () {
    setUp(() => put(careTag, {...medicines, 'i': changedMedicine()}));

    test('does not hold up the others', () async {
      await a.addProvider('new');
      await a.sync(pair.drive);
      await b.sync(pair.drive);
      expect(await providersOf(b), ['new', 'x']);
    });

    test('nor what this device sends', () async {
      await b.addProvider('new');
      await b.sync(pair.drive);
      await a.sync(pair.drive);
      expect(await providersOf(a), ['new', 'x']);
    });

    test('is said', () async {
      expect(stateOf(await b.sync(pair.drive), SyncKind.care), OwnSyncState.failed);
    });

    test('is not taken for something read: it stays as it is', () async {
      await b.addProvider('new');
      await pair.settle();
      expect(pair.drive.objectsOf(pair.world.copies[pair.drive]!.setId).keys, contains('misplaced'));
    });

    test('and once it is gone, all is synced', () async {
      await b.sync(pair.drive);
      await pair.drive.delete(pair.world.copies[pair.drive]!.setId, 'misplaced');
      await b.sync(pair.drive);
      expect(stateOf(await b.sync(pair.drive), SyncKind.care), OwnSyncState.synced);
    });

    test('is not counted when another device looks at the copy', () async {
      final c = await pair.world.phone('c');
      final keys = pair.world.copies[pair.drive]!.keys;
      final look = await c.engine.preview(
        store: pair.drive,
        setId: pair.world.copies[pair.drive]!.setId,
        keys: keys,
      );
      expect(look!.arriving, {SyncKind.care: 1});
    });
  });

  test('one that says less of where it belongs is taken in all the same', () async {
    final less = {...care, 'i': provider('new')}
      ..remove('b')
      ..remove('s');
    await put(careTag, less);
    await b.sync(pair.drive);
    expect(await providersOf(b), ['new', 'x']);
  });
}
