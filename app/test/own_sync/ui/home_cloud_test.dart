import 'package:app/balsm_app/own_sync/ui/own_sync_data_sheet.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/storage_locations.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sync_screen.dart';

/// The home cloud: one row for the whole account, and its sheet. Invented
/// data only.
void main() {
  final policy = emptyPolicy.all(SyncKind.medical);

  Future<SyncScreen> open(WidgetTester tester, {SyncPolicy? inDrive}) async {
    final screen = await SyncScreen.pump(
      tester,
      syncing(inDrive ?? policy, inICloud: emptyPolicy),
      home: (s) => Opener((context) => showOwnSyncData(context, s)),
    );
    await tapId(tester, 'open');
    return screen;
  }

  Future<SyncScreen> openHome(WidgetTester tester, {SyncPolicy? inDrive}) async {
    final screen = await open(tester, inDrive: inDrive);
    await tapId(tester, 'storage.category.home');
    return screen;
  }

  String labelOf(WidgetTester tester, String id) => tester.getSemantics(byId(id)).label;

  testWidgets('the row says what is in it', variant: onIPhone, (tester) async {
    await open(tester);
    expect(find.text('Family profiles, basic info, medical profile, settings'), findsOneWidget);
  });

  testWidgets('and is spoken with where it is', variant: onIPhone, (tester) async {
    await open(tester);
    expect(
      labelOf(tester, 'storage.category.home'),
      allOf(startsWith('Home cloud, Family profiles'), contains('Google Drive'), endsWith('Synced 5 min ago')),
    );
  });

  LocIcons iconsOf(WidgetTester tester) => tester.widget<LocIcons>(
        find.descendant(of: byId('storage.category.home'), matching: find.byType(LocIcons)),
      );

  testWidgets('it has the icon of the home cloud, not of the clouds with copies', variant: onIPhone, (tester) async {
    await SyncScreen.pump(
      tester,
      syncing(policy, inICloud: emptyPolicy.all(SyncKind.care)),
      home: (s) => Opener((context) => showOwnSyncData(context, s)),
    );
    await tapId(tester, 'open');
    expect(iconsOf(tester).targets, [StorageTarget.gdrive]);
  });

  testWidgets('and of this device, which has it as well', variant: onIPhone, (tester) async {
    await open(tester);
    expect(iconsOf(tester).hasDevice, isTrue);
  });

  testWidgets('without a home cloud it has the icon of this device only', variant: onIPhone, (tester) async {
    await open(tester, inDrive: emptyPolicy.all(SyncKind.care));
    expect(iconsOf(tester).targets, isEmpty);
  });

  testWidgets('it comes before the records', variant: onIPhone, (tester) async {
    await open(tester);
    expect(
      tester.getTopLeft(byId('storage.category.home')).dy,
      lessThan(tester.getTopLeft(byId('storage.category.labs')).dy),
    );
  });

  testWidgets('records that sync elsewhere take basic info along', variant: onIPhone, (tester) async {
    await open(tester, inDrive: emptyPolicy.all(SyncKind.care));
    expect(find.textContaining('copied with records'), findsOneWidget);
  });

  testWidgets('for one person it cannot be changed', variant: onIPhone, (tester) async {
    await open(tester);
    await tapId(tester, 'ownSync.for.test-self');
    expect(find.text('Whole account · change it in All profiles'), findsOneWidget);
  });

  testWidgets('and is spoken as unavailable', variant: onIPhone, (tester) async {
    await open(tester);
    await tapId(tester, 'ownSync.for.test-self');
    expect(
      tester.getSemantics(byId('storage.category.home')),
      isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false),
    );
  });

  for (final title in ['Whole account', 'Records and history']) {
    testWidgets('"$title" is a heading', variant: onIPhone, (tester) async {
      await open(tester);
      expect(tester.getSemantics(find.text(title)), isSemantics(isHeader: true));
    });
  }

  for (final what in ['Family profiles', 'Basic info', 'Medical profile', 'App settings']) {
    testWidgets('its sheet lists $what', variant: onIPhone, (tester) async {
      await openHome(tester);
      expect(find.text(what), findsOneWidget);
    });
  }

  testWidgets('its clouds are a group, of which one is chosen', variant: onIPhone, (tester) async {
    await openHome(tester);
    expect(tester.getSemantics(byId('storage.in.icloud')), isSemantics(isInMutuallyExclusiveGroup: true));
  });

  testWidgets('iCloud as the home cloud: Android devices are left out', variant: onIPhone, (tester) async {
    await openHome(tester);
    await tapId(tester, 'storage.in.icloud');
    expect(find.textContaining('Android devices won’t get this'), findsOneWidget);
  });

  testWidgets('Google Drive reaches every device', variant: onIPhone, (tester) async {
    await openHome(tester);
    expect(find.textContaining('Android devices won’t get this'), findsNothing);
  });

  group('moving it', () {
    testWidgets('is asked first', variant: onIPhone, (tester) async {
      final screen = await openHome(tester);
      await tapId(tester, 'storage.in.icloud');
      await tapId(tester, 'ownSync.save');
      expect(screen.sync.asked, isEmpty);
    });

    testWidgets('the button says where to', variant: onIPhone, (tester) async {
      await openHome(tester);
      await tapId(tester, 'storage.in.icloud');
      await tapId(tester, 'ownSync.save');
      expect(find.text('Move everything to iCloud'), findsOneWidget);
    });

    testWidgets('and then it moves', variant: onIPhone, (tester) async {
      final screen = await openHome(tester);
      await tapId(tester, 'storage.in.icloud');
      await tapId(tester, 'ownSync.save');
      await tapId(tester, 'ownSync.save');
      expect(screen.sync.asked, ['choose icloud on, off medical for all']);
    });

    testWidgets('another tick asks anew', variant: onIPhone, (tester) async {
      await openHome(tester);
      await tapId(tester, 'storage.in.icloud');
      await tapId(tester, 'ownSync.save');
      await tapId(tester, 'storage.in.icloud');
      expect(find.textContaining('then remove them from the old one'), findsNothing);
    });
  });

  testWidgets('picking kinds says that it is not changed there', variant: onIPhone, (tester) async {
    await open(tester);
    await Future.forEach(['ownSync.select', 'ownSync.selectAll', 'ownSync.changePicked'], (id) => tapId(tester, id));
    expect(find.textContaining('home cloud isn’t changed here'), findsOneWidget);
  });

  for (final guideline in [
    textContrastGuideline,
    androidTapTargetGuideline,
    iOSTapTargetGuideline,
    labeledTapTargetGuideline,
  ]) {
    testWidgets('the list is clear and easy to tap: ${guideline.description}', variant: onIPhone, (tester) async {
      await open(tester);
      await expectLater(tester, meetsGuideline(guideline));
    });

    testWidgets('the question is clear and easy to tap: ${guideline.description}', variant: onIPhone, (tester) async {
      await openHome(tester);
      await tapId(tester, 'storage.in.icloud');
      await tapId(tester, 'ownSync.save');
      await expectLater(tester, meetsGuideline(guideline));
    });
  }
}
