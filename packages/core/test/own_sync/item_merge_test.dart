import 'dart:math';

import 'package:core/src/own_sync/clock/sync_stamp.dart';
import 'package:core/src/own_sync/merge/item_merge.dart';
import 'package:core/src/own_sync/merge/item_state.dart';
import 'package:core/src/own_sync/model/sync_table_map.dart';
import 'package:flutter_test/flutter_test.dart';

final _noon = DateTime.utc(2020, 6, 1, 12);
SyncStamp _at(int minute, String phone, {Iterable<SyncStamp> after = const []}) =>
    SyncStamp.next(_noon.add(Duration(minutes: minute)), phone, after: after);

/// One item as a phone holds it: edits and deletions stamped as the engine
/// stamps them. Immutable, so two phones start from the same value.
class _Copy {
  const _Copy(this.entity, this.kind, [this.state = const ItemState()]);

  final String entity;
  final String kind;
  final ItemState state;

  ItemMerge get merge => ItemMerge(syncEntityNamed(entity));

  _Copy edit(String phone, int minute, Map<String, Values> groups) => _Copy(
        entity,
        kind,
        ItemState(
          groups: {
            ...state.groups,
            ...groups.map(
              (name, value) => MapEntry(name, [
                GroupVersion(stamp: _at(minute, phone, after: state.allSeen.stamps), seen: state.allSeen, value: value),
              ]),
            ),
          },
          deleted: state.deleted,
        ),
      );

  /// What was already on a phone when it began to sync.
  _Copy starting(int minute, Map<String, Values> groups) => _Copy(
        entity,
        kind,
        ItemState(
          groups: groups.map(
            (name, value) => MapEntry(name, [
              GroupVersion(
                stamp: SyncStamp.starting(
                  _at(minute, 'x').ms,
                  isEmpty: value.values.every((v) => v == null),
                  valueHash: '${value.values}',
                ),
                value: value,
              ),
            ]),
          ),
        ),
      );

  _Copy delete(String phone, int minute) => _Copy(
        entity,
        kind,
        ItemState(
          deleted: RemovalMark(stamp: _at(minute, phone, after: state.allSeen.stamps), seen: state.allSeen),
        ),
      );

  MergedItem withOther(_Copy other) => merge.resolve({kind: merge.join(state, other.state)});
}

