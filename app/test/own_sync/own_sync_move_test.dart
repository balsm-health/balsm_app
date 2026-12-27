import 'package:app/balsm_app/own_sync/own_sync_move.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// A later choice for the same kind and people counts, and touches no other.
void main() {
  OwnSyncMove move({Set<SyncKind> kinds = const {SyncKind.care, SyncKind.medical}, Set<String> profiles = const {}}) =>
      OwnSyncMove(kinds: kinds, profiles: profiles, from: const {drive: 'a'}, to: const {icloud: 'b'});

  List<String> left(OwnSyncMove move, Set<SyncKind> kinds, Set<String> people, {StorageTarget at = drive}) =>
      move.except(kinds, people, {at}).map((m) => [...m.kinds.map((k) => k.name), ...m.profiles].join('+')).toList();

  test('choosing one kind again leaves the other moving', () {
    expect(left(move(), {SyncKind.care}, {}), ['medical']);
  });

  test('choosing all of it again ends the move', () {
    expect(left(move(), {SyncKind.care, SyncKind.medical}, {}), isEmpty);
  });

  test('a choice about another cloud leaves it moving', () {
    expect(left(move(kinds: {SyncKind.care}), {SyncKind.care}, {}, at: icloud), ['care']);
  });

  test('an own choice of one person leaves the move of all', () {
    expect(left(move(kinds: {SyncKind.care}), {SyncKind.care}, {'child'}), ['care']);
  });

  test('a choice for all leaves the move of one person', () {
    expect(left(move(kinds: {SyncKind.care}, profiles: {'child'}), {SyncKind.care}, {}), ['care+child']);
  });

  test('a choice for one of two people leaves the other moving', () {
    expect(left(move(kinds: {SyncKind.care}, profiles: {'child', 'self'}), {SyncKind.care}, {'child'}), ['care+self']);
  });

  test('a choice for someone else changes nothing', () {
    expect(left(move(kinds: {SyncKind.care}, profiles: {'child'}), {SyncKind.care}, {'self'}), ['care+child']);
  });

  group('kept in the phone', () {
    late OwnSyncMoves moves;
    setUp(() => moves = OwnSyncMoves(FakeSecureStorage(), 'user'));

    test('it comes back as it was', () async {
      final kept = move(profiles: {'child'});
      await moves.keep([kept]);
      expect((await moves.all()).single.toJson(), kept.toJson());
    });

    test('nothing is left once it is done', () async {
      await moves.keep([move()]);
      await moves.keep(const []);
      expect(await moves.all(), isEmpty);
    });
  });
}
