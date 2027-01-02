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

/// The first element [parent] finds, or none; [Finder.first] throws when
/// there is none.
class _FirstFound extends ChainedFinder {
  _FirstFound(super.parent);

  @override
  String get description => describeMatch(Plurality.many);

  @override
  String describeMatch(Plurality plurality) => '${parent.describeMatch(plurality)} (the first, if any)';

  @override
  Iterable<Element> filter(Iterable<Element> parentCandidates) => parentCandidates.take(1);
}

// ── Harness ─────────────────────────────────────────────────────────────────

const _user = UserId.value('u-large-text');
const _self = HealthProfileId.value('hp-large-text');

/// A language the sweeps run in: its name in test titles, the app's language
/// and the locale the app is pumped in.
typedef SweepLanguage = ({String name, LanguageCode code, Locale locale});

/// English and Arabic.
const sweepLanguages = <SweepLanguage>[
  (name: 'en', code: LanguageCode.en, locale: Locale('en')),
  (name: 'ar', code: LanguageCode.ar, locale: Locale('ar', 'EG')),
];

/// How a screen is left to come to rest after a pump or a tap.
typedef Wait = Future<void> Function(WidgetTester tester);

/// Until nothing is scheduled.
Future<void> settle(WidgetTester tester) => tester.pumpAndSettle();

