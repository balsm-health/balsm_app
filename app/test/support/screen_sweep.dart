/// The screen sweep shared by `test/a11y/large_text_test.dart` (every screen at
/// 200% text) and `test/a11y/high_contrast_screens_test.dart` (every screen
/// under Increase Contrast): a harness that pumps one screen with invented data
/// in an in-memory store, and [sweepScreens], the screens and how to reach them.
library;

import 'dart:math' as math;

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/care/ports/care_directory_repository.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/pregnancy/api_pregnancy_guidance.dart';
import 'package:app/balsm_app/pregnancy/profile_pregnancy_babies.dart';
import 'package:app/balsm_app/qr/qr_share_controller.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/screens/care_team_screen.dart';
import 'package:app/balsm_app/screens/family/add_member_screen.dart';
import 'package:app/balsm_app/screens/family/family_screen.dart';
import 'package:app/balsm_app/screens/family/growth_screen.dart';
import 'package:app/balsm_app/screens/family/member_card_screen.dart';
import 'package:app/balsm_app/screens/family/member_screen.dart';
import 'package:app/balsm_app/screens/family/vaccinations_screen.dart';
import 'package:app/balsm_app/screens/home_screen.dart';
import 'package:app/balsm_app/screens/map_screen.dart';
import 'package:app/balsm_app/screens/meds_screen.dart';
import 'package:app/balsm_app/screens/metric_log.dart';
import 'package:app/balsm_app/screens/own_card_screen.dart';
import 'package:app/balsm_app/screens/personal_details.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_screen.dart';
import 'package:app/balsm_app/screens/pregnancy/pregnancy_start_screen.dart';
import 'package:app/balsm_app/screens/prescriptions_screen.dart';
import 'package:app/balsm_app/screens/profile_screen.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart';
import 'package:app/balsm_app/screens/quick_log.dart';
import 'package:app/balsm_app/screens/records_detail.dart';
import 'package:app/balsm_app/screens/records_screen.dart';
import 'package:app/balsm_app/screens/report_flow.dart';
import 'package:app/balsm_app/screens/trends_screen.dart';
import 'package:app/balsm_app/screens/walkthrough_screen.dart';
import 'package:app/balsm_app/shell.dart' show ShellTabBar;
import 'package:app/balsm_app/theme.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:app/balsm_app/widgets/language_pill.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart' show DisclosureAcceptance, DisclosureDao, disclosureDaoProvider;
import 'package:drift/native.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:family/family.dart';
import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:prescriptions/prescriptions.dart';
import 'package:profile/profile.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaccinations/vaccinations.dart';

import 'flag_overrides.dart';

class _MockDisclosureDao extends Mock implements DisclosureDao {}

class _MockOfflineAccountService extends Mock implements OfflineAccountService {}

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

// ── Harness ─────────────────────────────────────────────────────────────────

const _user = UserId.value('u-large-text');
const _self = HealthProfileId.value('hp-large-text');

/// One screen at 200% text: pumps it, scrolls it through, and checks it.
class ScreenHarness {
  ScreenHarness(
    this.tester, {
    required this.size,
    required this.ar,
    this.textScale = largeTextScale,
    this.highContrast = false,
  });

  final WidgetTester tester;
  final Size size;
  final bool ar;

  /// The system text size the screens are pumped at.
  final double textScale;

  /// Whether Increase Contrast is on (`MediaQuery.highContrast`).
  final bool highContrast;

  late final PatientAppState state = _newState();
  late final AppDatabase db;
  late final GlobalKVDataSource kv;
  late final SemanticsHandle _semantics;
  final _errors = <String>[];
  final _truncated = <String>{};
  final _overlaps = <String>{};

  PatientAppState _newState() {
    final s = PatientAppState()..attachFlags(flagsWith({AppFlags.motherChild: true}));
    // Assigned rather than setLang(), which also writes prefs.
    if (ar) s.lang = LanguageCode.ar;
    return s;
  }

