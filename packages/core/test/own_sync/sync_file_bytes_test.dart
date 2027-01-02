import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// "Files that sync from this phone": those of the chosen people and kinds.
void main() {
  late SimPair pair;
  late SimPhone a;
  setUp(() async {
    pair = await SimPair.create(hasFiles: true);
    a = pair.a;
    await a.addFiled('lab', content: 'x' * 10);
    await a.addFiled('scan', type: 'scan', content: 'x' * 200);
    await a.addFiled('child', content: 'x' * 3000);
    await a.addMember('kid');
    await a.write("UPDATE health_record SET health_profile_id = 'kid' WHERE id = 'child'");
  });
  tearDown(() => pair.world.close());

  Future<int> bytes(Set<SyncKind> kinds, {Set<String> profiles = const {}}) =>
      syncFileBytes(a.db, userId: a.user, vault: a.vault, kinds: kinds, profiles: profiles);

  test('counts everyone when nobody is picked', () async {
    expect(await bytes({SyncKind.labs}), 3010);
  });

  test('counts only the people who are picked', () async {
    expect(await bytes({SyncKind.labs}, profiles: {'self-a'}), 10);
  });

  test('counts all the kinds that are picked', () async {
    expect(await bytes({SyncKind.labs, SyncKind.scans}, profiles: {'self-a'}), 210);
  });

  test('does not count a file that is too large to sync', () async {
    await a.addLarge('large', size: kSyncFileLimit + 1);
    expect(await bytes({SyncKind.labs}, profiles: {'self-a'}), 10);
  });

  test('does not count one whose record is gone', () async {
    await a.write("DELETE FROM health_record WHERE id = 'lab'");
    expect(await bytes({SyncKind.labs}, profiles: {'self-a'}), 0);
  });
}
