import 'dart:math';

import 'package:core/src/own_sync/engine/in_turn.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// Three phones refile, edit and delete the same records in an order the
/// seed picks. After quiet rounds they and a new phone hold the same.
void main() {
  for (final seed in Iterable<int>.generate(12)) {
    test('seed $seed: every phone and a new one hold the same records', () async {
      final held = await _run(Random(seed));
      expect(held, List.filled(4, held.first));
    });
  }
}

/// Each has a story of its own between the same few syncs.
final List<String> _ids = List.generate(100, (i) => 'r$i');
const _types = ['lab', 'scan', 'report'];

T _oneOf<T>(List<T> from, Random random) => from[random.nextInt(from.length)];

Future<void> _refile(SimPhone p, String id, Random random) =>
    p.write('UPDATE health_record SET type = ? WHERE id = ?', [_oneOf(_types, random), id]);
Future<void> _retitle(SimPhone p, String id, Random random) =>
    p.write('UPDATE health_record SET title = ? WHERE id = ?', ['${random.nextInt(99)}', id]);
Future<void> _note(SimPhone p, String id, Random random) =>
    p.write('UPDATE health_record SET result_note = ? WHERE id = ?', ['${random.nextInt(99)}', id]);
Future<void> _delete(SimPhone p, String id, Random _) => p.write('DELETE FROM health_record WHERE id = ?', [id]);
Future<void> _leave(SimPhone p, String id, Random _) async {}

Future<List<Object?>> _run(Random random) async {
  final pair = await SimPair.create();
  final world = pair.world;
  final c = await world.phone('c', clock: const Duration(minutes: -7));
  await c.join(world.drive);
  final phones = [pair.a, pair.b, c];
  Future<void> rounds(int n) => Future.forEach(List.filled(n, phones).expand((p) => p), (p) => p.sync(world.drive));
  await Future.forEach(_ids, (id) => pair.a.addRecord(id, type: _oneOf(_types, random)));
  await rounds(1);
  Future<void> change(List<Future<void> Function(SimPhone p, String id, Random random)> changes) => Future.forEach(
        phones,
        (p) => Future.forEach(_ids, (id) => _oneOf(changes, random)(p, id, random)),
      );
  Future<void> someSync(int n) =>
      Future.forEach((phones.toList()..shuffle(random)).take(n), (p) => p.sync(world.drive));
  // Some hear of the new type before the others change something else.
  await change([_refile, _leave, _leave]);
  await someSync(2);
  await change([_retitle, _note, _delete, _leave]);
  await someSync(1);
  await change([_retitle, _refile, _delete, _leave, _leave, _leave, _leave, _leave, _leave]);
  phones.shuffle(random);
  await rounds(3);
  final fresh = await world.phone('d');
  await fresh.join(world.drive);
  await fresh.sync(world.drive);
  final held = await inTurn(
    [...phones, fresh],
    (p) => p.rows('SELECT id, type, title, result_note FROM health_record ORDER BY id'),
  );
  await world.close();
  return held;
}