  Future<void> setUp() async {
    _semantics = tester.ensureSemantics();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues(const {});
    kv = await SharedPrefsKVDataSource.create();

    _report = FlutterError.onError;
    FlutterError.onError = (d) {
      // Tests have no network: map tiles and remote images fail to load. Those
      // are the images, not the layout under test.
      if (d.library == 'image resource service') return;
      // The error and the line of app code that built the widget at fault.
      final where = d.toString().split('\n').where((l) => l.contains('file:///') && !l.contains('/test/'));
      _errors.add('${d.exceptionAsString().split('\n').first} ${where.take(1).join()}'.trim());
    };
  }

  FlutterExceptionHandler? _report;

  /// Puts the test binding's handler back; before any `expect`, or the binding
  /// reports the swap instead of the failure.
  void restoreErrorHandler() => FlutterError.onError = _report;

  /// The overrides every screen gets: an empty on-device store for this
  /// invented account. [extra] is added on top.
  ProviderContainer container([List<Override> extra = const []]) {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(_user),
        globalKVDataSourceProvider.overrideWithValue(kv),
        userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
        familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
        pregnancyBabiesPortProvider.overrideWith(profilePregnancyBabiesPort),
        contentApiProvider.overrideWithValue(FakeContentApi()),
        pregnancyGuidanceSourceProvider.overrideWith(apiPregnancyGuidanceSource),
        accountSummaryProvider.overrideWith((ref) async => _summary),
        ...extra,
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  late ProviderContainer _container = container();

  /// Pumps [screen] at [textScale] (200% by default). [seeded] is a [container] already holding
  /// data; [overrides] gets a fresh one.
  Future<void> pump(
    Widget screen, {
    List<Override>? overrides,
    ProviderContainer? seeded,
    bool settle = true,
    bool scaffold = true,
  }) async {
    if (overrides != null) _container = container(overrides);
    if (seeded != null) _container = seeded;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: _container,
        child: AppScope(
          state: state,
          child: AccentScope(
            accent: state.accent,
            child: MaterialApp(
              theme: balsmTheme(),
              highContrastTheme: balsmTheme(highContrast: true),
              locale: ar ? const Locale('ar', 'EG') : const Locale('en'),
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: const [Locale('en'), Locale('ar', 'EG')],
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale), highContrast: highContrast),
                child: Directionality(textDirection: state.dir, child: child!),
              ),
              home: scaffold ? Scaffold(body: screen) : screen,
            ),
          ),
        ),
      ),
    );
    await frames(settle: settle);
  }

  /// Pumps a button that opens a sheet, and opens it.
  Future<void> pumpSheet(void Function(BuildContext context) open, {List<Override>? overrides}) async {
    await pump(
      Builder(builder: (c) => Center(child: TextButton(onPressed: () => open(c), child: const Text('open')))),
      overrides: overrides,
    );
    await tester.tap(find.text('open'));
    await frames();
  }

  Future<void> frames({bool settle = true}) async {
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
    _collectTruncated();
  }

  Future<void> tap(Finder f, {bool settle = true}) async {
    // A row below the fold of a lazy list is not built until scrolled to.
    if (f.evaluate().isEmpty) await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(f.first);
    await tester.pump();
    await tester.tap(f.first);
    await frames(settle: settle);
  }

  /// Every text on screen that was cut short, with the line of app code that
  /// built it.
  ///
  /// A field's placeholder counts too: a hint can carry a rule ("At least 8
  /// characters") that the field's label does not repeat.
  void _collectTruncated() {
    _collectOverlaps();
    for (final e in find.byType(RichText, skipOffstage: false).evaluate()) {
      final p = e.renderObject;
      if (p is! RenderParagraph || !p.hasSize || !p.attached) continue;
      final text = p.text.toPlainText();
      // Icon glyphs are one-character paragraphs in a fixed box.
      if (text.trim().length < 2) continue;
      // Measured a pixel wider, so a line that fits exactly is not taken for a wrap.
      final clipped = p.size.height + 1 < p.getMaxIntrinsicHeight(p.size.width + 1);
      // A word wider than its box is split across lines mid-word ("Profi/le").
      // Counted where a reflow can fix it: the word fits the screen's content
      // width but the layout squeezed it into a narrow column (under 60% of the
      // screen). A heading that keeps most of the width beside a back button
      // can still break a long word on a 320pt phone; so can a web address.
      final word = p.getMinIntrinsicWidth(double.infinity);
      final split = word > p.size.width + 1 &&
          word <= size.width - 40 &&
          p.size.width < size.width * 0.6 &&
          !text.startsWith('http');
      if (p.didExceedMaxLines || clipped || split) {
        final source = debugTransformDebugCreator([DiagnosticsDebugCreator(DebugCreator(e))])
            .map((n) => n.toStringDeep())
            .join(' ')
            .split(RegExp(r'\s'))
            .where((w) => w.contains('file:///'))
            .take(1)
            .join();
        // A package's own text (the map's attribution) is not ours to lay out.
        if (source.contains('.pub-cache')) continue;
        final where = source.split('/lib/').last;
        final how = p.didExceedMaxLines
            ? 'ellipsised'
            : clipped
                ? 'clipped'
                : 'split mid-word';
        _truncated.add('"$text" ($how, ${p.size}) $where');
      }
    }
  }

  /// Text the corner language pill sits on: a floating control over the
  /// screen's own text (the welcome title scrolling under the pill at large
  /// text). Only the part of a text inside its scroll viewport counts.
  void _collectOverlaps() {
    final pills = find.byType(LanguagePill).evaluate().toList();
    if (pills.isEmpty) return;
    final pill = pills.first;
    final box = pill.renderObject! as RenderBox;
    if (!box.hasSize || !box.attached) return;
    final pillRect = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
    final inPill = find.descendant(of: find.byWidget(pill.widget), matching: find.byType(RichText)).evaluate().toSet();
    find
        .byType(RichText)
        .evaluate()
        .where((e) => !inPill.contains(e))
        .map((e) => (e, e.renderObject))
        .whereType<(Element, RenderParagraph)>()
        .where((r) => r.$2.hasSize && r.$2.attached && r.$2.text.toPlainText().trim().length > 1)
        .forEach(_checkOverlap(pillRect));
  }

  void Function((Element, RenderParagraph)) _checkOverlap(Rect pillRect) => (r) {
        final p = r.$2;
        var rect = MatrixUtils.transformRect(p.getTransformTo(null), Offset.zero & p.size);
        if (RenderAbstractViewport.maybeOf(p) case final RenderBox viewport when viewport.hasSize) {
          rect = rect.intersect(
            MatrixUtils.transformRect(viewport.getTransformTo(null), Offset.zero & viewport.size),
          );
        }
        if (rect.width <= 0 || rect.height <= 0) return;
        final overlap = rect.intersect(pillRect);
        if (overlap.width > 1 && overlap.height > 1) {
          _overlaps.add('"${p.text.toPlainText()}" under the language pill at $pillRect');
        }
      };

  /// Scrolls every vertical list on screen from top to bottom, so rows built
  /// lazily are laid out (and checked) too.
  Future<void> scrollThrough() async {
    for (var step = 0; step < 60; step++) {
      final open = tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .map((s) => s.position)
          .where((p) => p.axis == Axis.vertical && p.hasContentDimensions && p.pixels < p.maxScrollExtent - 1)
          .toList();
      if (open.isEmpty) return;
      for (final p in open) {
        p.jumpTo(math.min(p.pixels + p.viewportDimension * 0.6, p.maxScrollExtent));
      }
      await tester.pump();
      _collectTruncated();
    }
  }

  /// Takes the screen down and lets its timers and queries finish while the
  /// test clock still runs, so the database can close after it.
  Future<void> unmount() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    _semantics.dispose();
  }

  /// Back to the top of every list, then: no layout error, no text cut short
  /// (at large text), and the tap-target guidelines, plus text contrast
  /// unless [textContrast] is false.
  ///
  /// Sweeps that load the app's real faces (see `loadAppFonts`) pass
  /// `textContrast: false` and leave contrast to `contrast_sweep_test.dart`:
  /// `textContrastGuideline` samples the screen at 1× and compares the most
  /// frequent dark and light pixels, and at 1× a real 11–13 pt glyph is mostly
  /// anti-aliased edge. macOS draws those edges darker than Linux, so the same
  /// colors passed locally and failed on CI. In the solid test font every glyph
  /// is a block of the text color, so the ratio is the ink against what is
  /// behind it on any machine.
  Future<void> verify({bool textContrast = true}) async {
    await _settleAtTop();
    expect(_errors, isEmpty, reason: 'layout errors at ${size.width}×${size.height}, text ×$textScale');
    // Cut short is a large-text rule: at the designed size a one-line name
    // ellipsises by design, and at 200% the same text must wrap instead.
    if (textScale >= largeTextScale) {
      expect(_truncated, isEmpty, reason: 'text cut short at ${size.width}×${size.height}, text ×$textScale');
    }
    expect(
      _overlaps,
      isEmpty,
      reason: 'text under a floating control at ${size.width}×${size.height}, text ×$textScale',
    );
    if (textContrast) await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// Back to the top, then text contrast alone: for the sweep in the test font,
  /// where text is wider than the real faces, so layout is checked elsewhere.
  Future<void> verifyTextContrast() async {
    await _settleAtTop();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  Future<void> _settleAtTop() async {
    // The guidelines measure what is on screen: back to the top, so no target
    // is half scrolled out of view.
    for (final p in tester.stateList<ScrollableState>(find.byType(Scrollable)).map((s) => s.position)) {
      if (p.hasContentDimensions) p.jumpTo(p.minScrollExtent);
    }
    // Long enough for anything the scroll set moving (a fading scroll hint,
    // a collapsing header) to come to rest before pixels are sampled.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// The largest text scale the shell passes through (see `PatientApp`).
const largeTextScale = 2.0;

// ── Fixtures (all invented) ─────────────────────────────────────────────────

const _summary = AccountSummary(
  id: _user,
  handle: 'jane_doe',
  displayName: 'Jane Doe',
  countryCode: 'EG',
  preferredLanguage: 'en',
  deletionState: 'ACTIVE',
);

final _at = DateTime(2025);
final _now = DateTime.now();
DateTime _today(int h, int m) => DateTime(_now.year, _now.month, _now.day, h, m);

final _profile = HealthProfile(
  id: _self,
  userId: _user,
  bloodType: BloodType.oPositive,
  allergies: [
    Allergy(
      id: const AllergyId.value('alg-1'),
      healthProfileId: _self,
      name: 'Penicillin',
      severity: 'severe',
      isControlledSubstance: false,
      createdAt: _at,
    ),
  ],
  conditions: const [],
  emergencyContacts: [
    EmergencyContact(
      id: const EmergencyContactId.value('ec-1'),
      healthProfileId: _self,
      name: 'John Doe',
      phone: '+20 100 000 0000',
      relation: 'Friend',
      isPrimary: true,
      createdAt: _at,
    ),
  ],
  updatedAt: _at,
  displayName: 'Jane Doe',
);

/// A week of readings, newest first as the store gives them.
List<CheckIn> _week() => List.generate(
      7,
      (d) => CheckIn(
        id: CheckInId.value('chk-$d'),
        healthProfileId: _self,
        recordedAt: DateTime(_now.year, _now.month, _now.day - d, 9),
        mood: Mood(d % 5 + 1),
        painLevel: PainLevel(d % 4),
        painSites: const {},
        symptoms: d == 0 ? {SymptomId.headache} : const {},
        vitals: Vitals(
          systolic: 150 + d,
          diastolic: 85,
          glucoseFasting: 98 + d,
          spo2: 97,
          heartRate: 72,
          weightKg: double.parse((70.4 + d * 0.1).toStringAsFixed(1)),
        ),
      ),
    );

Medication _med(String id, String name, {bool controlled = false, String? dose}) => Medication(
      id: MedicationId.value(id),
      userId: _user,
      name: name,
      doseAmount: dose,
      isControlled: controlled,
      scheduleType: ScheduleType.daily,
      scheduleConfig: const ScheduleConfig(times: ['08:00', '20:00']),
      startDate: DateTime(2026),
    );
final Medication _alpha = _med('med-a', 'Testamol Extended Release', dose: '500 mg twice daily with food');
final Medication _beta = _med('med-b', 'Placebex', controlled: true);

DoseEvent _logged(Medication m, DateTime t, DoseOutcome o) => DoseEvent(
      id: DoseEventId.value('ev-${m.id.value}-${t.hour}'),
      medicationId: m.id,
      scheduledAt: t,
      recordedAt: t,
      outcome: o,
    );

List<TodayDose> _doses() => [
      TodayDose(
        medication: _alpha,
        scheduledAt: _today(8, 0),
        event: _logged(_alpha, _today(8, 0), DoseOutcome.taken),
      ),
      TodayDose(
        medication: _alpha,
        scheduledAt: _today(20, 0),
        event: _logged(_alpha, _today(20, 0), DoseOutcome.skipped),
      ),
      TodayDose(medication: _beta, scheduledAt: _today(23, 30)),
    ];

List<Override> _medsOverrides({bool data = true}) => [
      todayDosesProvider.overrideWith((ref) async => data ? _doses() : const <TodayDose>[]),
      medicationListProvider.overrideWith((ref) => Stream.value(data ? [_alpha, _beta] : const <Medication>[])),
      prescriptionListProvider.overrideWith((ref) => Stream.value(data ? [_clinicRx] : const <Prescription>[])),
      weekAdherenceProvider.overrideWith((ref) async => const WeekAdherence(scheduled: 14, taken: 12)),
    ];

final _clinicRx = Prescription(
  id: const PrescriptionId.value('rx-clinic'),
  userId: _user,
  clinician: 'Dr Example Longname',
  reference: 'REF-0001',
  source: 'clinic',
  issuedAt: DateTime(2026, 7),
  createdAt: DateTime(2026, 7),
  validUntil: DateTime(2099),
  items: const [
    PrescribedItem(name: 'Placebex', dose: '10 mg', notes: 'Take one tablet every morning after breakfast'),
  ],
);

RecordDocument _doc(String id, String title) => RecordDocument(
      id: RecordDocumentId.value(id),
      userId: _user,
      type: RecordType.lab,
      title: title,
      tags: const ['Routine', 'Fasting'],
      takenAt: DateTime.utc(2026, 6, 12),
      createdAt: DateTime.utc(2026, 6, 12),
    );

// Invented places, in Alexandria (inside coverage).
const _here = LatLng(31.2001, 29.9187);
const _pharmacy = CareEntity(
  id: 'p-1',
  type: CareEntityType.pharmacy,
  position: _here,
  name: (en: 'Test Pharmacy', ar: 'صيدلية تجريبية'),
  addr: (en: '1 Test Street, Smouha, Alexandria', ar: '١ شارع تجريبي، سموحة، الإسكندرية'),
  hours: '',
  distance: '0.4 km',
  rating: '',
  phone: '+20 100 000 0002',
);

CareProvider _provider(String name, CareProviderType type) => CareProvider(
      id: CareProviderId.value('cp-$name'),
      healthProfileId: _self,
      type: type,
      name: name,
      specialty: 'Cardiology',
      phone: '+20 100 000 0001',
      clinic: 'Test Clinic',
      createdAt: DateTime.utc(2026),
    );

Future<FamilyMember> _kid(ProviderContainer c) async => (await c.read(saveFamilyMemberUseCaseProvider).add(
          MemberDraft(
            displayName: 'Test Child',
            relationship: Relationship.child,
            dateOfBirth: DateTime(_now.year - 3, _now.month),
            sex: Sex.female,
            bloodType: BloodType.aNegative,
          ),
          userId: _user,
          now: _now,
        ))
    .value;

Widget _metric(CheckInMetric metric, {MetricLogHost host = MetricLogHost.standalone}) => Builder(
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
        child: MetricLog(
          metric: metric,
          s: AppScope.of(context),
          host: host,
          onSave: (_) {},
          onCancel: () {},
        ),
      ),
    );

List<Override> _auth() {
  final disclosure = _MockDisclosureDao();
  when(() => disclosure.watchAcceptance(any(), any())).thenAnswer((_) => Stream<DisclosureAcceptance?>.value(null));
  final offline = _MockOfflineAccountService();
  when(offline.lockout).thenAnswer((_) async => null);
  return [
    disclosureDaoProvider.overrideWithValue(disclosure),
    offlineAccountServiceProvider.overrideWithValue(offline),
  ];
}

List<Override> _careDirectory() => [
      deviceLocationProvider.overrideWith((ref) async => (position: _here, issue: null)),
      carePinsProvider.overrideWith((ref) async => CarePinResults.fresh([CarePin.of(_pharmacy)])),
      careDirectoryProvider.overrideWith((ref) async => const CareResults.fresh([_pharmacy])),
    ];

// ── The screens ─────────────────────────────────────────────────────────────

final sweepScreens = <(String, Future<void> Function(ScreenHarness h))>[
  // Home and logging.
  (
    'home',
    (h) => h.pump(
          const HomeScreen(),
          overrides: [
            checkInHistoryProvider.overrideWith((ref) => Stream.value(_week())),
            ..._medsOverrides(),
            emergencySnapshotReaderProvider.overrideWithValue(
              _Snapshot(EmergencyCardSnapshot(createdAt: _at, bloodType: BloodType.oPositive)),
            ),
          ],
          settle: false,
        ),
  ),
  // MASTER.md Q5: at 200% the labels wrap to two lines and the bar grows.
  ('bottom tab bar', (h) => h.pump(const Column(children: [Spacer(), ShellTabBar()]))),
  ('quick log', (h) => h.pumpSheet(showQuickLog)),
  for (final metric in [
    CheckInMetric.mood,
    CheckInMetric.bloodPressure,
    CheckInMetric.glucose,
    CheckInMetric.weight,
    CheckInMetric.spo2,
    CheckInMetric.heartRate,
    CheckInMetric.pain,
    CheckInMetric.symptoms,
  ])
    ('metric form: ${metric.id}', (h) => h.pump(_metric(metric))),
  ('check-in: symptom checklist', (h) => h.pump(_metric(CheckInMetric.symptoms, host: MetricLogHost.embedded))),
  (
    'check-in: first step',
    (h) => h.pump(
          Builder(builder: (c) => ReportFlow(s: AppScope.of(c))),
          overrides: [trackedCheckInMetricsProvider.overrideWithValue(CheckInMetric.defaultFullCheckup)],
          scaffold: false,
        ),
  ),
  (
    'check-in: medications step',
    (h) async {
      await h.pump(
        Builder(builder: (c) => ReportFlow(s: AppScope.of(c))),
        overrides: [
          trackedCheckInMetricsProvider.overrideWithValue(const [CheckInMetric.mood]),
          medicationListProvider.overrideWith((ref) => Stream.value([_alpha, _beta])),
        ],
        scaffold: false,
      );
      await h.tap(find.byType(MoodCell).at(3));
      await h.tap(find.text(h.state.strings.common.continue_));
    },
  ),
  (
    'check-in: summary',
    (h) => h.pump(
          Builder(builder: (c) => ReportFlow(s: AppScope.of(c), debugShowSummary: true)),
          scaffold: false,
        ),
  ),
  (
    'trends',
    (h) => h.pump(
          const TrendsScreen(),
          overrides: [checkInHistoryProvider.overrideWith((ref) => Stream.value(_week()))],
        ),
  ),
  (
    'records list',
    (h) => h.pump(
          const RecordsScreen(),
          overrides: [
            recordListProvider.overrideWith(
              (ref) => Stream.value([_doc('r1', 'Jane Doe complete blood count panel'), _doc('r2', 'Jane Doe X-ray')]),
            ),
          ],
        ),
  ),
  (
    'record detail',
    (h) {
      final record = _doc('r1', 'Jane Doe complete blood count panel');
      return h.pump(
        RecordDetailScreen(record: record),
        overrides: [recordDocumentProvider(record.id).overrideWith((ref) => Stream.value(record))],
        scaffold: false,
      );
    },
  ),

  // Medications.
  ('meds tab: today', (h) => h.pump(const MedsScreen(), overrides: _medsOverrides())),
  ('meds tab: empty', (h) => h.pump(const MedsScreen(), overrides: _medsOverrides(data: false))),
  (
    'meds tab: add medication',
    (h) async {
      await h.pump(const MedsScreen(), overrides: _medsOverrides(data: false));
      await h.tap(find.bySemanticsLabel(h.state.strings.meds.med_add_title));
    },
  ),
  (
    'meds tab: dose actions',
    (h) async {
      await h.pump(const MedsScreen(), overrides: _medsOverrides());
      await h.tap(find.text('Placebex'));
    },
  ),
  (
    'prescriptions',
    (h) => h.pump(
          const PrescriptionsScreen(),
          overrides: [
            prescriptionListProvider.overrideWith((ref) => Stream.value([_clinicRx])),
          ],
        ),
  ),
  ('prescription detail', (h) => h.pump(PrescriptionDetailScreen(rx: _clinicRx))),

  // Pregnancy and children.
  ('pregnancy: start', (h) => h.pump(const PregnancyStartScreen())),
  (
    'pregnancy: tracker',
    (h) async {
      final c = h.container();
      final self = await c.read(selfProfileIdProvider.future);
      await c.read(startPregnancyUseCaseProvider)(
        motherId: self!,
        dueDate: _now.add(const Duration(days: 110)),
        babyCount: 2,
        now: _now,
        obName: 'Test Doctor',
      );
      await h.pump(const PregnancyScreen(), seeded: c);
    },
  ),
  (
    'vaccinations',
    (h) async {
      final c = h.container();
      final k = await _kid(c);
      DateTime day(int n) => DateTime(_now.year, _now.month, _now.day + n);
      for (final (name, given, next) in [
        ('Test Alpha Conjugate', day(-60), day(10)),
        ('Test Beta', day(-90), day(-5)),
      ]) {
        await c.read(recordVaccinationUseCaseProvider)(
          vaccine: name,
          doseNumber: 1,
          administeredOn: given,
          nextDueOn: next,
          now: _now,
          profileId: k.id,
        );
      }
      await h.pump(VaccinationsScreen(id: k.id), seeded: c);
    },
  ),
  (
    'vaccinations: add',
    (h) async {
      final c = h.container();
      final k = await _kid(c);
      await h.pump(AddVaccinationScreen(id: k.id), seeded: c);
    },
  ),
  (
    'growth',
    (h) async {
      final c = h.container();
      final k = await _kid(c);
      for (final (days, kg, cm) in [(-60, 11.5, 85.0), (-30, 12.0, 88.0)]) {
        await c.read(recordGrowthEntryUseCaseProvider)(
          measuredOn: DateTime(_now.year, _now.month, _now.day + days),
          weightKg: kg,
          heightCm: cm,
          now: _now,
          profileId: k.id,
        );
      }
      await h.pump(GrowthScreen(id: k.id), seeded: c);
    },
  ),

  // Profile and settings.
  ('profile', (h) => h.pump(const ProfileScreen())),
  (
    'profile: language sheet',
    (h) async {
      await h.pump(const ProfileScreen());
      await h.tap(find.text(h.state.strings.profile.p_lang));
    },
  ),
  ('personal details', (h) => h.pump(PersonalDetailsScreen(s: h.state))),
  (
    'medical profile',
    (h) => h.pump(
          MedicalProfileScreen(s: h.state),
          overrides: [healthProfileProvider.overrideWith((ref) async => _profile)],
        ),
  ),
  (
    'privacy & data',
    (h) async {
      final consent = await AnalyticsConsent.load(h.kv);
      final replay = await ReplayConsent.load(h.kv);
      await h.pump(
        PrivacyDataScreen(s: h.state),
        overrides: [
          analyticsConsentProvider.overrideWith((ref) => consent),
          replayConsentProvider.overrideWith((ref) => replay),
        ],
      );
    },
  ),
  ('emergency numbers', (h) => h.pump(EmergencyScreen(s: h.state..country = CountryCode.egypt))),
  ('family: empty', (h) => h.pump(const FamilyScreen())),
  (
    'family: with a member',
    (h) async {
      final c = h.container();
      await _kid(c);
      await h.pump(const FamilyScreen(), seeded: c);
    },
  ),
  (
    'family: member',
    (h) async {
      final c = h.container();
      final k = await _kid(c);
      await h.pump(MemberScreen(id: k.id), seeded: c);
    },
  ),
  (
    'family: member card',
    (h) async {
      final c = h.container();
      final k = await _kid(c);
      await h.pump(MemberCardScreen(id: k.id), seeded: c);
    },
  ),
  ('family: add member', (h) => h.pump(const AddMemberScreen())),
  (
    'care team',
    (h) => h.pump(
          const CareTeamScreen(),
          overrides: [
            careTeamProvider.overrideWith(
              (ref) => Stream.value([
                _provider('Dr. Test Longname', CareProviderType.doctor),
                _provider('Test Laboratory', CareProviderType.lab),
              ]),
            ),
          ],
        ),
  ),
  (
    'map: list mode',
    (h) async {
      await h.pump(const MapScreen(), overrides: _careDirectory(), settle: false);
      await h.tap(find.text(h.state.strings.care.map_list), settle: false);
    },
  ),
  (
    'emergency card',
    (h) => h.pump(
          const OwnCardScreen(),
          overrides: [
            selfProfileIdProvider.overrideWith((ref) async => _self),
            healthProfileProvider.overrideWith((ref) async => _profile),
            pregnanciesOfProvider.overrideWith((ref, _) => Stream.value(const <Pregnancy>[])),
          ],
        ),
  ),
  (
    'emergency QR sheet',
    (h) => h.pumpSheet(
          (c) => openQrShare(c, s: AppScope.of(c), name: 'Jane Doe'),
          overrides: [
            emergencySnapshotReaderProvider.overrideWithValue(
              _Snapshot(
                EmergencyCardSnapshot(
                  createdAt: _at,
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
                      jti: const QrTokenId.value('jti-large-text'),
                      expiresAt: DateTime.now().add(const Duration(hours: 3)),
                      ttlSeconds: 3 * 3600,
                    ),
                    qrUrl: 'https://example.test/e/jti-large-text#k=test',
                  ),
                  remaining: const Duration(hours: 2, minutes: 5),
                ),
              ),
            ),
          ],
        ),
  ),
  // The aura loops forever, so the walkthrough never settles.
  ('walkthrough', (h) => h.pump(const WalkthroughScreen(), settle: false)),

  // Signing in.
  ('auth: welcome', (h) => h.pump(const AuthRouter(), overrides: _auth())),
  (
    'auth: sign in',
    (h) async {
      await h.pump(const AuthRouter(), overrides: _auth());
      await h.tap(find.text(h.state.strings.onboarding.w_signin));
    },
  ),
  (
    'auth: sign up',
    (h) async {
      await h.pump(const AuthRouter(), overrides: _auth());
      await h.tap(find.text(h.state.strings.onboarding.w_create));
    },
  ),
  (
    'auth: device only',
    (h) async {
      await h.pump(const AuthRouter(), overrides: _auth());
      await h.tap(find.text(h.state.strings.onboarding.w_device));
    },
  ),
  (
    'auth: unlock',
    (h) {
      h.state.route = AppRoutes.unlock;
      return h.pump(const AuthRouter(), overrides: _auth());
    },
  ),
];
