import 'package:app/balsm_app/screens/meds_screen.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';

import '../support/sync_screen.dart';

/// Edit medication while another phone changes the medicine: saving the form
/// must never bring back an old amount, or a medicine that was stopped.
/// Invented medicines only.
void main() {
  final med = Medication(
    id: const MedicationId.value('med-x'),
    userId: const UserId.value('test-user'),
    name: 'Inventol',
    doseAmount: '5 mg',
    scheduleType: ScheduleType.daily,
    scheduleConfig: const ScheduleConfig(times: ['08:00']),
    startDate: DateTime(2026, 5, 3),
  );
  late AppDatabase db;
  late DriftMedicationsDataSource source;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    source = DriftMedicationsDataSource(db, () => selfId);
    await source.put(med.id, med);
  });
  tearDown(() => db.close());

  /// Opens the form, lets the other phone's [meanwhile] arrive, types [note]
  /// and saves.
  Future<void> save(
    WidgetTester tester,
    Future<void> Function() meanwhile, {
    Iterable<String> typing = const [],
    LanguageCode lang = LanguageCode.en,
  }) async {
    final screen = await SyncScreen.pump(
      tester,
      syncing(emptyPolicy.all(SyncKind.meds)),
      db: db,
      lang: lang,
      size: const Size(390, 2600),
      home: (_) => const Scaffold(body: MedsScreen()),
    );
    final m = screen.s.strings.meds;
    await tester.tap(find.bySemanticsLabel(RegExp('^Inventol, .*08:00')));
    await SyncScreen.settle(tester);
    await tester.tap(find.text(m.med_edit_title));
    await SyncScreen.settle(tester);
    await meanwhile();
    await Future.forEach(typing, (name) => tester.enterText(find.byType(TextField).first, name));
    await tester.pump();
    await tester.tap(find.text(m.med_save_changes));
    await SyncScreen.settle(tester);
  }

  Future<void> end(WidgetTester tester) => tester.pump(const Duration(seconds: 2));

  Future<void> lowered() => source.put(med.id, med.copyWith(doseAmount: '2 mg'));
  Future<void> stopped() => source.delete(med.id);
  Future<Medication> stored() async => (await source.find(med.id))!;

  testWidgets('a form nobody touched leaves the lower amount', (tester) async {
    await save(tester, lowered);
    await end(tester);
    expect((await stored()).doseAmount, '2 mg');
  });

  testWidgets('a form nobody touched does not start a stopped medicine', (tester) async {
    await save(tester, stopped);
    expect((await stored()).isExpired(), isTrue);
  });

  group('changed on both, the form', () {
    for (final (what, plan) in const [
      ('what is saved now', 'Inventol · 2 mg\nEvery day at 08:00\nFirst day: May 3, 2026\nNo end date'),
      ('what was typed', 'Placebex · 5 mg\nEvery day at 08:00\nFirst day: May 3, 2026\nNo end date'),
    ]) {
      testWidgets('shows $what in full', (tester) async {
        await save(tester, lowered, typing: ['Placebex']);
        expect(find.text(plan), findsOneWidget);
      });
    }

    testWidgets('says what differs', (tester) async {
      await save(tester, lowered, typing: ['Placebex']);
      expect(find.textContaining('What differs: name, amount'), findsOneWidget);
    });

    testWidgets('is announced', (tester) async {
      await save(tester, lowered, typing: ['Placebex']);
      expect(tester.takeAnnouncements(), contains(isAccessibilityAnnouncement('This medicine has changed')));
    });

    testWidgets('keeps what is saved when that is right', (tester) async {
      await save(tester, lowered, typing: ['Placebex']);
      await tapId(tester, 'ownSync.card.medChanged.stored');
      expect(((await stored()).name, (await stored()).doseAmount), ('Inventol', '2 mg'));
    });

    testWidgets('stores what was typed when that is right', (tester) async {
      await save(tester, lowered, typing: ['Placebex']);
      await tapId(tester, 'ownSync.card.medChanged.mine');
      await end(tester);
      expect(((await stored()).name, (await stored()).doseAmount), ('Placebex', '5 mg'));
    });
  });

  group('stopped meanwhile, the form', () {
    testWidgets('asks', (tester) async {
      await save(tester, stopped);
      expect(find.text('This medicine was stopped'), findsOneWidget);
    });

    testWidgets('can leave it stopped', (tester) async {
      await save(tester, stopped);
      await tapId(tester, 'ownSync.card.medChanged.stored');
      expect((await stored()).isExpired(), isTrue);
    });

    testWidgets('can start it again', (tester) async {
      await save(tester, stopped);
      await tapId(tester, 'ownSync.card.medChanged.mine');
      await end(tester);
      expect((await stored()).isExpired(), isFalse);
    });
  });

  for (final lang in [LanguageCode.en, LanguageCode.ar]) {
    for (final (name, guideline) in [
      ('contrast', textContrastGuideline),
      ('Android tap targets', androidTapTargetGuideline),
      ('iOS tap targets', iOSTapTargetGuideline),
      ('tap labels', labeledTapTargetGuideline),
    ]) {
      testWidgets('the question meets $name (${lang.value})', (tester) async {
        await save(tester, lowered, typing: ['Placebex'], lang: lang);
        await expectLater(tester, meetsGuideline(guideline));
      });
    }
  }
}
