import 'package:core/src/own_sync/engine/in_turn.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

List<Object?> _fourTimes(Map<String, Object?> record) => List.filled(4, [record]);

/// A record whose type changes on one phone while others edit or delete it.
/// Whatever the order the phones sync in, they and a new one end the same.
void main() {
  const looks = 'SELECT id, type, title FROM health_record ORDER BY id';
  const orders = [
    [0, 1, 2],
    [0, 2, 1],
    [1, 0, 2],
    [1, 2, 0],
    [2, 0, 1],
    [2, 1, 0],
  ];

  /// Three phones with record `r`, a scan.
  Future<(SimWorld, List<SimPhone>)> begin() async {
    final pair = await SimPair.create();
    final c = await pair.world.phone('c');
    await c.join(pair.drive);
    await pair.a.addRecord('r', type: 'scan');
    await pair.settle();
    await c.sync(pair.drive);
    return (pair.world, [pair.a, pair.b, c]);
  }

  /// What the three hold after [happens] and a few rounds in [order], and
  /// what a phone that joins then gets.
  Future<List<Object?>> endings(
    List<int> order,
    Future<void> Function(SimPhone a, SimPhone b, SimPhone c) happens,
  ) async {
    final (world, phones) = await begin();
    await happens(phones[0], phones[1], phones[2]);
    await Future.forEach([...order, ...order, ...order], (i) => phones[i].sync(world.drive));
    final fresh = await world.phone('d');
    await fresh.join(world.drive);
    await fresh.sync(world.drive);
    final held = await inTurn([...phones, fresh], (p) => p.rows(looks));
    await world.close();
    return held;
  }

  Future<void> retitle(SimPhone p) => p.write("UPDATE health_record SET title = 'Edited'");
  Future<void> refile(SimPhone p, String type) => p.write('UPDATE health_record SET type = ?', [type]);
  Future<void> delete(SimPhone p) => p.write('DELETE FROM health_record');

  for (final order in orders) {
    group('phones sync in the order $order', () {
      test('refiled, read once, deleted, and edited by one that saw neither', () async {
        final held = await endings(order, (a, b, c) async {
          await refile(b, 'report');
          await b.sync(b.world.drive);
          await c.sync(c.world.drive);
          await delete(b);
          await retitle(a);
        });
        expect(held, List.filled(4, held.first));
      });

      test('the edit that saw no deletion keeps the record', () async {
        final held = await endings(order, (a, b, c) async {
          await refile(b, 'report');
          await b.sync(b.world.drive);
          await c.sync(c.world.drive);
          await delete(b);
          await retitle(a);
        });
        expect(held.last, isNotEmpty);
      });

      test('refiled to one kind and to another, and edited', () async {
        final held = await endings(order, (a, b, c) async {
          await refile(b, 'report');
          await refile(c, 'lab');
          await retitle(a);
        });
        expect(held, _fourTimes({'id': 'r', 'type': 'lab', 'title': 'Edited'}));
      });

      test('refiled there and back, and edited in between', () async {
        final held = await endings(order, (a, b, c) async {
          await refile(b, 'report');
          await b.sync(b.world.drive);
          await retitle(a);
          await c.sync(c.world.drive);
          await refile(c, 'scan');
        });
        expect(held, _fourTimes({'id': 'r', 'type': 'scan', 'title': 'Edited'}));
      });
    });
  }

  test('nothing more is written once all is said', () async {
    final (world, phones) = await begin();
    await refile(phones[1], 'report');
    await retitle(phones[0]);
    await Future.forEach([0, 1, 2, 0, 1, 2], (i) => phones[i].sync(world.drive));
    final before = world.drive.objectsOf(world.copies[world.drive]!.setId).keys.toSet();
    await Future.forEach([0, 1, 2], (i) => phones[i].sync(world.drive));
    expect(world.drive.objectsOf(world.copies[world.drive]!.setId).keys.toSet(), before);
    await world.close();
  });
}
