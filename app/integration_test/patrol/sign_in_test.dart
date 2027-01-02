import 'package:app/balsm_app/i18n/strings.i69n.dart' as en;
import 'package:app/brands/balsm/main_balsm.dart' as app;
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import 'demo/demo_kit.dart' show acceptDisclosure, pumpUntil, settle, tapWhenReady;

const _t = en.Strings();

/// A new account must read and accept the privacy notice before it reaches the
/// app. The date of birth is asked later, in Personal details, which refuses
/// an under-18 date.
///
/// pumpAndSettle is never used: the walkthrough animates forever.
void main() {
  patrolTest('a new account accepts the privacy notice, then lands in the app', ($) async {
    final tester = $.tester;
    final auth = FakeAuthApi()..nextIsNewUser = true;
    // bootstrap() rewires FlutterError.onError and debugPrint for telemetry;
    // both are put back, or a failure here would never reach Patrol.
    final onError = FlutterError.onError;
    final print = debugPrint;
    await app.bootstrap(extraOverrides: e2eApiOverrides(auth: auth));
    FlutterError.onError = onError;
    debugPrint = print;

    // A fresh install opens on the walkthrough, then Welcome.
    await tapWhenReady(tester, find.text(_t.walkthrough.wt_skip));
    await tapWhenReady(tester, find.text(_t.onboarding.w_signin));

    final email = find.byKey(const ValueKey('emailField')).hitTestable();
    await pumpUntil(tester, email);
    await tester.enterText(email.first, E2eFixture.email);
    await tester.enterText(find.byKey(const ValueKey('passwordField')).hitTestable().first, 'e2e-password');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester, 3);
    await tapWhenReady(tester, find.text(_t.onboarding.w_signin));

    // Waits for the notice: the test fails when it is skipped.
    await acceptDisclosure(tester, agree: _t.privacy.pv_agree);

    await pumpUntil(tester, find.text(_t.nav.tab_home).hitTestable());
    expect(find.text(_t.nav.tab_home), findsOneWidget);
  });
}
