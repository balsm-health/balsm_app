import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/widgets/account_switcher.dart';
import 'package:app/balsm_app/widgets/family_qr_scan.dart';
import 'package:core/core.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/cov_shell_harness.dart';

const _summary = AccountSummary(
  id: covUser,
  handle: 'jane_doe',
  displayName: 'Jane Doe',
  countryCode: 'EG',
  preferredLanguage: 'en',
  deletionState: 'ACTIVE',
);

Future<void> _open(WidgetTester tester, PatientAppState s, {AccountSummary? summary = _summary}) async {
  tester.view.physicalSize = const Size(402, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  mockShellPlugins(tester);
  // No camera in a test: the scanner's channels answer with nothing.
  const scanner = 'dev.steenbakker.mobile_scanner/scanner';
  tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('$scanner/method'), (_) async => null);
  for (final name in ['$scanner/event', '$scanner/deviceOrientation']) {
    tester.binding.defaultBinaryMessenger
        .setMockStreamHandler(EventChannel(name), MockStreamHandler.inline(onListen: (_, __) {}));
  }
  await tester.pumpWidget(
    ProviderScope(
      retry: noProviderRetry,
      overrides: [accountSummaryProvider.overrideWith((ref) async => summary)],
      child: AppScope(
        state: s,
        child: AccentScope(
          accent: s.accent,
          child: MaterialApp(
            builder: (_, child) => Directionality(textDirection: s.dir, child: child!),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  ref.watch(accountSummaryProvider);
                  return TextButton(onPressed: () => showAccountSwitcher(context), child: const Text('open'));
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

PatientAppState _family() {
  final s = PatientAppState()
    ..addFamilyMember(name: 'Test Child', relation: 'Son', dob: DateTime(DateTime.now().year - 5));
  s.extraFamily.add(
    const FamilyMemberPreview(id: 'p', name: 'Pat Example', relation: 'Sibling', color: AppColors.hueAqua),
  );
  s.extraFamily.add(
    const FamilyMemberPreview(
      id: 'w',
      name: 'Sam Pending',
      relation: 'Spouse',
      color: AppColors.hueBlue,
      status: FamilyLinkStatus.pending,
    ),
  );
  s.linkRequests.addAll(const [
    FamilyLinkRequest(id: 'r1', name: 'Alex Request', relation: 'Father', when: 'today'),
    FamilyLinkRequest(id: 'r2', name: 'Robin Request', relation: 'Mother'),
  ]);
  return s;
}

/// Scrolls `label` into view and taps it.
Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signed out it says so, and meets the guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    final s = PatientAppState();
    await _open(tester, s, summary: null);
    expect(find.text(s.strings.common.acc_not_signed_in), findsOneWidget);
    await expectGuidelines(tester);
    await _tap(tester, find.bySemanticsLabel(s.strings.common.a11y_close));
    expect(find.text(s.strings.common.your_accounts), findsNothing);
    handle.dispose();
  });

  for (final lang in [LanguageCode.en, LanguageCode.ar]) {
    testWidgets('$lang: members, pending requests and incoming ones meet the guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      final s = _family()..lang = lang;
      await _open(tester, s);
      expect(find.text(s.strings.common.your_accounts), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Jane Doe,'))),
        isSemantics(isButton: true, isSelected: true),
      );
      expect(find.bySemanticsLabel(RegExp('^Test Child, Son · 5 ')), findsOneWidget);
      expect(find.bySemanticsLabel('Pat Example, Sibling'), findsOneWidget);
      expect(find.text(s.strings.common.fam_pending), findsOneWidget);
      await expectGuidelines(tester);
      handle.dispose();
    });
  }

  testWidgets('switching, cancelling, declining and approving change the list', (tester) async {
    final handle = tester.ensureSemantics();
    final s = _family();
    final c = s.strings.common;
    await _open(tester, s);

    await _tap(tester, find.text(c.fam_cancel_request));
    expect(find.text('Sam Pending'), findsNothing);
    await _tap(tester, find.text(c.fam_decline).first);
    expect(s.linkRequests.map((r) => r.id), ['r2']);
    await _tap(tester, find.text(c.fam_approve));
    expect(s.linkRequests, isEmpty);
    expect(s.extraFamily.last.name, 'Robin Request');

    await _tap(tester, find.bySemanticsLabel(RegExp('^Test Child,')));
    expect(s.activeFamilyMember?.name, 'Test Child');
    expect(find.text(c.your_accounts), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _tap(tester, find.bySemanticsLabel(RegExp('^Jane Doe,')));
    expect(s.activeFamilyId, isNull);
    handle.dispose();
  });

  testWidgets('an account without a handle says it is the active one', (tester) async {
    final s = PatientAppState();
    await _open(
      tester,
      s,
      summary: const AccountSummary(
        id: covUser,
        handle: '',
        displayName: 'Jane Doe',
        countryCode: 'EG',
        preferredLanguage: 'en',
        deletionState: 'ACTIVE',
      ),
    );
    expect(find.text(s.strings.common.acc_active), findsOneWidget);
  });

  testWidgets('adding by hand needs a name that is not your own', (tester) async {
    final handle = tester.ensureSemantics();
    final s = PatientAppState();
    final c = s.strings.common;
    await _open(tester, s);
    await _tap(tester, find.text(s.strings.settings.add_member));
    await expectGuidelines(tester);
    await _tap(tester, find.text(c.fam_manual));
    expect(tester.getSemantics(find.text(s.strings.settings.add_member)), isSemantics(isHeader: true));
    await expectGuidelines(tester);

    await tester.enterText(find.byType(TextField), 'jane doe');
    await tester.pump();
    expect(find.text(c.fam_self_add_manual), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Test Child');
    await tester.pump();
    // Both pickers also open from the screen reader's own tap.
    for (final label in [
      c.a11y_named(c.relation, c.select_relation(s.gender)),
      c.a11y_named(c.member_dob, c.member_dob_ph),
    ]) {
      tester.semantics.tap(find.semantics.byLabel(label));
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
    }
    await _tap(tester, find.bySemanticsLabel(c.a11y_named(c.relation, c.select_relation(s.gender))));
    await _tap(tester, find.text(c.rel_son));
    await _tap(tester, find.bySemanticsLabel(c.a11y_named(c.member_dob, c.member_dob_ph)));
    await _tap(tester, find.text(s.strings.onboarding.dob_confirm));
    final year = DateTime.now().year - 30;
    expect(find.textContaining('$year'), findsOneWidget);
    await _tap(tester, find.text(c.add_member_cta));

    final added = s.extraFamily.single;
    expect((added.name, added.relation, added.dob?.year, added.isPending), ('Test Child', c.rel_son, year, false));
    handle.dispose();
  });

  testWidgets('without a relation it is a family member; close goes back', (tester) async {
    final s = PatientAppState();
    final c = s.strings.common;
    await _open(tester, s);
    await _tap(tester, find.text(s.strings.settings.add_member));
    await _tap(tester, find.bySemanticsLabel(c.a11y_close));
    expect(find.text(c.your_accounts), findsOneWidget);

    await _tap(tester, find.text(s.strings.settings.add_member));
    await _tap(tester, find.text(c.fam_manual));
    await tester.enterText(find.byType(TextField), 'Test Child');
    await tester.pump();
    await _tap(tester, find.text(c.add_member_cta));
    expect(s.extraFamily.single.relation, c.rel_default);
  });

  testWidgets('a scanned code is confirmed, then sent as a request', (tester) async {
    final handle = tester.ensureSemantics();
    final s = PatientAppState();
    final c = s.strings.common;
    await _open(tester, s);
    await _tap(tester, find.text(s.strings.settings.add_member));
    await tester.tap(find.text(c.fam_scan_qr(s.gender)));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(c.fam_scan_title), findsOneWidget);
    tester.widget<FamilyQrScanView>(find.byType(FamilyQrScanView)).onManual();
    await tester.pumpAndSettle();
    // The viewfinder animates for ever: no settling while it is up.
    await tester.tap(find.text(c.fam_scan_instead));
    await tester.pump(const Duration(milliseconds: 500));

    final found = (
      jti: 'jti-1',
      payload: ProfileQrPayload(name: 'Sam Scanned', lang: 'en', createdAt: DateTime(2026)),
    );
    tester.widget<FamilyQrScanView>(find.byType(FamilyQrScanView)).onFound(found);
    await tester.pumpAndSettle();
    expect(find.text(c.fam_confirm_title), findsOneWidget);
    expect(find.text('Sam Scanned'), findsOneWidget);
    await expectGuidelines(tester);

    await tester.tap(find.text(c.fam_scan_other));
    await tester.pump(const Duration(milliseconds: 500));
    tester.widget<FamilyQrScanView>(find.byType(FamilyQrScanView)).onFound(found);
    await tester.pumpAndSettle();
    await _tap(tester, find.text(c.fam_send_request));

    final added = s.extraFamily.single;
    expect((added.name, added.linkJti, added.isPending), ('Sam Scanned', 'jti-1', true));
    handle.dispose();
  });
}
