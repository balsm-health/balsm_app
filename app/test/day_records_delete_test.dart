import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/screens/day_records_screen.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:self_report/self_report.dart';

/// `home.jsx` DayRecordsScreen — a reading is deleted from its ⋮ menu, by
/// swiping it, or with Select; each asks first, then stores at once.
///
/// The readings are invented by the test; nothing here is real patient data.
///
/// The screen shows the day from the live store, so every store goes through
/// to a real (in-memory) one; the recorder also keeps what was asked for.
class _Recorder extends RemoveCheckInReadingsUseCase {
  _Recorder(CheckInsDataSource dao) : super(dao: dao);

  final stored = <CheckIn>[];

  @override
  Future<CheckIn?> call(
    CheckInId id,
    Iterable<CheckInMetric> metrics, {
    Future<void> Function(CheckIn emptied)? beforeDelete,
  }) async {
    final left = await super.call(id, metrics, beforeDelete: beforeDelete);
    stored.add(left!);
    return left;
  }
}

/// Holds every store until `gate` completes, so two deletes can be confirmed
/// before the first has reached the store.
class _Gated extends _Recorder {
  _Gated(super.dao);

  final gate = Completer<void>();

  @override
  Future<CheckIn?> call(
    CheckInId id,
    Iterable<CheckInMetric> metrics, {
    Future<void> Function(CheckIn emptied)? beforeDelete,
  }) async {
    await gate.future;
    return super.call(id, metrics, beforeDelete: beforeDelete);
  }
}

