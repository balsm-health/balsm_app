import 'dart:async';

import 'package:core/core.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:family/family.dart';
import 'package:flutter_test/flutter_test.dart';

/// Holds back the answer of the next SELECT, so a write can be made to land
/// while a watcher's first read is still in flight.
class _Gate extends QueryInterceptor {
  Completer<void>? hold;

  @override
  Future<List<Map<String, Object?>>> runSelect(QueryExecutor executor, String statement, List<Object?> args) async {
    final rows = await executor.runSelect(statement, args);
    final gate = hold;
    hold = null;
    await gate?.future;
    return rows;
  }
}

/// A write during the first load must still reach the watcher. Synthetic data only.
void main() {
  const user = UserId.value('u-race');
  late AppDatabase db;
  late _Gate gate;
  late HealthProfileId self;
  late DriftGrowthLogDataSource growth;
  late DriftMemberGroupsDataSource groups;

  setUp(() async {
    gate = _Gate();
    db = AppDatabase(NativeDatabase.memory().interceptWith(gate));
    self = await db.ensureSelfHealthProfile(user);
    growth = DriftGrowthLogDataSource(db: db, activeProfile: () => self, activeUser: () => user);
    groups = DriftMemberGroupsDataSource(db: db, activeUser: () => user);
  });
  tearDown(() => db.close());

  test('a measurement saved during the first load is delivered', () async {
    final release = gate.hold = Completer<void>();
    final counts = <int>[];
    final sub = growth.watchAll().listen((all) => counts.add(all.length));
    addTearDown(sub.cancel);
    await pumpEventQueue();

    await growth.put(
      const GrowthEntryId.value('g'),
      GrowthEntry(
        id: const GrowthEntryId.value('g'),
        measuredOn: DateTime.utc(2026),
        weightKg: 10,
        createdAt: DateTime.utc(2026),
      ),
    );
    release.complete();
    await pumpEventQueue();

    expect(counts.last, 1);
  });

  test('a group saved during the first load is delivered', () async {
    final release = gate.hold = Completer<void>();
    final counts = <int>[];
    final sub = groups.watchAll().listen((all) => counts.add(all.length));
    addTearDown(sub.cancel);
    await pumpEventQueue();

    await groups.put(
      const MemberGroupId.value('g'),
      MemberGroup(id: const MemberGroupId.value('g'), userId: user, name: 'G', sort: 0, createdAt: DateTime.utc(2026)),
    );
    release.complete();
    await pumpEventQueue();

    expect(counts.last, 1);
  });
}
