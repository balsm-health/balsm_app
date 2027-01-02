import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:app/balsm_app/own_sync/own_sync_move.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_attention.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_cloud_section.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_only_there.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_setup_sheet.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_unlock_sheet.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/widgets/storage_overview.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:family/family.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../own_sync/support/sync_reviews.dart';
import '../own_sync/support/sync_screen.dart';
import '../support/app_fonts.dart';

/// Own-cloud sync as a screen reader and a low-vision user meet it, set up
/// and before, in English and Arabic. Test data is invented.
void main() {
  late SyncSetHeader withoutPassword;
  setUpAll(loadSolidFonts);
  setUpAll(() async => withoutPassword = await SyncSetHeader.create(SyncKeys.generate(), ownerTag: 'me'));

  Widget page(Widget child) => Scaffold(
        backgroundColor: AppColors.cream50,
        body: SingleChildScrollView(padding: const EdgeInsetsDirectional.all(20), child: child),
      );
  Widget sheet(void Function(BuildContext context) open) => Opener(open);

  final own = careForAll.ownFor('test-child', SyncKind.care, isOn: false);
  final everythingWaits = syncing(
    careForAll,
    state: OwnSyncState.needsPassword,
    paused: [(kind: 'care', profile: 'test-child', missing: 12)],
    reviews: [deletedReview, ofAnotherItem],
    unknownProfiles: const [
      UnknownProfile(id: 'cloud-x', card: {'display_name': 'Invented Person'}),
    ],
  );
  final running = syncing(
    careForAll,
    runningIn: drive,
    progress: const SyncProgress(step: SyncStep.sending, done: 200, total: 1000),
  );

  final moving = syncing(
    careForAll,
    inICloud: careForAll,
    moves: const [
      OwnSyncMove(kinds: {SyncKind.care}, profiles: {}, from: {drive: 'set'}, to: {icloud: 'icloud-set'}),
    ],
  );
  void lockedInICloud(RecordingSync sync) => sync.found = (
        copy: FoundCopy(setId: 'set', account: 'account', madeAt: DateTime(2026, 3), header: withoutPassword),
        isMine: true,
        hasOthers: false,
        isUnfinished: false,
      );

  void changedMeanwhile(RecordingSync sync) => sync
    ..fails = const OwnSyncChangedMeanwhileException()
    ..becomes = syncing(careForAll, reviews: [laterReview]);

  // On an iPhone, where iCloud can be chosen.
  final onIPhones = <(String, OwnSync, Widget Function(PatientAppState s), List<String>)>[
    (
      'the editor, moving to iCloud',
      syncing(careForAll, inICloud: emptyPolicy),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'storage.category.care', 'storage.in.icloud', 'storage.in.gdrive'],
    ),
    (
      'the editor, on its way to iCloud',
      moving,
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'storage.category.care'],
    ),
    ('the sheet, two clouds', moving, (s) => sheet((c) => showOwnSyncData(c, s)), ['open']),
    ('turning on iCloud', notSetUp, (s) => sheet((c) => showOwnSyncSetUp(c, s, icloud)), ['open', 'ownSync.agree']),
    ('iCloud, set up', moving, (s) => page(OwnSyncCloudSection(s: s, cloud: icloud)), const []),
    ('Storage & cloud, two clouds', moving, (s) => sheet(showStorageSync), ['open']),
  ];
  final locked = (
    'a copy without a password',
    notSetUp,
    (PatientAppState s) => sheet((c) => showOwnSyncSetUp(c, s, icloud)),
    ['open'],
  );

  // What is opened, then what is tapped to get there.
  final screens = <(String, OwnSync, Widget Function(PatientAppState s), List<String>)>[
    ('the sheet, set up', syncing(own), (s) => sheet((c) => showOwnSyncData(c, s)), ['open']),
    ('the sheet, not set up', notSetUp, (s) => sheet((c) => showOwnSyncData(c, s)), ['open']),
    ('the sheet, running', running, (s) => sheet((c) => showOwnSyncData(c, s)), ['open']),
    (
      'the sheet, two people picked',
      syncing(own),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'ownSync.for.test-self', 'ownSync.for.test-child'],
    ),
    (
      'the editor for two people',
      syncing(own),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'ownSync.for.test-self', 'ownSync.for.test-child', 'storage.category.care'],
    ),
    (
      'the editor, turning off',
      syncing(careForAll),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'storage.category.care', 'storage.in.gdrive'],
    ),
    (
      'the editor, not set up',
      notSetUp,
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'storage.category.care'],
    ),
    (
      'the editor of appointments, which have nothing to sync',
      syncing(careForAll),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'storage.category.appts'],
    ),
    (
      'the editor of Check-ins, with its note about photos',
      syncing(emptyPolicy.all(SyncKind.checkins)),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'storage.category.checkins'],
    ),
    (
      'two versions of a reading and of a check-in',
      syncing(
        careForAll,
        reviews: [
          measureReview('check_in_vitals', const {'systolic': 121, 'diastolic': 79}, const {'glucose_fasting': 91}),
          measureReview('check_in', const {'mood': 0, 'pain_level': 3}, const {'mood': 4, 'note': 'Invented note'}),
        ],
      ),
      (s) => page(OwnSyncAttention(s: s)),
      const [],
    ),
    (
      'a full phone, and what could not be stored',
      syncing(
        careForAll,
        state: OwnSyncState.phoneFull,
        setAside: [
          setAside('a', values: const {'name': 'Invented Pollen'}),
          setAside('b', needsNewerApp: true),
        ],
      ),
      (s) => page(OwnSyncAttention(s: s)),
      const [],
    ),
    (
      'picking kinds',
      syncing(own),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'ownSync.select', 'storage.category.care'],
    ),
    (
      'several kinds changed together',
      syncing(careForAll),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'ownSync.select', 'ownSync.selectAll', 'ownSync.changePicked', 'storage.in.gdrive'],
    ),
    (
      'what was done to several kinds',
      syncing(emptyPolicy),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      [
        'open',
        'ownSync.select',
        'storage.category.care',
        'ownSync.changePicked',
        'storage.in.gdrive',
        'ownSync.save',
      ],
    ),
    (
      'asking about an adult',
      syncing(careForAll),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'ownSync.leftOut'],
    ),
    (
      'the editor, in the wrong account',
      syncing(careForAll, state: OwnSyncState.otherAccount),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'storage.category.care'],
    ),
    (
      'the editor, making two people the same',
      syncing(own),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'ownSync.for.test-self', 'ownSync.for.test-child', 'storage.category.care', 'storage.in.gdrive'],
    ),
    (
      'Storage & cloud, in the wrong account',
      syncing(careForAll, state: OwnSyncState.otherAccount),
      (s) => sheet(showStorageSync),
      ['open'],
    ),
    ('turning on', notSetUp, (s) => sheet((c) => showOwnSyncSetUp(c, s, drive)), ['open', 'ownSync.agree']),
    ('the password', syncing(careForAll), (s) => sheet((c) => showOwnSyncUnlock(c, s, drive)), ['open']),
    ('all that can wait for an answer', everythingWaits, (s) => page(OwnSyncAttention(s: s)), const []),
    (
      'the wrong account',
      syncing(careForAll, state: OwnSyncState.otherAccount),
      (s) => page(OwnSyncAttention(s: s)),
      const [],
    ),
    (
      'someone who became an adult',
      syncing(careForAll, waiting: 'test-child'),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'ownSync.for.test-adult'],
    ),
    (
      'a change that is not saved',
      syncing(careForAll),
      (s) => sheet((c) => showOwnSyncData(c, s)),
      ['open', 'storage.category.care', 'storage.in.gdrive', 'ownSync.back'],
    ),
    ('Storage & cloud, set up', syncing(careForAll), (s) => sheet(showStorageSync), ['open']),
    ('Storage & cloud, not set up', notSetUp, (s) => sheet(showStorageSync), ['open']),
    (
      'space by profile',
      notSetUp,
      (s) => page(StorageOverview(s: s, part: StoragePart.phone)),
      ['storage.phone.for.all'],
    ),
    ('the cloud, set up', syncing(careForAll), (s) => page(OwnSyncCloudSection(s: s, cloud: drive)), const []),
    ('the cloud, not set up', notSetUp, (s) => page(OwnSyncCloudSection(s: s, cloud: drive)), const []),
    (
      'disconnecting',
      syncing(careForAll),
      (s) => page(OwnSyncCloudSection(s: s, cloud: drive)),
      ['ownSync.disconnect'],
    ),
    (
      'files that would be lost',
      syncing(careForAll),
      (s) => sheet(
            (c) => askingAboutFiles(
              c,
              s,
              drive,
              ({required losesFiles}) async => throw const OwnSyncOnlyThereException(files: 3, isAllRead: false),
              canGetFirst: true,
            ),
          ),
      ['open'],
    ),
  ];

  for (final lang in [LanguageCode.en, LanguageCode.ar]) {
    for (final (name, sync, home, taps, variant, prepare) in [
      for (final (name, sync, home, taps) in screens) (name, sync, home, taps, onAndroid, null),
      for (final (name, sync, home, taps) in onIPhones) (name, sync, home, taps, onIPhone, null),
      (locked.$1, locked.$2, locked.$3, locked.$4, onIPhone, lockedInICloud),
      (
        'an answer to what changed meanwhile',
        syncing(careForAll, reviews: [differingReview]),
        (PatientAppState s) => page(OwnSyncAttention(s: s)),
        ['ownSync.card.review.x.1'],
        onAndroid,
        changedMeanwhile
      ),
    ]) {
      group('${lang.value}: $name', () {
        Future<SemanticsHandle> pump(WidgetTester tester, {double textScale = 1, Size? size}) async {
          final handle = tester.ensureSemantics();
          await SyncScreen.pump(
            tester,
            sync,
            usage: const StorageUsage({UsageCategory.labTests: 5 << 20}),
            home: home,
            lang: lang,
            textScale: textScale,
            hasPassword: prepare == null,
            prepare: prepare,
            size: size ?? const Size(390, 2200),
          );
          await Future.forEach(taps, (id) => tapId(tester, id));
          return handle;
        }

        for (final (what, guideline) in [
          ('contrast', textContrastGuideline),
          ('Android tap targets', androidTapTargetGuideline),
          ('iOS tap targets', iOSTapTargetGuideline),
          ('labelled tap targets', labeledTapTargetGuideline),
        ]) {
          testWidgets(what, variant: variant, (tester) async {
            final handle = await pump(tester);
            await expectLater(tester, meetsGuideline(guideline));
            handle.dispose();
          });
        }

        testWidgets('lays out at the largest text on a small phone', variant: variant, (tester) async {
          final handle = await pump(tester, textScale: 2, size: const Size(320, 640));
          expect(tester.takeException(), isNull);
          handle.dispose();
        });
      });
    }
  }

  group('what is promised to a screen reader', () {
    group('the list of adults who have to agree', () {
      final elder = FamilyMember(
        id: const HealthProfileId.value('second-adult'),
        kind: ProfileKind.dependent,
        displayName: 'Testaunt Sample',
        dateOfBirth: DateTime(1950),
      );
      Future<SemanticsHandle> openList(WidgetTester tester, {LanguageCode lang = LanguageCode.en}) async {
        final handle = tester.ensureSemantics();
        await SyncScreen.pump(
          tester,
          syncing(careForAll),
          lang: lang,
          others: [elder],
          home: (s) => sheet((c) => showOwnSyncData(c, s)),
        );
        await tapId(tester, 'open');
        await tapId(tester, 'ownSync.leftOut');
        return handle;
      }

      for (final (what, guideline) in [
        ('contrast', textContrastGuideline),
        ('Android tap targets', androidTapTargetGuideline),
        ('iOS tap targets', iOSTapTargetGuideline),
        ('labelled tap targets', labeledTapTargetGuideline),
      ]) {
        testWidgets('$what, English', (tester) async {
          final handle = await openList(tester);
          await expectLater(tester, meetsGuideline(guideline));
          handle.dispose();
        });
        testWidgets('$what, Arabic', (tester) async {
          final handle = await openList(tester, lang: LanguageCode.ar);
          await expectLater(tester, meetsGuideline(guideline));
          handle.dispose();
        });
      }

      testWidgets('each is a button that says what it does', (tester) async {
        final handle = await openList(tester);
        expect(
          tester.getSemantics(byId('ownSync.agree.second-adult')),
          isSemantics(label: 'Say that Testaunt agrees', isButton: true, hasTapAction: true),
        );
        handle.dispose();
      });
    });

    testWidgets('the chips are a group called "For whom"', (tester) async {
      final handle = tester.ensureSemantics();
      await SyncScreen.pump(tester, syncing(careForAll), home: (s) => sheet((c) => showOwnSyncData(c, s)));
      await tapId(tester, 'open');
      expect(find.bySemanticsLabel('For whom'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the new-profiles switch says what it does', (tester) async {
      final handle = tester.ensureSemantics();
      await SyncScreen.pump(tester, syncing(careForAll), home: (s) => sheet((c) => showOwnSyncData(c, s)));
      await tapId(tester, 'open');
      expect(
        tester.getSemantics(byId('ownSync.newProfiles')),
        isSemantics(
          label: 'Add new profiles automatically. '
              'Profiles you add later follow All profiles. Adults have to agree first',
          hasToggledState: true,
          isToggled: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('someone on this phone can be picked with a button', (tester) async {
      final handle = tester.ensureSemantics();
      await SyncScreen.pump(tester, everythingWaits, home: (s) => page(OwnSyncAttention(s: s)));
      expect(
        tester.getSemantics(byId('ownSync.card.same.cloud-x.test-child')),
        isSemantics(label: 'Yes, Testkid', isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('a question is a heading', (tester) async {
      final handle = tester.ensureSemantics();
      await SyncScreen.pump(tester, everythingWaits, home: (s) => page(OwnSyncAttention(s: s)));
      expect(tester.getSemantics(byId('ownSync.card.password')), isSemantics(isHeader: true));
      handle.dispose();
    });

    testWidgets('leaving someone mixed is said of the tick box', (tester) async {
      final handle = tester.ensureSemantics();
      await SyncScreen.pump(tester, syncing(own), home: (s) => sheet((c) => showOwnSyncData(c, s)));
      await Future.forEach(
        ['open', 'ownSync.for.test-self', 'ownSync.for.test-child', 'storage.category.care'],
        (id) => tapId(tester, id),
      );
      expect(
        tester.getSemantics(byId('storage.in.gdrive')),
        isSemantics(label: 'Google Drive, Synced for some of these profiles'),
      );
      handle.dispose();
    });
  });
}
