import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sync_screen.dart';

/// Personal details and settings have rows of their own, and go where the
/// medical profile goes. Invented data only.
void main() {
  Future<void> open(WidgetTester tester, {AccountMode mode = AccountMode.deviceOnly}) async {
    await SyncScreen.pump(
      tester,
      syncing(emptyPolicy.all(SyncKind.medical)),
      home: (s) => Opener((context) => showOwnSyncData(context, s)),
      overrides: [secureStorageProvider.overrideWithValue(_Tokens(mode))],
    );
    await tapId(tester, 'open');
  }

  String labelOf(WidgetTester tester, String id) => tester.getSemantics(byId(id)).label;

  testWidgets('personal details say where they sync', (tester) async {
    await open(tester);
    expect(
      labelOf(tester, 'storage.category.personal'),
      allOf(startsWith('Personal info, '), endsWith('Synced 5 min ago')),
    );
  });

  testWidgets('and so do the settings', (tester) async {
    await open(tester);
    expect(
      labelOf(tester, 'storage.category.settings'),
      allOf(startsWith('Settings: language and country, '), endsWith('Synced 5 min ago')),
    );
  });

  testWidgets('either opens the one choice they share', (tester) async {
    await open(tester);
    await tapId(tester, 'storage.category.settings');
    expect(find.text('Medical profile, personal info and settings'), findsOneWidget);
  });

  testWidgets("an online account's details are in its Balsm account", (tester) async {
    await open(tester, mode: AccountMode.online);
    expect(labelOf(tester, 'storage.category.personal'), 'Personal info, Saved in your Balsm account');
  });

  testWidgets('and there is nothing to choose for them', (tester) async {
    await open(tester, mode: AccountMode.online);
    expect(tester.getSemantics(byId('storage.category.personal')), isSemantics(isButton: false, hasTapAction: false));
  });

  for (final guideline in [
    textContrastGuideline,
    androidTapTargetGuideline,
    iOSTapTargetGuideline,
    labeledTapTargetGuideline,
  ]) {
    testWidgets('the list is clear and easy to tap: ${guideline.description}', (tester) async {
      await open(tester);
      await tester.ensureVisible(byId('storage.category.settings'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(guideline));
    });
  }
}

class _Tokens extends SecureStorageWrapper {
  _Tokens(this.mode);
  final AccountMode mode;

  @override
  Future<String?> readToken(String key) async => mode.name;
}