/// A frame and 400 ms, for a screen that never settles (a looping animation,
/// a map loading tiles).
Future<void> briefly(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// What the screen under test is put in as the app's home.
typedef Frame = Widget Function(Widget screen);

/// In a bare [Scaffold], for a widget that is part of a page.
Widget inScaffold(Widget screen) => Scaffold(body: screen);

/// As it is, for a screen that brings its own [Scaffold].
Widget asPage(Widget screen) => screen;

/// One screen at 200% text: pumps it, scrolls it through, and checks it.
class ScreenHarness {
  ScreenHarness(
    this.tester, {
    required this.size,
    required this.language,
    this.textScale = largeTextScale,
    this.highContrast = false,
  });

  final WidgetTester tester;
  final Size size;
  final SweepLanguage language;

  /// The system text size the screens are pumped at.
  final double textScale;

  /// Whether Increase Contrast is on (`MediaQuery.highContrast`).
  final bool highContrast;

  late final PatientAppState state = _newState();
  late final AppDatabase db;
  late final GlobalKVDataSource kv;
  late final SemanticsHandle _semantics;
  final _errors = <({String library, String error})>[];
  final _truncated = <String>{};
  final _overlaps = <String>{};

  // The language is assigned rather than set with setLang(), which also writes prefs.
  PatientAppState _newState() => PatientAppState()
    ..attachFlags(flagsWith({AppFlags.motherChild: true}))
    ..lang = language.code;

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
      // The error and the line of app code that built the widget at fault.
      final where = d.toString().split('\n').where((l) => l.contains('file:///') && !l.contains('/test/'));
      _errors.add(
        (library: '${d.library}', error: '${d.exceptionAsString().split('\n').first} ${where.take(1).join()}'.trim()),
      );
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

  /// Pumps [screen] at [textScale] (200% by default) in a fresh [container]
  /// with [overrides], put in the app by [frame] and left to rest by [wait].
  Future<void> pump(
    Widget screen, {
    List<Override> overrides = const [],
    Wait wait = settle,
    Frame frame = inScaffold,
  }) =>
      pumpSeeded(screen, container(overrides), wait: wait, frame: frame);

  /// Pumps [screen] like [pump], in [seeded], a [container] already holding data.
  Future<void> pumpSeeded(
    Widget screen,
    ProviderContainer seeded, {
    Wait wait = settle,
    Frame frame = inScaffold,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: seeded,
        child: AppScope(
          state: state,
          child: AccentScope(
            accent: state.accent,
            child: MaterialApp(
              theme: balsmTheme(ar: state.rtl),
              highContrastTheme: balsmTheme(ar: state.rtl, highContrast: true),
              locale: language.locale,
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: sweepLanguages.map((l) => l.locale),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale), highContrast: highContrast),
                child: Directionality(textDirection: state.dir, child: child!),
              ),
              home: frame(screen),
            ),
          ),
        ),
      ),
    );
    await frames(wait);
  }

  /// Pumps a button that opens a sheet, and opens it.
  Future<void> pumpSheet(void Function(BuildContext context) open, {List<Override> overrides = const []}) async {
    await pump(
      Builder(builder: (c) => Center(child: TextButton(onPressed: () => open(c), child: const Text('open')))),
      overrides: overrides,
    );
    await tester.tap(find.text('open'));
    await frames(settle);
  }

  /// Lets the screen come to rest by [wait], then collects what it shows.
  Future<void> frames(Wait wait) async {
    await wait(tester);
    _collectTruncated();
  }

  /// Taps the first of [f], scrolling the first list down to it. A row below
  /// the fold of a lazy list is not built until scrolled to; one already
  /// built is only brought into view.
  Future<void> tap(Finder f, {Wait wait = settle}) async {
    await tester.scrollUntilVisible(_FirstFound(f), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(f.first);
    await tester.pump();
    await tester.tap(f.first);
    await frames(wait);
  }

  /// Every text on screen that was cut short, with the line of app code that
  /// built it.
  ///
  /// A field's placeholder counts too: a hint can carry a rule ("At least 8
  /// characters") that the field's label does not repeat.
  void _collectTruncated() {
    _collectOverlaps();
    _truncated.addAll(
      _paragraphs(find.byType(RichText, skipOffstage: false))
          .expand((r) => _howCutShort(r.$2).take(1).map((how) => (element: r.$1, paragraph: r.$2, how: how)))
          .map((cut) => (cut: cut, source: _sourceOf(cut.element)))
          // A package's own text (the map's attribution) is not ours to lay out.
          .where((r) => !r.source.contains('.pub-cache'))
          .map(
            (r) => '"${r.cut.paragraph.text.toPlainText()}" (${r.cut.how}, ${r.cut.paragraph.size}) '
                '${r.source.split('/lib/').last}',
          ),
    );
  }

  /// The Arabic on screen in another face than Balsm's Arabic one. No Latin
  /// face has the letters, so the phone's own font steps in.
  Iterable<String> arabicInOtherFaces() => _arabicWhere(
        (style) => ![style.fontFamily, ...?style.fontFamilyFallback].contains(Typo.bodyFace(true).fontFamily),
      );

  /// The Arabic on screen with space between letters, which join.
  Iterable<String> arabicSpacedOut() => _arabicWhere((style) => (style.letterSpacing ?? 0) != 0);

  Iterable<String> _arabicWhere(bool Function(TextStyle style) isWrong) =>
      _paragraphs(find.byType(RichText, skipOffstage: false)).expand(
        (r) => _runs(r.$2.text, const TextStyle()).where((run) => _arabic.hasMatch(run.text) && isWrong(run.style)).map(
              (run) => '"${run.text}" ${run.style.fontFamily} ${run.style.letterSpacing} '
                  '${_sourceOf(r.$1).split('/lib/').last}',
            ),
      );

  static final _arabic = RegExp(r'[\u0620-\u064A]');

  /// Each piece of text in [span] with the whole style it is drawn in.
  static Iterable<({String text, TextStyle style})> _runs(InlineSpan span, TextStyle outer) {
    final style = outer.merge(span.style);
    return [
      if (span case TextSpan(:final text?)) (text: text, style: style),
      if (span case TextSpan(:final children?)) ...children.expand((c) => _runs(c, style)),
    ];
  }

  /// The laid-out paragraphs [f] finds, leaving out icon glyphs (one-character
  /// paragraphs in a fixed box).
  Iterable<(Element, RenderParagraph)> _paragraphs(Finder f) => f
      .evaluate()
      .map((e) => (e, e.renderObject))
      .whereType<(Element, RenderParagraph)>()
      .where((r) => r.$2.hasSize && r.$2.attached && r.$2.text.toPlainText().trim().length > 1);

  /// How [p] was cut short, the first that applies: ellipsised at its
  /// `maxLines`, clipped by a box shorter than its text, or split mid-word.
  Iterable<String> _howCutShort(RenderParagraph p) => [
        ('ellipsised', _ellipsised),
        ('clipped', _clipped),
        ('split mid-word', _splitMidWord),
      ].where((r) => r.$2(p)).map((r) => r.$1);

  bool _ellipsised(RenderParagraph p) => p.didExceedMaxLines;

  // Measured a pixel wider, so a line that fits exactly is not taken for a wrap.
  bool _clipped(RenderParagraph p) => p.size.height + 1 < p.getMaxIntrinsicHeight(p.size.width + 1);

  // A word wider than its box is split across lines mid-word ("Profi/le").
  // Counted where a reflow can fix it: the word fits the screen's content
  // width but the layout squeezed it into a narrow column (under 60% of the
  // screen). A heading that keeps most of the width beside a back button
  // can still break a long word on a 320pt phone; so can a web address.
  bool _splitMidWord(RenderParagraph p) {
    final word = p.getMinIntrinsicWidth(double.infinity);
    return word > p.size.width + 1 &&
        word <= size.width - 40 &&
        p.size.width < size.width * 0.6 &&
        !p.text.toPlainText().startsWith('http');
  }

  /// The first `file:///` location in the creation chain of [e].
  String _sourceOf(Element e) => debugTransformDebugCreator([DiagnosticsDebugCreator(DebugCreator(e))])
      .map((n) => n.toStringDeep())
      .join(' ')
      .split(RegExp(r'\s'))
      .where((w) => w.contains('file:///'))
      .take(1)
      .join();

  /// Text the corner language pill sits on: a floating control over the
  /// screen's own text (the welcome title scrolling under the pill at large
  /// text). Only the part of a text inside its scroll viewport counts.
  void _collectOverlaps() => _overlaps.addAll(
        find
            .byType(LanguagePill)
            .evaluate()
            .take(1)
            .map((pill) => (pill: pill, box: pill.renderObject! as RenderBox))
            .where((p) => p.box.hasSize && p.box.attached)
            .expand((p) => _textUnder(p.pill, _globalRect(p.box))),
      );

  /// Every text [pill] (drawn at [pillRect]) covers, outside the pill itself.
  Iterable<String> _textUnder(Element pill, Rect pillRect) {
    final inPill = find.descendant(of: find.byWidget(pill.widget), matching: find.byType(RichText)).evaluate().toSet();
    return _paragraphs(find.byType(RichText))
        .where((r) => !inPill.contains(r.$1))
        .map((r) => (paragraph: r.$2, rect: _visibleRect(r.$2)))
        .where((r) => r.rect.width > 0 && r.rect.height > 0)
        .map((r) => (paragraph: r.paragraph, overlap: r.rect.intersect(pillRect)))
        .where((r) => r.overlap.width > 1 && r.overlap.height > 1)
        .map((r) => '"${r.paragraph.text.toPlainText()}" under the language pill at $pillRect');
  }

  /// Where [p] is on screen, cut to its scroll viewport when it has one.
  Rect _visibleRect(RenderParagraph p) => [RenderAbstractViewport.maybeOf(p)]
      .whereType<RenderBox>()
      .where((viewport) => viewport.hasSize)
      .map(_globalRect)
      .fold(_globalRect(p), (rect, viewport) => rect.intersect(viewport));

  Rect _globalRect(RenderBox box) => MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

  /// Scrolls every vertical list on screen from top to bottom, so rows built
  /// lazily are laid out (and checked) too. At most 60 steps.
  Future<void> scrollThrough() async {
    for (var step = 0, open = _unfinishedLists(); step < 60 && open.isNotEmpty; step++, open = _unfinishedLists()) {
      for (final p in open) {
        p.jumpTo(math.min(p.pixels + p.viewportDimension * 0.6, p.maxScrollExtent));
      }
      await tester.pump();
      _collectTruncated();
    }
  }

  /// The vertical lists on screen not yet scrolled to their end.
  List<ScrollPosition> _unfinishedLists() => tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .map((s) => s.position)
      .where((p) => p.axis == Axis.vertical && p.hasContentDimensions && p.pixels < p.maxScrollExtent - 1)
      .toList();

  /// Takes the screen down and lets its timers and queries finish while the
  /// test clock still runs, so the database can close after it.
  Future<void> unmount() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    _semantics.dispose();
  }

  /// Back to the top of every list, then no layout error and no text under a
  /// floating control.
  Future<void> verifyLayout() async {
    await _settleAtTop();
    expect(
      // Tests have no network: map tiles and remote images fail to load. Those
      // are the images, not the layout under test.
      _errors.where((e) => e.library != 'image resource service').map((e) => e.error).toList(),
      isEmpty,
      reason: 'layout errors at ${size.width}×${size.height}, text ×$textScale',
    );
    expect(
      _overlaps,
      isEmpty,
      reason: 'text under a floating control at ${size.width}×${size.height}, text ×$textScale',
    );
  }

  /// No text ellipsised, clipped or split mid-word. A large-text rule: at the
  /// designed size a one-line name ellipsises by design, and at 200% the same
  /// text must wrap instead, so only the large-text sweep asks for it.
  void verifyNotCutShort() =>
      expect(_truncated, isEmpty, reason: 'text cut short at ${size.width}×${size.height}, text ×$textScale');

  /// The three tap-target guidelines.
  Future<void> verifyTapTargets() async {
    await _settleAtTop();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  /// Back to the top, then the text contrast guideline, for the sweep drawn in
  /// the solid test font (`contrast_sweep_test.dart`).
  ///
  /// Not run by the sweeps in the app's real faces: `textContrastGuideline`
  /// samples the screen at 1× and compares the most frequent dark and light
  /// pixels, and at 1× a real 11–13 pt glyph is mostly anti-aliased edge.
  /// macOS draws those edges darker than Linux, so the same colors passed
  /// locally and failed on CI. In the solid test font every glyph is a block
  /// of the text color, so the ratio is the ink against what is behind it on
  /// any machine.
  Future<void> verifyTextContrast() async {
    await _settleAtTop();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  // The guidelines measure what is on screen: back to the top, so no target is
  // half scrolled out of view, then long enough for anything the scroll set
  // moving (a fading scroll hint, a collapsing header) to come to rest before
  // pixels are sampled.
  Future<void> _settleAtTop() async {
    final positions = tester.stateList<ScrollableState>(find.byType(Scrollable)).map((s) => s.position);
    for (final p in positions.where((p) => p.hasContentDimensions)) {
      p.jumpTo(p.minScrollExtent);
    }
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

/// A week of readings, newest first as the store gives them; a headache today.
List<CheckIn> _week() => [
      _reading(0, symptoms: {SymptomId.headache}),
      ...List.generate(6, (d) => _reading(d + 1)),
    ];

/// The reading taken [d] days ago.
CheckIn _reading(int d, {Set<SymptomId> symptoms = const {}}) => CheckIn(
      id: CheckInId.value('chk-$d'),
      healthProfileId: _self,
      recordedAt: DateTime(_now.year, _now.month, _now.day - d, 9),
      mood: Mood(d % 5 + 1),
      painLevel: PainLevel(d % 4),
      painSites: const {},
      symptoms: symptoms,
      vitals: Vitals(
        systolic: 150 + d,
        diastolic: 85,
        glucoseFasting: 98 + d,
        spo2: 97,
        heartRate: 72,
        weightKg: double.parse((70.4 + d * 0.1).toStringAsFixed(1)),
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
        entries: [_logged(_alpha, _today(8, 0), DoseOutcome.taken)],
      ),
      TodayDose(
        medication: _alpha,
        scheduledAt: _today(20, 0),
        entries: [_logged(_alpha, _today(20, 0), DoseOutcome.skipped)],
      ),
      TodayDose(medication: _beta, scheduledAt: _today(23, 30)),
    ];

/// Today's doses, two medications and a prescription.
List<Override> _meds() => _medsWith(doses: _doses(), medications: [_alpha, _beta], prescriptions: [_clinicRx]);

/// No doses, medications or prescriptions.
List<Override> _noMeds() => _medsWith(doses: const [], medications: const [], prescriptions: const []);

List<Override> _medsWith({
  required List<TodayDose> doses,
  required List<Medication> medications,
  required List<Prescription> prescriptions,
}) =>
    [
      todayDosesProvider.overrideWith((ref) async => doses),
      medicationListProvider.overrideWith((ref) => Stream.value(medications)),
      prescriptionListProvider.overrideWith((ref) => Stream.value(prescriptions)),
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

/// The walkthrough's second slide.
Future<void> _walkthroughDemo(ScreenHarness h) async {
  await h.pump(const WalkthroughScreen(), wait: briefly);
  await h.tester.tap(find.text(h.state.strings.walkthrough.wt_next));
  await h.frames(briefly);
}

// ── The screens ─────────────────────────────────────────────────────────────

final sweepScreens = <(String, Future<void> Function(ScreenHarness h))>[
  // Home and logging.
  (
    'home',
    (h) => h.pump(
          const HomeScreen(),
          overrides: [
            checkInHistoryProvider.overrideWith((ref) => Stream.value(_week())),
            ..._meds(),
            emergencySnapshotReaderProvider.overrideWithValue(
              _Snapshot(EmergencyCardSnapshot(createdAt: _at, bloodType: BloodType.oPositive)),
            ),
          ],
          wait: briefly,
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
          frame: asPage,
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
        frame: asPage,
      );
      await h.tap(find.byType(MoodCell).at(3));
      await h.tap(find.text(h.state.strings.common.continue_));
    },
  ),
  (
    'check-in: summary',
    (h) => h.pump(
          Builder(builder: (c) => ReportFlow(s: AppScope.of(c), debugShowSummary: true)),
          frame: asPage,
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
        frame: asPage,
      );
    },
  ),

  // Medications.
  ('meds tab: today', (h) => h.pump(const MedsScreen(), overrides: _meds())),
  ('meds tab: empty', (h) => h.pump(const MedsScreen(), overrides: _noMeds())),
  (
    'meds tab: add medication',
    (h) async {
      await h.pump(const MedsScreen(), overrides: _noMeds());
      await h.tap(find.bySemanticsLabel(h.state.strings.meds.med_add_title));
    },
  ),
  (
    'meds tab: dose actions',
    (h) async {
      await h.pump(const MedsScreen(), overrides: _meds());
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
      await h.pumpSeeded(const PregnancyScreen(), c);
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
      await h.pumpSeeded(VaccinationsScreen(id: k.id), c);
    },
  ),
  (
    'vaccinations: add',
    (h) async {
      final c = h.container();
      final k = await _kid(c);
      await h.pumpSeeded(AddVaccinationScreen(id: k.id), c);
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
      await h.pumpSeeded(GrowthScreen(id: k.id), c);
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
      await h.pumpSeeded(const FamilyScreen(), c);
    },
  ),
  (
    'family: member',
    (h) async {
      final c = h.container();
      final k = await _kid(c);
      await h.pumpSeeded(MemberScreen(id: k.id), c);
    },
  ),
  (
    'family: member card',
    (h) async {
      final c = h.container();
      final k = await _kid(c);
      await h.pumpSeeded(MemberCardScreen(id: k.id), c);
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
      await h.pump(const MapScreen(), overrides: _careDirectory(), wait: briefly);
      await h.tap(find.text(h.state.strings.care.map_list), wait: briefly);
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
  ('walkthrough', (h) => h.pump(const WalkthroughScreen(), wait: briefly)),
  ('walkthrough: a day with Balsm', _walkthroughDemo),
  (
    'walkthrough: the demo check-in',
    (h) async {
      await _walkthroughDemo(h);
      await h.tap(find.text(h.state.strings.walkthrough.wt_demo_checkin), wait: briefly);
    },
  ),
  (
    'walkthrough: the demo map',
    (h) async {
      await _walkthroughDemo(h);
      await h.tap(find.text(h.state.strings.walkthrough.wt_demo_nearby), wait: briefly);
    },
  ),
  (
    'walkthrough: your data',
    (h) async {
      await _walkthroughDemo(h);
      await h.tester.tap(find.text(h.state.strings.walkthrough.wt_next));
      await h.frames(briefly);
    },
  ),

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
