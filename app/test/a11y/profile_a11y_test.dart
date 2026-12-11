import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/account_email.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/care/ports/care_directory_repository.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/i18n/strings.i69n.dart';
import 'package:app/balsm_app/qr/qr_share_controller.dart';
import 'package:app/balsm_app/screens/care_team_screen.dart';
import 'package:app/balsm_app/screens/ecosystem_sheet.dart';
import 'package:app/balsm_app/screens/emergency_card_speech.dart';
import 'package:app/balsm_app/screens/family/add_member_screen.dart';
import 'package:app/balsm_app/screens/family/family_account_sheet.dart';
import 'package:app/balsm_app/screens/family/family_kit.dart';
import 'package:app/balsm_app/screens/family/family_screen.dart';
import 'package:app/balsm_app/screens/family/growth_screen.dart';
import 'package:app/balsm_app/screens/family/member_card_screen.dart';
import 'package:app/balsm_app/screens/family/member_screen.dart';
import 'package:app/balsm_app/screens/family/profile_bar.dart';
import 'package:app/balsm_app/screens/family/vaccinations_screen.dart';
import 'package:app/balsm_app/screens/feedback_sheet.dart';
import 'package:app/balsm_app/screens/go_online_sheet.dart';
import 'package:app/balsm_app/screens/home_screen.dart';
import 'package:app/balsm_app/screens/map_screen.dart';
import 'package:app/balsm_app/screens/own_card_screen.dart';
import 'package:app/balsm_app/screens/personal_details.dart';
import 'package:app/balsm_app/screens/profile_screen.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart';
import 'package:app/balsm_app/screens/set_password_sheet.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/screens/walkthrough_screen.dart';
import 'package:app/balsm_app/widgets/exit_confirm_scope.dart' show OpenMenus;
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:family/family.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:profile/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/flag_overrides.dart';
import '../support/named_field.dart';

/// A QR sheet already holding [initial]; nothing is minted or restored.
class _FixedQr extends QrShareController {
  _FixedQr(this.initial);
  final QrShareState initial;
  @override
  QrShareState build() => initial;
}

class _Snapshot implements EmergencySnapshotReader {
  _Snapshot(this.snapshot);
  final EmergencyCardSnapshot snapshot;
  @override
  Future<EmergencyCardSnapshot?> readSnapshot() async => snapshot;
}

