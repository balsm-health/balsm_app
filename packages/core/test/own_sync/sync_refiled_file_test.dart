import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sim/sim_phones.dart';

/// A record is refiled by a phone that never fetched its file, and that phone
/// stops anywhere. Another one that reads what is there so far leaves the
/// file, which may be the only copy, where it is.
void main() {
  late SimPair pair;
  late SimPhone a;
  late SimPhone b;
  late MemorySyncStore drive;

  setUp(() async {
    pair = await SimPair.create(hasFiles: true);
    a = pair.a;
    b = pair.b;
    drive = pair.drive;
  });
  tearDown(() => pair.world.close());

  String copy() => pair.world.copies[drive]!.setId;
  int filesInCloud() => drive.objectsOf(copy()).keys.toSet().intersection(drive.files).length;

  void breakFetching() => drive.onCall = failing('getFile', const SyncStoreFailedException());

  Future<void> rounds(Iterable<SimPhone> phones, {int times = 2}) =>
      Future.forEach(List.filled(times, phones).expand((p) => p), (p) => p.sync(drive));

  /// B refiles and stops at the [n]th call; a phone C reads what is there.
  Future<SimPhone> stoppedAt(int n) async {
    final c = await pair.world.phone('c');
    await a.addFiled('r');
    await rounds([a]);
    breakFetching();
    await rounds([b]);
    await b.write("UPDATE health_record SET type = 'scan'");
    drive.onCall = failingAt(n, done: n.isOdd);
    await b.sync(drive);
    breakFetching();
    await c.join(drive);
    await rounds([c]);
    return c;
  }

  for (final n in Iterable<int>.generate(16)) {
    test('leaves the file, stopped at call $n', () async {
      await stoppedAt(n);
      expect(filesInCloud(), 1);
    });

    test('and every phone has it in the end, stopped at call $n', () async {
      final c = await stoppedAt(n);
      drive.onCall = null;
      await rounds([b, c]);
      expect([await b.contentOf('r'), await c.contentOf('r')], ['invented scan', 'invented scan']);
    });
  }
}
