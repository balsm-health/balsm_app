import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:app/balsm_app/widgets/storage_locations.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/sync_screen.dart';

/// The icons in a screen's header: the clouds that have its data, not those
/// it will go to.
void main() {
  Future<List<StorageTarget>> icons(WidgetTester tester, DataCategory kind, OwnSync sync, {SyncStatus? status}) async {
    await SyncScreen.pump(
      tester,
      sync,
      status: status ?? const SyncStatus(),
      home: (_) => Scaffold(body: Center(child: DataLocPill(category: kind, compact: true))),
    );
    return tester.widget<LocIcons>(find.byType(LocIcons)).targets;
  }

  for (final (kind, sync) in [
    (DataCategory.meds, SyncKind.meds),
    (DataCategory.care, SyncKind.care),
    (DataCategory.vitals, SyncKind.vitals),
    (DataCategory.medical, SyncKind.medical),
  ]) {
    final policy = emptyPolicy.all(sync);

    testWidgets('${kind.name}: the cloud once all is there', (tester) async {
      expect(await icons(tester, kind, syncing(policy)), [StorageTarget.gdrive]);
    });

    testWidgets('${kind.name}: only this device before', (tester) async {
      expect(await icons(tester, kind, syncing(policy, state: OwnSyncState.notSyncedYet)), isEmpty);
    });
  }

  testWidgets('a backup that was never made is not shown', (tester) async {
    expect(await icons(tester, DataCategory.meds, notSetUp), isEmpty);
  });

  testWidgets('a current one is', (tester) async {
    expect(
      await icons(
        tester,
        DataCategory.meds,
        notSetUp,
        status: SyncStatus(state: SyncState.synced, lastSyncedAt: DateTime.now()),
      ),
      [StorageTarget.gdrive],
    );
  });
}
