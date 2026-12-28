import 'package:app/balsm_app/widgets/storage_overview.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/sync_screen.dart';

/// Space on this phone, for everyone or one profile (`BkProfileFilter`).
void main() {
  const mb = 1024 * 1024;
  final self = selfId.value;
  final usage = StorageUsage(
    const {UsageCategory.labTests: 5 * mb, UsageCategory.healthData: 2 * mb},
    byProfile: {
      self: const {UsageCategory.labTests: 3 * mb},
      null: const {UsageCategory.labTests: mb},
    },
  );

  Future<void> pump(WidgetTester tester, {bool hasFamily = true}) => SyncScreen.pump(
        tester,
        notSetUp,
        usage: usage,
        hasFamily: hasFamily,
        home: (s) => Scaffold(
          body: SingleChildScrollView(child: StorageOverview(s: s, part: StoragePart.phone)),
        ),
      );

  testWidgets("opens with everyone's", (tester) async {
    await pump(tester);
    expect(find.text('7.0 MB'), findsOneWidget);
  });

  testWidgets('says which one is picked', (tester) async {
    await pump(tester);
    expect(tester.getSemantics(byId('storage.phone.for.all')), isSemantics(isSelected: true, isButton: true));
  });

  testWidgets('a profile shows its own files, the older ones too for the account holder', (tester) async {
    await pump(tester);
    await tapId(tester, 'storage.phone.for.$self');
    expect(find.text('4.0 MB'), findsNWidgets(2));
  });

  testWidgets('and says what is not counted', (tester) async {
    await pump(tester);
    await tapId(tester, 'storage.phone.for.$self');
    expect(find.textContaining('Health data is kept together'), findsOneWidget);
  });

  testWidgets('with one profile there is nothing to choose', (tester) async {
    await pump(tester, hasFamily: false);
    expect(byId('storage.phone.for.all'), findsNothing);
  });
}