void main() {
  final bpOnly = CheckIn(
    id: const CheckInId.value('chk-1'),
    healthProfileId: const HealthProfileId.value('hp-1'),
    recordedAt: DateTime.utc(2026, 7, 24, 9),
    painLevel: PainLevel.none,
    painSites: const {},
    symptoms: const {},
    vitals: const Vitals(systolic: 118, diastolic: 76, glucoseFasting: 95),
  );

  Future<(_Recorder, PatientAppState)> pump(
    WidgetTester tester,
    List<CheckIn> checkIns, {
    bool ar = false,
    _Recorder Function(CheckInsDataSource ds)? recorderFor,
  }) async {
    final state = PatientAppState();
    if (ar) state.setLang(LanguageCode.ar);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final ds = DriftCheckInsDataSource(db, () => const HealthProfileId.value('hp-1'));
    for (final ci in checkIns) {
      await ds.put(ci.id, ci);
    }
    final recorder = recorderFor?.call(ds) ?? _Recorder(ds);
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
          checkInsDataSourceProvider.overrideWithValue(ds),
          removeCheckInReadingsUseCaseProvider.overrideWithValue(recorder),
          currentUserIdProvider.overrideWithValue(const UserId.value('user-1')),
        ],
        child: AppScope(
          state: state,
          // The app sets direction above the navigator (shell.dart), so dialogs
          // and menus follow it too.
          child: MaterialApp(
            builder: (_, child) => Directionality(textDirection: state.dir, child: child!),
            home: DayRecordsScreen(checkIns: checkIns),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (recorder, state);
  }

  Finder value(String text) => find.textContaining(text, findRichText: true);

  Future<void> openMenu(WidgetTester tester, PatientAppState s, String label) async {
    await tester
        .tap(find.byWidgetPredicate((w) => w is RoundBtn && w.semanticLabel == s.strings.common.del_options(label)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.strings.checkin.rec_delete));
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester, PatientAppState s) async {
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(s.strings.common.del)));
    await tester.pumpAndSettle();
  }

  testWidgets('two quick deletes on one check-in both hold: the second does not bring the first back', (tester) async {
    late _Gated gated;
    final (_, s) = await pump(tester, [bpOnly], recorderFor: (ds) => gated = _Gated(ds));

    // The first store is still running when the second delete is confirmed.
    await openMenu(tester, s, s.strings.profile.m_bp);
    await confirm(tester, s);
    await openMenu(tester, s, s.strings.profile.m_glucose);
    await confirm(tester, s);
    gated.gate.complete();
    await tester.pumpAndSettle();

    expect(gated.stored, hasLength(2));
    expect(gated.stored.last.vitals.systolic, isNull, reason: 'the first delete is not undone by the second');
    expect(gated.stored.last.vitals.glucoseFasting, isNull);
  });

  testWidgets('a quick BP log shows no pain row', (tester) async {
    final (_, s) = await pump(tester, [bpOnly]);
    expect(find.text(s.strings.profile.m_pain), findsNothing);
    expect(value('118/76'), findsOne);
  });

  testWidgets('the menu asks first, then stores the delete at once', (tester) async {
    final (recorder, s) = await pump(tester, [bpOnly]);
    await openMenu(tester, s, s.strings.profile.m_bp);

    expect(find.text(s.strings.common.del_title(s.strings.profile.m_bp.toLowerCase())), findsOne);
    expect(recorder.stored, isEmpty);
    await confirm(tester, s);

    expect(value('118/76'), findsNothing);
    expect(find.text(s.strings.common.del_done(s.strings.profile.m_bp)), findsOne);
    expect(recorder.stored.single.vitals.systolic, isNull);
    expect(recorder.stored.single.vitals.glucoseFasting, 95);

    await tester.pump(const Duration(seconds: 3));
    expect(find.text(s.strings.common.del_done(s.strings.profile.m_bp)), findsNothing);
  });

  testWidgets('Cancel keeps the reading and stores nothing', (tester) async {
    final (recorder, s) = await pump(tester, [bpOnly]);
    await openMenu(tester, s, s.strings.profile.m_bp);
    await tester.tap(find.text(s.strings.common.cancel));
    await tester.pumpAndSettle();

    expect(value('118/76'), findsOne);
    expect(recorder.stored, isEmpty);
  });

  testWidgets('a short swipe reveals Delete; a long one asks at once', (tester) async {
    final (recorder, s) = await pump(tester, [bpOnly]);

    await tester.drag(find.text(s.strings.profile.m_glucose), const Offset(-70, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.strings.common.del));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOne);
    await tester.tap(find.text(s.strings.common.cancel));
    await tester.pumpAndSettle();

    await tester.drag(find.text(s.strings.profile.m_bp), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await confirm(tester, s);
    expect(recorder.stored.single.vitals.systolic, isNull);
    expect(recorder.stored.single.vitals.glucoseFasting, 95);
  });

  testWidgets('Select deletes several readings in one store and empties the day', (tester) async {
    final (recorder, s) = await pump(tester, [bpOnly]);
    final c = s.strings.checkin;
    await tester.tap(find.text(s.strings.common.del_select));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.strings.common.del_select_all));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.common.del_selected(2)), findsOne);

    await tester.tap(find.text(s.strings.common.del_n(c.rec_count(2))));
    await tester.pumpAndSettle();
    expect(find.text(s.strings.common.del_title(c.rec_count(2))), findsOne);
    await confirm(tester, s);

    expect(find.text(c.day_empty), findsOne);
    expect(recorder.stored.single.isEmpty, isTrue);
  });

  testWidgets('in Arabic the row swipes the other way', (tester) async {
    final (recorder, s) = await pump(tester, [bpOnly], ar: true);
    await tester.drag(find.text(s.strings.profile.m_bp), const Offset(300, 0));
    await tester.pumpAndSettle();
    await confirm(tester, s);
    expect(find.text(s.strings.common.del_done(s.strings.profile.m_bp)), findsOne);
    expect(recorder.stored.single.vitals.systolic, isNull);
  });

  group('a day with two check-ins', () {
    final morning = CheckIn(
      id: const CheckInId.value('chk-am'),
      healthProfileId: const HealthProfileId.value('hp-1'),
      recordedAt: DateTime(2026, 7, 24, 8, 15),
      painLevel: PainLevel.none,
      painSites: const {},
      symptoms: const {},
      vitals: const Vitals(systolic: 118, diastolic: 76, glucoseFasting: 95),
    );
    final evening = CheckIn(
      id: const CheckInId.value('chk-pm'),
      healthProfileId: const HealthProfileId.value('hp-1'),
      recordedAt: DateTime(2026, 7, 24, 19, 40),
      painLevel: const PainLevel(4),
      painSites: const {},
      symptoms: const {},
      vitals: const Vitals(systolic: 131, diastolic: 84),
    );

    testWidgets('shows every reading, each at its own time', (tester) async {
      final (_, s) = await pump(tester, [morning, evening]);
      expect(value('118/76'), findsOne);
      expect(value('131/84'), findsOne);
      expect(find.text(s.strings.profile.m_pain), findsOne);
      expect(find.text(s.strings.profile.m_bp), findsNWidgets(2));
    });

    testWidgets('Select across both stores each check-in once', (tester) async {
      final (recorder, s) = await pump(tester, [morning, evening]);
      final c = s.strings.checkin;
      await tester.tap(find.text(s.strings.common.del_select));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.strings.common.del_select_all));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.strings.common.del_n(c.rec_count(4))));
      await tester.pumpAndSettle();
      await confirm(tester, s);

      expect(find.text(c.day_empty), findsOne);
      expect(recorder.stored.map((x) => x.id.value), ['chk-am', 'chk-pm']);
      expect(recorder.stored.every((x) => x.isEmpty), isTrue);
    });

    testWidgets('deleting one reading leaves the other check-in alone', (tester) async {
      final (recorder, s) = await pump(tester, [morning, evening]);
      await tester.drag(find.text(s.strings.profile.m_pain), const Offset(-300, 0));
      await tester.pumpAndSettle();
      await confirm(tester, s);

      expect(recorder.stored.single.id.value, 'chk-pm');
      expect(recorder.stored.single.reportsPain, isFalse);
      expect(value('131/84'), findsOne);
      expect(value('118/76'), findsOne);
    });
  });

  group('the day follows the store', () {
    testWidgets('a reading stored while the screen is open shows up', (tester) async {
      final (recorder, _) = await pump(tester, [bpOnly]);
      final later = CheckIn(
        id: const CheckInId.value('chk-2'),
        healthProfileId: const HealthProfileId.value('hp-1'),
        recordedAt: DateTime.utc(2026, 7, 24, 10),
        painLevel: PainLevel.none,
        painSites: const {},
        symptoms: const {},
        vitals: const Vitals(systolic: 125, diastolic: 82),
      );
      await recorder.dao.put(later.id, later);
      await tester.pumpAndSettle();
      expect(value('125/82'), findsOne);
      expect(value('118/76'), findsOne);
    });

    test('only that day, oldest first', () {
      CheckIn at(String id, DateTime t) => CheckIn(
            id: CheckInId.value(id),
            healthProfileId: const HealthProfileId.value('hp-1'),
            recordedAt: t,
            painLevel: PainLevel.none,
            painSites: const {},
            symptoms: const {},
            vitals: Vitals.empty,
          );
      final shown = checkInsOnDay(
        [at('pm', DateTime(2026, 7, 24, 20)), at('next', DateTime(2026, 7, 25, 8)), at('am', DateTime(2026, 7, 24, 7))],
        DateTime(2026, 7, 24),
      );
      expect(shown.map((c) => c.id.value), ['am', 'pm']);
    });
  });
}