void main() {
  Values first(MergedItem item) => item.values.values.first;

  group('records, prescriptions, care team', () {
    final start = const _Copy('care_provider', 'care').edit('a', 0, {
      'phone': {'phone': '1'},
      'notes': {'notes': 'n'},
    });

    test('different fields edited: both edits are kept', () {
      final a = start.edit('a', 1, {
        'phone': {'phone': '2'},
      });
      final b = start.edit('b', 2, {
        'notes': {'notes': 'm'},
      });
      expect(a.withOther(b).values, {
        'phone': {'phone': '2'},
        'notes': {'notes': 'm'},
      });
    });

    test('the same field edited: the newer wins', () {
      final a = start.edit('a', 5, {
        'phone': {'phone': '2'},
      });
      final b = start.edit('b', 2, {
        'phone': {'phone': '3'},
      });
      expect(first(a.withOther(b)), {'phone': '2'});
    });

    test('the same field edited: the patient is not asked', () {
      final a = start.edit('a', 5, {
        'phone': {'phone': '2'},
      });
      final b = start.edit('b', 2, {
        'phone': {'phone': '3'},
      });
      expect(a.withOther(b).needsReview(a.merge.entity), isFalse);
    });

    test('deleted, then edited on the other phone: the later action wins', () {
      final edited = start.edit('b', 9, {
        'phone': {'phone': '3'},
      });
      expect(start.delete('a', 5).withOther(edited).isDeleted, isFalse);
    });

    test('edited, then deleted on the other phone: the later action wins', () {
      final edited = start.edit('b', 2, {
        'phone': {'phone': '3'},
      });
      expect(start.delete('a', 5).withOther(edited).isDeleted, isTrue);
    });

    test('what is left of a deleted item is a mark, no data', () {
      final gone = start.delete('a', 5).withOther(start).states['care']!;
      expect(gone.toJson(forCloud: true).keys, ['d']);
    });
  });

  group('a medicine', () {
    final start = const _Copy('medication', 'meds').edit('a', 0, {
      'plan': {'name': 'Medicine A', 'dose_amount': '1', 'end_date': null},
      'notes': {'notes': null},
    });
    _Copy dose(String phone, int minute, String amount) => start.edit(phone, minute, {
          'plan': {'name': 'Medicine A', 'dose_amount': amount, 'end_date': null},
        });
    final ended = start.edit('b', 9, {
      'plan': {'name': 'Medicine A', 'dose_amount': '1', 'end_date': '2020-05-31T12:00:00.000'},
    });

    test('notes on one phone, dose on the other: both kept', () {
      final notes = start.edit('b', 2, {
        'notes': {'notes': 'n'},
      });
      expect(dose('a', 1, '2').withOther(notes).values, {
        'plan': {'name': 'Medicine A', 'dose_amount': '2', 'end_date': null},
        'notes': {'notes': 'n'},
      });
    });

    test('the dose on both: the newer is used', () {
      expect(dose('a', 1, '2').withOther(dose('b', 2, '3')).values['plan']!['dose_amount'], '3');
    });

    test('the dose on both: the patient is asked', () {
      final both = dose('a', 1, '2').withOther(dose('b', 2, '3'));
      expect(both.needsReview(syncEntityNamed('medication')), isTrue);
    });

    test('two notes: the patient is asked', () {
      _Copy note(String phone, int minute, String text) => start.edit(phone, minute, {
            'notes': {'notes': text},
          });
      final both = note('a', 1, 'n').withOther(note('b', 2, 'm'));
      expect(both.needsReview(syncEntityNamed('medication')), isTrue);
    });

    test('stopped on both: nothing to ask', () {
      final other = start.edit('a', 8, {
        'plan': {'name': 'Medicine A', 'dose_amount': '1', 'end_date': '2020-05-31T11:00:00.000'},
      });
      expect(other.withOther(ended).needsReview(syncEntityNamed('medication')), isFalse);
    });

    test('the same dose set on both: nothing to ask', () {
      final both = dose('a', 1, '2').withOther(dose('b', 2, '2'));
      expect(both.needsReview(syncEntityNamed('medication')), isFalse);
    });

    test('an answer that has seen both ends the question', () {
      final both = dose('a', 1, '2').withOther(dose('b', 2, '3')).states['meds']!;
      final answered = _Copy('medication', 'meds', both).edit('a', 3, {
        'plan': {'name': 'Medicine A', 'dose_amount': '2', 'end_date': null},
      });
      expect(answered.withOther(dose('b', 2, '3')).needsReview(syncEntityNamed('medication')), isFalse);
    });

    test('deleted on one, dose changed on the other: it is kept', () {
      expect(dose('a', 1, '2').withOther(ended).values['plan']!['end_date'], isNull);
    });

    test('deleted on one, dose changed on the other: the patient is asked', () {
      expect(dose('a', 1, '2').withOther(ended).needsReview(syncEntityNamed('medication')), isTrue);
    });

    test('deleted after seeing the change: it stays deleted', () {
      final changed = dose('a', 1, '2');
      final then = changed.edit('b', 9, {
        'plan': {'name': 'Medicine A', 'dose_amount': '2', 'end_date': '2020-05-31T12:00:00.000'},
      });
      expect(then.withOther(changed).values['plan']!['end_date'], isNotNull);
    });
  });

  group('allergy, condition, emergency contact', () {
    [('allergy', 'severity'), ('chronic_condition', 'onset_year'), ('emergency_contact', 'phone')]
        .forEach(_keptWhenEdited);
  });

  group('a check-in half edited on both', () {
    final start = const _Copy('check_in_vitals', 'vitals').edit('a', 0, {
      'vitals': {'heart_rate': 60},
    });
    final both = start.edit('a', 1, {
      'vitals': {'heart_rate': 61},
    }).withOther(
      start.edit('b', 2, {
        'vitals': {'heart_rate': 62},
      }),
    );
    test('the newer is used', () => expect(both.values['vitals'], {'heart_rate': 62}));
    test('the other is kept for review', () {
      expect(both.states['vitals']!.groups['vitals']!.map((v) => v.value), [
        {'heart_rate': 61},
        {'heart_rate': 62},
      ]);
    });
  });

  test('"added by" rows of both phones are all kept', () {
    const merge = ItemMerge(null);
    final both = merge.join(
      const ItemState(
        added: {
          'x': {'action': 'added'},
        },
      ),
      const ItemState(
        added: {
          'y': {'action': 'edited'},
        },
      ),
    );
    expect(both.added.keys, ['x', 'y']);
  });

  test('a dose is never deleted', () {
    final dose = const _Copy('dose_event', 'meds').edit('a', 0, {
      'event': {'outcome': 'taken'},
    });
    expect(dose.delete('b', 5).withOther(dose).isDeleted, isFalse);
  });

  group('two phones restored from one backup', () {
    ItemState starting(int ms, String phone) => ItemState(
          groups: {
            'phone': [
              GroupVersion(
                stamp: SyncStamp.starting(ms, isEmpty: false, valueHash: fingerprint({'phone': phone})),
                value: {'phone': phone},
              ),
            ],
          },
        );
    final merge = ItemMerge(syncEntityNamed('care_provider'));

    test("the item's own date decides", () {
      final item = merge.resolve({'care': merge.join(starting(9, '1'), starting(5, '2'))});
      expect(item.values['phone'], {'phone': '1'});
    });
    test('without one the patient is asked', () {
      final item = merge.resolve({'care': merge.join(starting(5, '1'), starting(5, '2'))});
      expect(item.needsReview(merge.entity), isTrue);
    });
    test('the same value is no difference', () {
      final item = merge.resolve({'care': merge.join(starting(5, '1'), starting(5, '1'))});
      expect(item.needsReview(merge.entity), isFalse);
    });
  });

  group('a lab test refiled as a scan', () {
    final merge = ItemMerge(syncEntityNamed('health_record'));
    final lab = const _Copy('health_record', 'labs').edit('a', 0, {
      'filing': {'type': 'lab', 'source': 'self'},
      'title': {'title': 'Test A'},
    });
    final scan = lab.edit('a', 5, {
      'filing': {'type': 'scan', 'source': 'self'},
    });
    final moved = merge.resolve({'labs': lab.state, 'scans': scan.state});

    test('belongs to the new kind', () => expect(moved.kind, 'scans'));
    test('is withdrawn from the old one, not deleted', () {
      expect(moved.states['labs']!.toJson(forCloud: true).keys, ['w']);
    });
    test('a phone that syncs only the old kind keeps its copy', () {
      final there = merge.resolve({'labs': merge.join(lab.state, moved.states['labs']!)});
      expect(there.values['title'], {'title': 'Test A'});
    });
    test('an edit made there meanwhile is not lost where both sync', () {
      final retitled = lab.edit('b', 9, {
        'title': {'title': 'Test B'},
      });
      final here = merge.resolve({
        'labs': merge.join(moved.states['labs']!, retitled.state),
        'scans': moved.states['scans']!,
      });
      expect([here.kind, here.values['title']!['title']], ['scans', 'Test B']);
    });
  });

  group('what a newer app wrote', () {
    test('an unknown group is kept', () {
      const state = ItemState(
        groups: {
          'aura': [
            GroupVersion(stamp: SyncStamp(1, 0, 'a'), value: {'aura': 'x'}),
          ],
        },
      );
      final item = ItemMerge(syncEntityNamed('allergy')).resolve({'medical': state});
      expect(item.states['medical']!.groups.keys, ['aura']);
    });
    test('an unknown part of an item is kept', () {
      final state = ItemState.fromJson(const {'zz': 1});
      expect(state.toJson(forCloud: true), {'zz': 1});
    });
    test('a field an older copy dropped comes back', () {
      const older = ItemState(
        groups: {
          'g': [
            GroupVersion(stamp: SyncStamp(1, 0, 'a'), value: {'old': 1}),
          ],
        },
      );
      const full = ItemState(
        groups: {
          'g': [
            GroupVersion(stamp: SyncStamp(1, 0, 'a'), value: {'old': 1, 'new': 2}),
          ],
        },
      );
      const merge = ItemMerge(null);
      expect(
        canonicalJson(merge.join(older, full).toJson(forCloud: true)),
        canonicalJson(merge.join(full, older).toJson(forCloud: true)),
      );
    });
  });

  group('random edits, exchanged in random order, end the same on every phone', () {
    [
      ('care_provider', 'care'),
      ('medication', 'meds'),
      ('allergy', 'medical'),
      ('check_in_vitals', 'vitals'),
      ('dose_event', 'meds'),
      ('unheard_of', 'dreams'),
    ].forEach(_converges);
  });
}

