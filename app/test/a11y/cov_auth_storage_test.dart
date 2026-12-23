import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:core/core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:profile/profile.dart';

import '../support/cov_auth_harness.dart';
import '../support/flag_overrides.dart';

class _Sync extends Mock implements CareTeamSyncService {}

/// The storage sheet: moving between the map and an editor, the care-team
/// cloud switch, and the guidelines on both views.
void main() {
  setUpAll(() => registerFallbackValue(const HealthProfileId.value('hp')));

  test('one synced target is named in the summary', () {
    final st = PatientAppState().strings.storage;
    expect(locSummary(st, [StorageTarget.icloud]), st.store_device_plus(st.store_icloud));
    expect(locSummary(st, [StorageTarget.icloud, StorageTarget.gdrive]), st.store_device_plus_n(2));
  });

  testWidgets('all data opens and goes back; the sheet closes', (tester) async {
    final s = await pumpOpener(tester, showStorageSync);
    final st = s.strings.storage;
    await expectGuidelines(tester);
    await tester.tap(find.text(st.store_all_data));
    await tester.pumpAndSettle();
    await expectGuidelines(tester);
    await tester.tap(find.text(st.store_all_data_back));
    await tester.pumpAndSettle();
    expect(find.text(st.store_intro), findsOne);
    await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_close));
    await tester.pumpAndSettle();
    expect(find.text(st.store_intro), findsNothing);
  });

  testWidgets('switching care cloud sync back on syncs straight away', (tester) async {
    final handle = tester.ensureSemantics();
    final sync = _Sync();
    when(() => sync.sync(any())).thenAnswer((_) async {});
    final state = PatientAppState()
      ..attachFlags(flagsWith({AppFlags.sync: true, AppFlags.syncFor(DataCategory.care): true}));
    final s = await pumpOpener(
      tester,
      showStorageSync,
      state: state,
      overrides: [
        careTeamSyncServiceProvider.overrideWithValue(sync),
        currentProfileIdProvider.overrideWithValue(const HealthProfileId.value('hp')),
      ],
    );
    await tester.ensureVisible(find.text(DataCategory.care.label(s.strings.storage)));
    await tester.tap(find.text(DataCategory.care.label(s.strings.storage)));
    await tester.pumpAndSettle();
    await expectGuidelines(tester);
    final row = find.semantics.byFlag(SemanticsFlag.hasToggledState);
    tester.semantics.tap(row);
    await tester.pumpAndSettle();
    expect(s.careCloudSync, isFalse);
    verifyNever(() => sync.sync(any()));
    tester.semantics.tap(row);
    await tester.pumpAndSettle();
    expect(s.careCloudSync, isTrue);
    verify(() => sync.sync(const HealthProfileId.value('hp'))).called(1);
    handle.dispose();
  });

  testWidgets('a device-only account is offered Go online on the Balsm Cloud row', (tester) async {
    final s =
        await pumpOpener(tester, showStorageSync, state: PatientAppState()..setAccountMode(AccountMode.deviceOnly));
    await expectGuidelines(tester);
    await tester.tap(find.text(s.strings.offline.go_row_sub));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.offline.go_title), findsWidgets);
  });
}
