import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late SyncStatusNotifier status;

  Future<void> pump(WidgetTester tester, {bool compact = false}) async {
    status = SyncStatusNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [syncStatusProvider.overrideWith((ref) => status)],
        child: MaterialApp(home: Scaffold(body: Center(child: SyncStatusBadge(compact: compact)))),
      ),
    );
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  for (final (state, ago, label) in <(SyncState, Duration?, String)>[
    (SyncState.idle, null, 'Local only'),
    (SyncState.syncing, null, 'Syncing…'),
    (SyncState.synced, null, 'Synced'),
    (SyncState.synced, Duration.zero, 'Synced · just now'),
    (SyncState.synced, const Duration(minutes: 5), 'Synced · 5m ago'),
    (SyncState.synced, const Duration(hours: 3), 'Synced · 3h ago'),
    (SyncState.synced, const Duration(days: 2), 'Synced · 2d ago'),
    (SyncState.offline, null, 'Offline — will sync'),
    (SyncState.error, null, 'Sync error'),
  ]) {
    testWidgets('$label is shown in words and readable', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      status.set(state, lastSyncedAt: ago == null ? null : DateTime.now().subtract(ago));
      await tester.pump();
      expect(find.text(label), findsOneWidget);
      expect(find.bySemanticsLabel(label), findsOneWidget);
      await expectAccessible(tester);
      semantics.dispose();
    });
  }

  testWidgets('the compact badge speaks its state', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, compact: true);
    expect(find.byType(Text), findsNothing);
    expect(find.bySemanticsLabel('Local only'), findsOneWidget);
    await expectAccessible(tester);
    semantics.dispose();
  });

  test('copyWith keeps what it is not given, except the message', () {
    final at = DateTime(2026);
    final before = SyncStatus(state: SyncState.error, lastSyncedAt: at, message: 'm');
    final after = before.copyWith();
    expect((after.state, after.lastSyncedAt, after.message), (SyncState.error, at, null));
  });
}
