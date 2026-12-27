import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/storage_locations.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/cov_auth_harness.dart';

/// The storage sheet: the summary of where data is kept, the guidelines, and
/// closing it.
void main() {
  test('one synced target is named in the summary', () {
    final st = PatientAppState().strings.storage;
    expect(locSummary(st, [StorageTarget.icloud]), st.store_device_plus(st.store_icloud));
    expect(locSummary(st, [StorageTarget.icloud, StorageTarget.gdrive]), st.store_device_plus_n(2));
  });

  testWidgets('the sheet is accessible, and Close closes it', (tester) async {
    final s = await pumpOpener(tester, showStorageSync);
    final st = s.strings.storage;
    expect(find.text(st.store_intro), findsOne);
    await expectGuidelines(tester);
    await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_close));
    await tester.pumpAndSettle();
    expect(find.text(st.store_intro), findsNothing);
  });

  testWidgets('the sheet of a device-only account is accessible', (tester) async {
    await pumpOpener(tester, showStorageSync, state: PatientAppState()..setAccountMode(AccountMode.deviceOnly));
    await expectGuidelines(tester);
  });
}