void _keptWhenEdited((String, String) of) {
  final (entity, field) = of;
  final start = _Copy(entity, 'medical').edit('a', 0, {
    field: {field: 'x'},
  });
  final edited = start.edit('b', 2, {
    field: {field: 'y'},
  });
  final both = start.delete('a', 5).withOther(edited);

  test('$entity deleted on one, edited on the other: kept', () => expect(both.values[field], {field: 'y'}));
  test('$entity deleted on one, edited on the other: the patient is asked', () {
    expect(both.needsReview(syncEntityNamed(entity)), isTrue);
  });
  test('$entity deleted with no edit elsewhere: deleted', () {
    expect(start.delete('a', 5).withOther(start).isDeleted, isTrue);
  });
}

/// Three phones edit, delete and pass copies on at random, then only
/// exchange until every pair has.
void _converges((String, String) of) {
  final (entity, kind) = of;
  _Copy exchanged(_Copy mine, _Copy other) => _Copy(entity, kind, mine.withOther(other).states[kind]!);
  List<_Copy> replaced(List<_Copy> phones, int at, _Copy copy) => [...phones.take(at), copy, ...phones.skip(at + 1)];

  // Each phone had its own values, or none, before it synced.
  _Copy before(Random random) => _Copy(entity, kind).starting(random.nextInt(2), {
        'plan': {'dose_amount': '${random.nextInt(2)}', 'end_date': null},
        'phone': {
          'phone': [null, '1', '2'][random.nextInt(3)],
        },
      });

  List<_Copy> afterEdits(Random random, List<_Copy> starts) {
    return List.generate(14, (i) => i).fold(starts, (phones, step) {
      final at = random.nextInt(3);
      final phone = ['a', 'b', 'c'][at];
      final minute = random.nextInt(20);
      final endDate = [null, '2020-05-01T00:00:00.000'][random.nextInt(2)];
      final moves = [
        () => phones[at].edit(phone, minute, {
              'plan': {'dose_amount': '$step', 'end_date': endDate},
            }),
        () => phones[at].edit(phone, minute, {
              'phone': {'phone': '$step'},
            }),
        () => phones[at].delete(phone, minute),
        () => exchanged(phones[at], phones[random.nextInt(3)]),
      ];
      return replaced(phones, at, moves[random.nextInt(moves.length)]());
    });
  }

  Set<String> contents(List<_Copy> phones) => phones.map((p) => canonicalJson(p.state.toJson(forCloud: true))).toSet();

  void endTheSame(String name, List<_Copy> Function(Random random) starts) => test('$entity, $name', () {
        final endings = List.generate(300, (seed) {
          final random = Random(seed);
          final settled = List.generate(4, (_) => _pairs.toList()..shuffle(random)).expand((round) => round).fold(
                afterEdits(random, starts(random)),
                (phones, pair) => replaced(phones, pair.$1, exchanged(phones[pair.$1], phones[pair.$2])),
              );
          return contents(settled).length;
        });
        expect(endings, everyElement(1));
      });

  final same = _Copy(entity, kind).edit('a', 0, {
    'plan': {'dose_amount': '0', 'end_date': null},
    'phone': {'phone': '0'},
  });
  endTheSame('from the same item', (_) => [same, same, same]);
  endTheSame('from what each had before syncing', (random) => List.generate(3, (_) => before(random)));
}

const _pairs = [(0, 1), (0, 2), (1, 0), (1, 2), (2, 0), (2, 1)];