/// Screen-reader checks for the profile area: Profile, its sub-screens and
/// sheets, the emergency card and QR, the care team, family and the
/// walkthrough. Flutter's four guidelines on each, plus what a screen reader
/// actually says where it matters.
///
/// Every person here is invented ("Jane Doe", "Test Child").
void main() {
  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
  });

  const user = UserId.value('u-a11y');
  const self = HealthProfileId.value('hp-a11y');
  final at = DateTime(2025);

  const summary = AccountSummary(
    id: user,
    handle: 'jane_doe',
    displayName: 'Jane Doe',
    countryCode: 'EG',
    preferredLanguage: 'en',
    deletionState: 'ACTIVE',
  );

  final profile = HealthProfile(
    id: self,
    userId: user,
    bloodType: BloodType.oPositive,
    allergies: [
      Allergy(
        id: const AllergyId.value('alg-1'),
        healthProfileId: self,
        name: 'Penicillin',
        severity: 'mild',
        isControlledSubstance: false,
        createdAt: at,
      ),
    ],
    conditions: const [],
    emergencyContacts: [
      EmergencyContact(
        id: const EmergencyContactId.value('ec-1'),
        healthProfileId: self,
        name: 'John Doe',
        phone: '+20 100 000 0000',
        relation: 'Friend',
        isPrimary: true,
        createdAt: at,
      ),
    ],
    updatedAt: at,
    displayName: 'Jane Doe',
  );

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<PatientAppState> pump(
    WidgetTester tester,
    Widget screen, {
    List<Override> overrides = const [],
    PatientAppState? state,
    bool settle = true,
    Size size = const Size(402, 1400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = state ?? PatientAppState();
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          accountSummaryProvider.overrideWith((ref) async => summary),
          ...overrides,
        ],
        child: AppScope(
          state: s,
          child: AccentScope(
            accent: s.accent,
            child: MaterialApp(home: Scaffold(body: screen)),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
    return s;
  }

  /// Pumps a button that opens a sheet, and opens it.
  Future<PatientAppState> pumpSheet(
    WidgetTester tester,
    void Function(BuildContext context) open, {
    List<Override> overrides = const [],
  }) =>
      pump(
        tester,
        Builder(builder: (c) => Center(child: TextButton(onPressed: () => open(c), child: const Text('open')))),
        overrides: overrides,
      ).then((s) async {
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        return s;
      });

  /// Everything sent to the platform's accessibility channel: announcements
  /// and screen-reader focus moves.
  List<Map<Object?, Object?>> captureA11y(WidgetTester tester) {
    final sent = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility,
        (m) async {
      if (m is Map<Object?, Object?>) sent.add(m);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null),
    );
    return sent;
  }

  List<String> spoken(List<Map<Object?, Object?>> sent) => sent
      .where((m) => m['type'] == 'announce')
      .map((m) => (m['data']! as Map<Object?, Object?>)['message']! as String)
      .toList();

  /// The button whose semantics hint is [hint] (a blocked Save's reason).
  SemanticsFinder hinted(String hint) => find.semantics.byPredicate((n) => n.getSemanticsData().hint == hint);

  group('Profile', () {
    testWidgets('the profile tab', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const ProfileScreen());
      await expectAccessible(tester);
      final qr = tester.getSemantics(find.bySemanticsLabel(s.strings.profile.pd_share_qr).first);
      expect(qr, isSemantics(isButton: true, hasTapAction: true, label: s.strings.profile.pd_share_qr));
      // Its own node: it had taken the whole header row, title inside.
      expect(qr.rect.size, const Size(48, 48));
      final order = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).toList();
      expect(order.indexOf(s.strings.common.profile), lessThan(order.indexOf(s.strings.profile.pd_share_qr)));
      // The big avatar is decorative: the title and the name say whose profile.
      expect(find.bySemanticsLabel(s.strings.home.a11y_self_avatar), findsNothing);
      handle.dispose();
    });

    testWidgets('a language row reads its label and value as one button', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const ProfileScreen());
      final row = find.semantics.byLabel('${s.strings.profile.p_lang}\n${s.lang.nativeName}');
      expect(row, findsOne);
      expect(row.evaluate().single, isSemantics(isButton: true, hasTapAction: true));
      handle.dispose();
    });

    testWidgets('the language sheet: one name per language, and the current one is selected', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const ProfileScreen());
      await tester.tap(find.bySemanticsLabel('${s.strings.profile.p_lang}\n${s.lang.nativeName}'));
      await tester.pumpAndSettle();
      // English is not followed by "English" again; Arabic gets its name in
      // the app's language.
      final en = find.semantics.byLabel(RegExp('^English\n${s.strings.settings.lang_full}'));
      expect(en, findsOne);
      expect(en.evaluate().single, isSemantics(isButton: true, isSelected: true, hasSelectedState: true));
      final ar = find.semantics.byLabel(RegExp('^العربية\nArabic\n'));
      expect(ar.evaluate().single, isSemantics(isButton: true, isSelected: false, hasSelectedState: true));
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('emergency numbers', (tester) async {
      final handle = tester.ensureSemantics();
      final state = PatientAppState()..country = CountryCode.egypt;
      await pump(tester, EmergencyScreen(s: state), state: state);
      await expectAccessible(tester);
      // The country beside the title says what it is, name first (Android
      // reads a `value:` before the label).
      expect(find.bySemanticsLabel('Country, Egypt'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('privacy & data, with switches that say whether they are on', (tester) async {
      final handle = tester.ensureSemantics();
      SharedPreferences.setMockInitialValues(const {});
      final kv = SharedPrefsKVDataSource(await SharedPreferences.getInstance());
      final consent = await AnalyticsConsent.load(kv);
      final replay = await ReplayConsent.load(kv);
      final state = PatientAppState();
      await pump(
        tester,
        PrivacyDataScreen(s: state),
        state: state,
        overrides: [
          analyticsConsentProvider.overrideWith((ref) => consent),
          replayConsentProvider.overrideWith((ref) => replay),
        ],
      );
      await expectAccessible(tester);
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp(state.strings.privacy.pv_analytics)));
      expect(node, isSemantics(hasToggledState: true, isToggled: true));
      // No address: "Not set" in words, never "em dash".
      final p = state.strings.privacy;
      expect(
        find.semantics.byLabel('${state.strings.emergency.em_label}\n${state.strings.common.a11y_not_set}'),
        findsOne,
      );
      // Rows for what is not built yet say so.
      for (final row in [p.pv_export, p.pv_download, p.pv_connected]) {
        expect(
          find.semantics.byLabel(RegExp('^${RegExp.escape(row)}\n')).evaluate().single,
          isSemantics(hasEnabledState: true, isEnabled: false, value: state.strings.storage.store_coming_soon),
        );
      }
      handle.dispose();
    });

    testWidgets("privacy & data shows a device-only account's own email", (tester) async {
      final handle = tester.ensureSemantics();
      SharedPreferences.setMockInitialValues(const {});
      final kv = SharedPrefsKVDataSource(await SharedPreferences.getInstance());
      final consent = await AnalyticsConsent.load(kv);
      final replay = await ReplayConsent.load(kv);
      final state = PatientAppState();
      await pump(
        tester,
        PrivacyDataScreen(s: state),
        state: state,
        overrides: [
          analyticsConsentProvider.overrideWith((ref) => consent),
          replayConsentProvider.overrideWith((ref) => replay),
          accountEmailProvider.overrideWith((ref) async => 'jane.doe@example.test'),
        ],
      );
      expect(find.semantics.byLabel('${state.strings.emergency.em_label}\njane.doe@example.test'), findsOne);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('medical profile', (tester) async {
      final handle = tester.ensureSemantics();
      final state = PatientAppState();
      await pump(
        tester,
        MedicalProfileScreen(s: state),
        state: state,
        overrides: [healthProfileProvider.overrideWith((ref) async => profile)],
      );
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('personal details', (tester) async {
      final handle = tester.ensureSemantics();
      final state = PatientAppState();
      await pump(tester, PersonalDetailsScreen(s: state), state: state);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('personal details: a name with digits says so in words and passes the guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      final state = PatientAppState();
      await pump(tester, PersonalDetailsScreen(s: state), state: state);
      final first = find.descendant(
        of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == state.strings.onboarding.pf_fname),
        matching: find.byType(TextField),
      );
      await tester.enterText(first, '12345');
      await tester.pump();
      expect(find.text(state.strings.onboarding.pf_name_bad(state.gender)), findsOne);
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  group('Sheets', () {
    testWidgets('storage & sync', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpSheet(tester, showStorageSync);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('feedback', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpSheet(tester, showFeedbackSheet);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('ecosystem', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpSheet(tester, showEcosystemSheet);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('set a password', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpSheet(tester, showSetPasswordSheet);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('set a password: Save says what it waits for, and a mismatch is spoken as it appears', (tester) async {
      ScreenReader.reset();
      final handle = tester.ensureSemantics();
      final s = await pumpSheet(tester, showSetPasswordSheet);
      final p = s.strings.privacy;
      expect(hinted(s.strings.auth.a11y_need_password('8')), findsOne);

      await tester.enterText(find.byKey(const Key('setPasswordField')), 'sample-pass-1');
      await tester.enterText(find.byKey(const Key('setPasswordConfirmField')), 'sample');
      await tester.pump();
      expect(tester.getSemantics(find.text(p.pv_set_pw_mismatch)), isSemantics(isLiveRegion: true));
      expect(hinted(p.pv_set_pw_mismatch), findsOne);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('go online', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pumpSheet(tester, showGoOnlineSheet);
      await expectAccessible(tester);
      // A way out besides the system Back: a Close button, and a named scrim.
      expect(
        tester.getSemantics(find.bySemanticsLabel(s.strings.common.a11y_close)),
        isSemantics(isButton: true, hasTapAction: true),
      );
      expect(tester.getSemantics(find.text(s.strings.offline.go_title)), isSemantics(isHeader: true));
      expect(find.bySemanticsLabel('Scrim'), findsNothing);
      // The email field is named by its label, not only its value.
      expectNamedField(tester, find.byType(TextField).first, s.strings.emergency.em_label);
      await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.offline.go_title), findsNothing);
      handle.dispose();
    });
  });

  group('Emergency card', () {
    testWidgets('the QR says what it is, when it expires, and reads the card aloud', (tester) async {
      final handle = tester.ensureSemantics();
      final spoken = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        (message) async {
          final data = (message! as Map<Object?, Object?>)['data']! as Map<Object?, Object?>;
          if (data['message'] case final String m) spoken.add(m);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility,
          null,
        ),
      );
      final s = await pumpSheet(
        tester,
        (c) => openQrShare(c, s: AppScope.of(c), name: 'Jane Doe'),
        overrides: [
          currentUserIdProvider.overrideWithValue(user),
          emergencySnapshotReaderProvider.overrideWithValue(
            _Snapshot(
              EmergencyCardSnapshot(
                createdAt: at,
                bloodType: BloodType.oPositive,
                allergyNames: const ['Penicillin'],
                primaryContact: (name: 'John Doe', phone: '+20 100 000 0000'),
              ),
            ),
          ),
          qrShareControllerProvider.overrideWith(
            () => _FixedQr(
              QrShareState(
                mint: (
                  token: EmergencyQrToken(
                    jti: const QrTokenId.value('jti-a11y'),
                    expiresAt: DateTime.now().add(const Duration(hours: 3)),
                    ttlSeconds: 3 * 3600,
                  ),
                  qrUrl: 'https://example.test/e/jti-a11y#k=test',
                ),
                remaining: const Duration(hours: 2, minutes: 5),
              ),
            ),
          ),
        ],
      );
      await expectAccessible(tester);
      final e = s.strings.emergency;
      final qr = find.bySemanticsLabel(e.a11y_qr_expires('2 hours, 5 minutes'));
      expect(qr, findsOne);
      expect(tester.getSemantics(qr), isSemantics(isImage: true, hasTapAction: true, hint: e.a11y_qr_hint));

      // The gesture a screen reader sends. `pipelineOwner` owns this test's
      // semantics tree (see accessibility_guidelines_test.dart).
      // ignore: deprecated_member_use
      tester.binding.pipelineOwner.semanticsOwner!.performAction(tester.getSemantics(qr).id, SemanticsAction.tap);
      await tester.pump();
      expect(spoken, [
        [
          'Jane Doe.',
          e.a11y_blood('O positive'),
          e.a11y_allergies('Penicillin'),
          e.a11y_no_conditions,
          e.a11y_contact('John Doe', '+20 100 000 0000'),
        ].join(' '),
      ]);
      handle.dispose();
    });

    test('a countdown is spoken in words, Arabic included', () {
      final en = PatientAppState().strings.emergency;
      final ar = (PatientAppState()..setLang(LanguageCode.ar)).strings.emergency;
      expect(spokenDuration(en, const Duration(days: 2, hours: 3), ', '), '2 days, 3 hours');
      expect(spokenDuration(en, const Duration(minutes: 1, seconds: 9), ', '), '1 minute, 9 seconds');
      expect(spokenDuration(ar, const Duration(hours: 2), '، '), 'ساعتين');
      expect(spokenBloodType(en, 'AB-'), 'AB negative');
      expect(spokenBloodType(ar, 'O+'), 'O موجب');
    });

    testWidgets('the own card reads its medical facts as sentences', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(
        tester,
        const OwnCardScreen(),
        overrides: [
          selfProfileIdProvider.overrideWith((ref) async => self),
          healthProfileProvider.overrideWith((ref) async => profile),
          pregnanciesOfProvider.overrideWith((ref, _) => Stream.value(const <Pregnancy>[])),
        ],
      );
      await expectAccessible(tester);
      final e = s.strings.emergency;
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(e.a11y_blood('O positive')))), findsOne);
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(e.a11y_allergies('Penicillin')))), findsOne);
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(e.a11y_no_conditions))), findsOne);
      handle.dispose();
    });
  });

  group('Care team', () {
    CareProvider provider(String name, CareProviderType type) => CareProvider(
          id: CareProviderId.value('cp-$name'),
          healthProfileId: self,
          type: type,
          name: name,
          specialty: 'Cardiology',
          phone: '+20 100 000 0001',
          clinic: 'Test Clinic',
          createdAt: DateTime.utc(2026),
        );

    testWidgets('a populated care team', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        const CareTeamScreen(),
        overrides: [
          careTeamProvider.overrideWith(
            (ref) => Stream.value([
              provider('Dr. Test', CareProviderType.doctor),
              provider('Test Lab', CareProviderType.lab),
            ]),
          ),
        ],
      );
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  group('Care directory', () {
    // Invented places, in Alexandria (inside coverage).
    const here = LatLng(31.2001, 29.9187);
    const pharmacy = CareEntity(
      id: 'p-1',
      type: CareEntityType.pharmacy,
      position: here,
      name: (en: 'Test Pharmacy', ar: 'صيدلية تجريبية'),
      addr: (en: '1 Test Street', ar: '١ شارع تجريبي'),
      hours: '',
      distance: '0.4 km',
      rating: '',
      phone: '+20 100 000 0002',
    );

    /// Tests have no network: every tile fails to load. Those are the tile
    /// images, not the screen under test.
    void quietTiles() {
      final report = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.library != 'image resource service') report?.call(d);
      };
      addTearDown(() => FlutterError.onError = report);
    }

    List<Override> directory(List<CarePin> pins) => [
          deviceLocationProvider.overrideWith((ref) async => (position: here, issue: null)),
          carePinsProvider.overrideWith((ref) async => CarePinResults.fresh(pins)),
          careDirectoryProvider.overrideWith((ref) async => const CareResults.fresh([pharmacy])),
        ];

    Future<CareStrings> pumpMap(WidgetTester tester, List<CarePin> pins) async {
      quietTiles();
      final s =
          await pump(tester, const MapScreen(), settle: false, size: const Size(402, 844), overrides: directory(pins));
      await tester.pump(const Duration(milliseconds: 100));
      return s.strings.care;
    }

    testWidgets('a pin says what kind of place it is; the tiles are not read', (tester) async {
      final handle = tester.ensureSemantics();
      final c = await pumpMap(tester, [CarePin.of(pharmacy)]);
      expect(find.bySemanticsLabel(c.map_a11y_canvas), findsOne);
      expect(
        tester.getSemantics(find.bySemanticsLabel(c.map_a11y_pin(CareEntityType.pharmacy.label(c)))),
        isSemantics(isButton: true, hasTapAction: true),
      );
      // The list is the way to the same places by name.
      expect(find.bySemanticsLabel(c.map_list), findsOne);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('the map: no flutter_map logo, named buttons, and Back closes the type menu', (tester) async {
      final handle = tester.ensureSemantics();
      final c = await pumpMap(tester, [CarePin.of(pharmacy)]);
      expect(find.bySemanticsLabel(RegExp('flutter_map')), findsNothing);
      expect(find.bySemanticsLabel(c.map_download_a11y), findsOne);
      expect(find.byTooltip(c.map_credits_a11y), findsOne);
      final trigger = find.bySemanticsLabel('${c.map_type_a11y}\n${c.map_all}');
      expect(tester.getSemantics(trigger), isSemantics(isButton: true, hasExpandedState: true, isExpanded: false));
      await tester.tap(trigger);
      await tester.pump(const Duration(milliseconds: 300));
      // The abbreviation is spoken in full.
      expect(find.bySemanticsLabel(c.type_store_a11y), findsOne);
      // Back (the root's PopScope asks OpenMenus first) closes the menu.
      expect(OpenMenus.closeLast(), isTrue);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.bySemanticsLabel(c.type_store_a11y), findsNothing);
      expect(OpenMenus.closeLast(), isFalse);
      handle.dispose();
    });

    testWidgets('a cluster says how many places it holds', (tester) async {
      final handle = tester.ensureSemantics();
      final c = await pumpMap(tester, [
        CarePin.of(pharmacy),
        const CarePin(id: 'p-2', type: CareEntityType.lab, position: here),
      ]);
      expect(
        tester.getSemantics(find.bySemanticsLabel(c.map_a11y_cluster(2))),
        isSemantics(isButton: true, hasTapAction: true, onTapHint: c.map_a11y_zoom),
      );
      handle.dispose();
    });

    testWidgets("opening a pin's card says the place and moves focus to its name", (tester) async {
      final handle = tester.ensureSemantics();
      final sent = captureA11y(tester);
      quietTiles();
      final s = await pump(
        tester,
        const MapScreen(),
        settle: false,
        size: const Size(402, 844),
        overrides: [
          ...directory([CarePin.of(pharmacy)]),
          careEntityProvider.overrideWith((ref, id) async => pharmacy),
        ],
      );
      await tester.pump(const Duration(milliseconds: 100));
      final c = s.strings.care;
      tester.semantics.tap(find.semantics.byLabel(c.map_a11y_pin(CareEntityType.pharmacy.label(c))));
      await tester.pump();
      // Frame by frame, as a phone draws the card rising in.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(spoken(sent), contains(mapPlaceSpoken(s, pharmacy)));
      expect(mapPlaceSpoken(s, pharmacy), 'Test Pharmacy, ${CareEntityType.pharmacy.label(c)}, 0.4 km away');
      final title = tester.getSemantics(find.bySemanticsLabel('Test Pharmacy'));
      expect(title, isSemantics(isHeader: true));
      expect(sent.where((m) => m['type'] == 'focus').map((m) => m['nodeId']), [title.id]);
      handle.dispose();
    });

    testWidgets('the list view', (tester) async {
      quietTiles();
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const MapScreen(), settle: false, overrides: directory(const []));
      await tester.tap(find.text(s.strings.care.map_list));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.bySemanticsLabel(RegExp('Test Pharmacy')), findsOne);
      await expectAccessible(tester);
      handle.dispose();
    });
  });

  group('Walkthrough', () {
    testWidgets('announces which step it is on', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const WalkthroughScreen(), settle: false, size: const Size(480, 900));
      tester.takeException();
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(s.strings.walkthrough.a11y_step(1, 3)))), findsOne);
      handle.dispose();
    });
  });

  group('Family', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    List<Override> family() => [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(user),
          familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
        ];

    PatientAppState familyState() => PatientAppState()..attachFlags(flagsWith({AppFlags.motherChild: true}));

    /// No node anywhere reads as an image.
    void expectNoImages(WidgetTester tester) => expect(
          find.semantics.byPredicate((n) => n.getSemanticsData().flagsCollection.isImage),
          findsNothing,
        );

    testWidgets('an empty family', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const FamilyScreen(), state: familyState(), overrides: family());
      await expectAccessible(tester);
      // The illustration is decorative; its image role took over the text.
      expect(find.semantics.byLabel(RegExp('^${RegExp.escape(s.strings.family.empty_t)}')), findsOne);
      expectNoImages(tester);
      handle.dispose();
    });

    testWidgets('the profile bar names who is shown', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const ProfileBar(family: true), state: familyState(), overrides: family());
      await expectAccessible(tester);
      final f = s.strings.family;
      final bar = find.semantics.byLabel(RegExp('^${RegExp.escape(f.bar_a11y)}'));
      expect(bar.evaluate().single, isSemantics(isButton: true, hasTapAction: true));
      // Not an image (the avatar's), no "Your account", no trailing "Family".
      final label = bar.evaluate().single.label;
      expect(label, isNot(contains(s.strings.home.a11y_self_avatar)));
      expect(label, isNot(endsWith(f.bar_family)));
      expectNoImages(tester);
      handle.dispose();
    });

    testWidgets('the people picker: yourself is one selected button, read without "dot"', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(
        tester,
        Builder(builder: (c) => TextButton(onPressed: () => showProfilePicker(c), child: const Text('open'))),
        state: familyState(),
        overrides: family(),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final f = s.strings.family;
      final you = find.semantics.byLabel(RegExp('${RegExp.escape(f.picker_you_a11y(s.gender))}\$'));
      expect(you.evaluate().single, isSemantics(isButton: true, isSelected: true, hasTapAction: true));
      expectNoImages(tester);
      // The sheet's title is read before its line of explanation.
      final order = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).toList();
      expect(order.indexOf(f.picker_title(s.gender)), lessThan(order.indexOf(f.picker_sub(s.gender))));
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('your accounts: title first, and the signed-in account is one selected node', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(
        tester,
        Builder(builder: (c) => TextButton(onPressed: () => showFamilyAccountSheet(c), child: const Text('open'))),
        state: familyState(),
        overrides: family(),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final f = s.strings.family;
      final order = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).toList();
      expect(order.indexOf(s.strings.common.your_accounts), lessThan(order.indexOf(f.acc_sub)));
      expect(
        find.semantics.byLabel('Jane Doe\n${f.acc_signed_in}').evaluate().single,
        isSemantics(isSelected: true, hasSelectedState: true),
      );
      expectNoImages(tester);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('home: the accounts button is its own node, and the shortcuts are buttons', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const HomeScreen(), state: familyState(), overrides: family(), settle: false);
      final accounts = tester.getSemantics(find.bySemanticsLabel(s.strings.home.a11y_accounts));
      // Only its own name: the greeting beside it had merged in.
      expect(accounts, isSemantics(isButton: true, hasTapAction: true, label: s.strings.home.a11y_accounts));
      final nudge = s.strings.home.nudge_med(s.gender);
      expect(
        find.semantics.byLabel(RegExp('^${RegExp.escape(nudge)}')).evaluate().single,
        isSemantics(isButton: true, hasTapAction: true),
      );
      // Drift's streams keep timers alive until the tree is gone.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      handle.dispose();
    });

    /// Pumps [screen] for a family holding one invented child, "Test Child",
    /// born three years and a bit ago; [screen] gets the child's id.
    Future<PatientAppState> pumpWithChild(WidgetTester tester, Widget Function(HealthProfileId id) screen) async {
      tester.view.physicalSize = const Size(402, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final state = familyState();
      final c = ProviderContainer(
        retry: noProviderRetry,
        overrides: [accountSummaryProvider.overrideWith((ref) async => summary), ...family()],
      );
      addTearDown(c.dispose);
      final now = DateTime.now();
      final kid = (await c.read(saveFamilyMemberUseCaseProvider).add(
                MemberDraft(
                  displayName: 'Test Child',
                  relationship: Relationship.child,
                  dateOfBirth: DateTime(now.year - 3, now.month),
                  sex: Sex.female,
                  bloodType: BloodType.aNegative,
                ),
                userId: user,
                now: now,
              ))
          .value;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: AppScope(
            state: state,
            child: AccentScope(
              accent: state.accent,
              child: MaterialApp(home: Scaffold(body: screen(kid.id))),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('a family with a member', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithChild(tester, (_) => const FamilyScreen());
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets("a member's screen names them by role, not only by name", (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pumpWithChild(tester, (id) => MemberScreen(id: id));
      await expectAccessible(tester);
      final f = s.strings.family;
      expect(find.bySemanticsLabel(RegExp(RegExp.escape('${f.rel_daughter}, ${f.age_years(3)}'))), findsOne);
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(s.strings.emergency.a11y_blood('A negative')))), findsOne);
      handle.dispose();
    });

    testWidgets("a member's emergency card reads as sentences", (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pumpWithChild(tester, (id) => MemberCardScreen(id: id));
      await expectAccessible(tester);
      final e = s.strings.emergency;
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(e.a11y_blood('A negative')))), findsOne);
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(e.a11y_no_allergies))), findsOne);
      handle.dispose();
    });

    for (final (name, build) in <(String, Widget Function(HealthProfileId))>[
      ('vaccinations', (id) => VaccinationsScreen(id: id)),
      ('adding a vaccination', (id) => AddVaccinationScreen(id: id)),
      ('growth', (id) => GrowthScreen(id: id)),
    ]) {
      testWidgets("a child's $name", (tester) async {
        final handle = tester.ensureSemantics();
        await pumpWithChild(tester, build);
        await expectAccessible(tester);
        handle.dispose();
      });
    }

    testWidgets('a confirm sheet in Arabic reads its title before a shorter body', (tester) async {
      final handle = tester.ensureSemantics();
      final state = PatientAppState()..setLang(LanguageCode.ar);
      final c = state.strings.common;
      // Far shorter than the title: its centre sits nearer the right (start)
      // edge, and geometry alone sorted it first.
      const body = 'نعم';
      await pump(
        tester,
        Directionality(
          textDirection: TextDirection.rtl,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FamilyConfirmSheet(title: c.exit_t, body: body, confirmLabel: c.exit_cta),
          ),
        ),
        state: state,
      );
      await expectAccessible(tester);
      expect(tester.getSemantics(find.bySemanticsLabel(c.exit_t)), isSemantics(isHeader: true));
      final order = tester.semantics.simulatedAccessibilityTraversal().map((n) => n.label).toList();
      expect(order.indexOf(c.exit_t), isNonNegative);
      expect(order.indexOf(c.exit_t), lessThan(order.indexOf(body)));
      expect(order.indexOf(body), lessThan(order.indexOf(c.exit_cta)));
      handle.dispose();
    });

    testWidgets('adding a member', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const AddMemberScreen(), state: familyState(), overrides: family());
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('adding a member: the date of birth reads its name and that it is not set', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const AddMemberScreen(), state: familyState(), overrides: family());
      // Name first, in the label: Android reads a `value:` before the label
      // ("Not set, Date of birth"), so none is set.
      expect(
        tester.getSemantics(find.bySemanticsLabel('Date of birth, Not set')),
        isSemantics(isButton: true, hasTapAction: true, value: ''),
      );
      // Not the placeholder "DD / MM / YYYY".
      expect(find.bySemanticsLabel(s.strings.family.f_dob_ph), findsNothing);
      handle.dispose();
    });

    testWidgets('adding a member: the name field carries its label, empty and typed', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const AddMemberScreen(), state: familyState(), overrides: family());
      final label = s.strings.family.f_name;
      final field = find.byType(TextField).first;
      expectNamedField(tester, field, label);
      await tester.enterText(field, 'Test Child');
      await tester.pump();
      expectNamedField(tester, field, label);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('adding a member: Save says the first missing field, and moves on as it is filled', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const AddMemberScreen(), state: familyState(), overrides: family());
      final f = s.strings.family;
      expect(hinted(f.f_a11y_need_name), findsOne);
      await tester.enterText(find.byType(TextField).first, 'Test Child');
      await tester.pump();
      expect(hinted(f.f_a11y_need_name), findsNothing);
      expect(
        find.semantics.byPredicate(
          (n) => [f.f_a11y_need_relation, f.f_a11y_need_dob, f.f_a11y_need_sex].contains(n.getSemanticsData().hint),
        ),
        findsOne,
      );
      handle.dispose();
    });
  });
}
