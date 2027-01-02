import 'dart:async';

import 'package:app/balsm_app/own_sync/private_screen.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_cloud_section.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_setup_sheet.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_show_code_sheet.dart';
import 'package:app/balsm_app/own_sync/ui/own_sync_unlock_sheet.dart';
import 'package:app/balsm_app/widgets/qr_viewfinder.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../support/app_fonts.dart';
import '../support/sync_screen.dart';

/// "Add another phone": the code on the phone that syncs, and scanning or
/// typing it on the one that joins. Every code here is invented.
void main() {
  setUpAll(loadSolidFonts);
  late RecordingScreen phone;
  setUp(() => phone = RecordingScreen());

  /// The scanner's channels; [answer] is what it says of the permission.
  void camera({int answer = 1}) {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = 'dev.steenbakker.mobile_scanner/scanner';
    messenger.setMockMethodCallHandler(
      const MethodChannel('$channel/method'),
      (call) async => {'state': answer, 'request': false}[call.method],
    );
    for (final name in ['$channel/event', '$channel/deviceOrientation']) {
      messenger.setMockStreamHandler(EventChannel(name), MockStreamHandler.inline(onListen: (_, __) {}));
    }
  }

  void noCamera() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = 'dev.steenbakker.mobile_scanner/scanner';
    messenger.setMockMethodCallHandler(const MethodChannel('$channel/method'), null);
    for (final name in ['$channel/event', '$channel/deviceOrientation']) {
      messenger.setMockStreamHandler(EventChannel(name), null);
    }
  }

  Future<SyncScreen> showing(
    WidgetTester tester, {
    LanguageCode lang = LanguageCode.en,
    double textScale = 1,
    Size size = const Size(390, 1500),
    bool isShown = true,
  }) async {
    final screen = await SyncScreen.pump(
      tester,
      syncing(careForAll),
      lang: lang,
      textScale: textScale,
      size: size,
      overrides: [privateScreenProvider.overrideWithValue(phone)],
      home: (s) => Opener((context) => showOwnSyncCode(context, s, drive)),
    );
    await tapId(tester, 'open');
    await Future.forEach([if (isShown) 'ownSync.code.show'], (id) => tapId(tester, id));
    return screen;
  }

  void leave(WidgetTester tester) =>
      [AppLifecycleState.inactive, AppLifecycleState.hidden].forEach(tester.binding.handleAppLifecycleStateChanged);
  void comeBack(WidgetTester tester) =>
      [AppLifecycleState.inactive, AppLifecycleState.resumed].forEach(tester.binding.handleAppLifecycleStateChanged);

  group('the code', () {
    testWidgets('is not there before the phone was unlocked', (tester) async {
      await showing(tester, isShown: false);
      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets('is shown once it was', (tester) async {
      await showing(tester);
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets('is kept out of pictures', (tester) async {
      await showing(tester);
      expect(phone.isHidden, isTrue);
    });

    for (final (answer, said) in [
      (LockAnswer.refused, 'The phone wasn’t unlocked, so the code isn’t shown.'),
      (LockAnswer.none, 'This phone has no screen lock'),
    ]) {
      testWidgets('is not made when the lock says: ${answer.name}', (tester) async {
        phone.answer = answer;
        final screen = await showing(tester);
        expect(screen.sync.asked, isEmpty);
      });

      testWidgets('and that is said: ${answer.name}', (tester) async {
        phone.answer = answer;
        await showing(tester);
        expect(find.textContaining(said), findsOneWidget);
      });
    }

    testWidgets('is not made where it cannot be kept out of pictures', (tester) async {
      phone.cannotHide = true;
      final screen = await showing(tester);
      expect(screen.sync.asked, isEmpty);
    });

    testWidgets('is not on the screen as text', (tester) async {
      await showing(tester);
      expect(find.textContaining('0123'), findsNothing);
    });

    testWidgets('is, once the patient cannot scan', (tester) async {
      await showing(tester);
      await tapId(tester, 'ownSync.code.type');
      expect(find.text('0123 4567 89AB CDEF'), findsOneWidget);
    });

    testWidgets('is read out one character at a time', (tester) async {
      await showing(tester);
      await tapId(tester, 'ownSync.code.type');
      expect(
        find.bySemanticsLabel('Type this on the other phone: 0 1 2 3, 4 5 6 7, 8 9 A B, C D E F'),
        findsOneWidget,
      );
    });

    testWidgets('that cannot be made says why', (tester) async {
      await SyncScreen.pump(
        tester,
        syncing(careForAll),
        prepare: (sync) => sync.fails = const SyncOfflineException(),
        overrides: [privateScreenProvider.overrideWithValue(phone)],
        home: (s) => Opener((context) => showOwnSyncCode(context, s, drive)),
      );
      await tapId(tester, 'open');
      await tapId(tester, 'ownSync.code.show');
      expect(find.text('No internet. Nothing was changed.'), findsOneWidget);
    });
  });

  group('the code ends', () {
    final ends = <(String, Future<void> Function(WidgetTester), String)>[
      ('when its time is over', (tester) => tester.pump(kJoinCodeLasts), 'The 5 minutes are over.'),
      (
        'when a picture is taken',
        (tester) async => phone.takePicture(),
        'The screen was captured or recorded, so that code no longer works.'
      ),
      (
        'when Balsm is left',
        (tester) async {
          leave(tester);
          comeBack(tester);
        },
        'You left Balsm'
      ),
    ];
    for (final (moment, end, said) in ends) {
      testWidgets('$moment: it is gone from the screen', (tester) async {
        await showing(tester);
        await end(tester);
        await SyncScreen.settle(tester);
        expect(find.byType(QrImageView), findsNothing);
      });

      testWidgets('$moment: it is taken out of the cloud', (tester) async {
        final screen = await showing(tester);
        await end(tester);
        await SyncScreen.settle(tester);
        expect(screen.sync.asked, ['offer', 'withdraw']);
      });

      testWidgets('$moment: that is said', (tester) async {
        await showing(tester);
        await end(tester);
        await SyncScreen.settle(tester);
        expect(find.textContaining(said), findsOneWidget);
      });
    }

    for (final (moment, end) in [
      ('a picture', (WidgetTester tester) => phone.takePicture()),
      (
        'Balsm was left',
        (WidgetTester tester) {
          leave(tester);
          comeBack(tester);
        }
      ),
    ]) {
      testWidgets('$moment, but it cannot be taken out of the cloud: it is not said to be over', (tester) async {
        final screen = await showing(tester);
        screen.sync.canWithdraw = false;
        end(tester);
        await SyncScreen.settle(tester);
        expect(find.textContaining('no longer works'), findsNothing);
      });

      testWidgets('$moment, but it cannot be taken out of the cloud: how long it works is said', (tester) async {
        final screen = await showing(tester);
        screen.sync.canWithdraw = false;
        end(tester);
        await SyncScreen.settle(tester);
        expect(find.textContaining('It still works until'), findsOneWidget);
      });

      testWidgets('$moment: nothing is said to be over before it is', (tester) async {
        final screen = await showing(tester);
        final taking = screen.sync.holds = Completer();
        end(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('no longer works'), findsNothing);
        taking.complete();
        await SyncScreen.settle(tester);
      });
    }

    testWidgets('and what is said when it cannot meets the contrast', (tester) async {
      final screen = await showing(tester);
      screen.sync.canWithdraw = false;
      phone.takePicture();
      await SyncScreen.settle(tester);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });

    testWidgets('with the sheet', (tester) async {
      final screen = await showing(tester);
      await tapId(tester, 'ownSync.code.done');
      expect(screen.sync.asked, ['offer', 'withdraw']);
    });

    testWidgets('and the screen may be in pictures again', (tester) async {
      await showing(tester);
      await tapId(tester, 'ownSync.code.done');
      expect(phone.isHidden, isFalse);
    });

    testWidgets('before it is shown when the screen is being recorded', (tester) async {
      final screen = await showing(tester, isShown: false);
      final making = screen.sync.holds = Completer();
      await tapId(tester, 'ownSync.code.show');
      phone.takePicture();
      await tester.pump();
      making.complete();
      await SyncScreen.settle(tester);
      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets('before it is shown when Balsm was left meanwhile', (tester) async {
      final screen = await showing(tester, isShown: false);
      final making = screen.sync.holds = Completer();
      await tapId(tester, 'ownSync.code.show');
      leave(tester);
      making.complete();
      await SyncScreen.settle(tester);
      comeBack(tester);
      await SyncScreen.settle(tester);
      expect(find.byType(QrImageView), findsNothing);
    });
  });

  group('the way there', () {
    Future<void> cloud(WidgetTester tester, {PrivateScreen? lock, OwnSyncState state = OwnSyncState.synced}) =>
        SyncScreen.pump(
          tester,
          syncing(careForAll, state: state),
          overrides: [privateScreenProvider.overrideWithValue(lock)],
          home: (s) => Scaffold(body: SingleChildScrollView(child: OwnSyncCloudSection(s: s, cloud: drive))),
        );

    testWidgets('is with the cloud that syncs', (tester) async {
      await cloud(tester, lock: phone);
      expect(byId('ownSync.addPhone'), findsOneWidget);
    });

    testWidgets('is not where there is no phone lock to ask for', (tester) async {
      await cloud(tester);
      expect(byId('ownSync.addPhone'), findsNothing);
    });

    testWidgets('is not on a phone that cannot open the copy itself', (tester) async {
      await cloud(tester, lock: phone, state: OwnSyncState.needsPassword);
      expect(byId('ownSync.addPhone'), findsNothing);
    });
  });

  group('on the phone that joins', () {
    void found(RecordingSync sync) => sync
      ..found = (
        copy: FoundCopy(
          setId: 'set',
          account: 'account',
          madeAt: DateTime(2026, 3),
          header: const SyncSetHeader(keyCheck: 'check', ownerTag: 'me'),
        ),
        isMine: true,
        hasOthers: false,
        isUnfinished: false,
      )
      ..whatHappens = const JoinPreview(kinds: {SyncKind.care}, arriving: {SyncKind.care: 3}, leaving: {});

    Future<SyncScreen> scanning(
      WidgetTester tester, {
      LanguageCode lang = LanguageCode.en,
      double textScale = 1,
      Size size = const Size(390, 1500),
    }) async {
      final screen = await SyncScreen.pump(
        tester,
        notSetUp,
        prepare: found,
        lang: lang,
        textScale: textScale,
        size: size,
        overrides: [privateScreenProvider.overrideWithValue(phone)],
        home: (s) => Opener((context) => showOwnSyncSetUp(context, s, drive)),
      );
      await tapId(tester, 'open');
      await tapId(tester, 'ownSync.scan');
      return screen;
    }

    Future<String?> scan(WidgetTester tester, String text) async {
      final said = await tester.widget<QrViewfinder>(find.byType(QrViewfinder)).onCode(text);
      await SyncScreen.settle(tester);
      return said;
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(EditableText).last, text);
      await tester.pump();
      await tapId(tester, 'ownSync.code.open');
    }

    testWidgets('scanning the code opens the copy', (tester) async {
      final screen = await scanning(tester);
      await scan(tester, screen.sync.code.qrText);
      expect(find.text('Care team: 3 items come to this phone'), findsOneWidget);
    });

    testWidgets('what is typed is kept out of pictures', (tester) async {
      await scanning(tester);
      expect(phone.isHidden, isTrue);
    });

    testWidgets('and no longer once it is done', (tester) async {
      final screen = await scanning(tester);
      await scan(tester, screen.sync.code.qrText);
      expect(phone.isHidden, isFalse);
    });

    testWidgets('typing it does too', (tester) async {
      await scanning(tester);
      await type(tester, '0123-4567-89ab-cdef');
      expect(find.text('Care team: 3 items come to this phone'), findsOneWidget);
    });

    testWidgets('nothing is joined before the patient agrees', (tester) async {
      final screen = await scanning(tester);
      await scan(tester, screen.sync.code.qrText);
      expect(screen.sync.asked, ['connect', 'open set']);
    });

    testWidgets('another QR code is said to be none of these', (tester) async {
      await scanning(tester);
      expect(await scan(tester, 'https://example.org/t/x#k=y'), 'That isn’t a code from “Add another phone”');
    });

    testWidgets('a code that is used or too old says what to do', (tester) async {
      await scanning(tester);
      await scan(tester, JoinCode.tryParse('0000 0000 0000 0000')!.qrText);
      expect(find.textContaining('make a new one on your other phone.'), findsOneWidget);
    });

    testWidgets('and is tried only once, however long the camera sees it', (tester) async {
      final screen = await scanning(tester);
      final old = JoinCode.tryParse('0000 0000 0000 0000')!.qrText;
      await scan(tester, old);
      await scan(tester, old);
      expect(screen.sync.asked, ['connect', 'open set']);
    });

    testWidgets('a new code that the cloud did not list yet works some seconds later', (tester) async {
      final screen = await scanning(tester);
      screen.sync.fails = const SyncJoinCodeException();
      await scan(tester, screen.sync.code.qrText);
      screen.sync.fails = null;
      await tester.pump(const Duration(seconds: 6));
      await scan(tester, screen.sync.code.qrText);
      expect(find.text('Care team: 3 items come to this phone'), findsOneWidget);
    });

    testWidgets('another code is tried at once after a refused one', (tester) async {
      final screen = await scanning(tester);
      await scan(tester, JoinCode.tryParse('0000 0000 0000 0000')!.qrText);
      await scan(tester, screen.sync.code.qrText);
      expect(find.text('Care team: 3 items come to this phone'), findsOneWidget);
    });

    for (final (lang, said) in [
      (LanguageCode.en, 'That code no longer works. Make a new one on your other phone.'),
      (LanguageCode.ar, 'لم يعد هذا الرمز يعمل. يلزم إنشاء رمز جديد على هاتفك الآخر.'),
    ]) {
      testWidgets('${lang.value}: a code whose offer is gone asks for a new one', (tester) async {
        final screen = await scanning(tester, lang: lang);
        screen.sync.fails = const SyncJoinOfferGoneException();
        await scan(tester, screen.sync.code.qrText);
        expect(find.text(said), findsOneWidget);
      });
    }

    testWidgets('a good code works after the connection broke', (tester) async {
      final screen = await scanning(tester);
      screen.sync.fails = const SyncOfflineException();
      await scan(tester, screen.sync.code.qrText);
      screen.sync.fails = null;
      await tester.pump(const Duration(seconds: 3));
      await scan(tester, screen.sync.code.qrText);
      expect(find.text('Care team: 3 items come to this phone'), findsOneWidget);
    });

    testWidgets('and is not tried with every picture of the camera', (tester) async {
      final screen = await scanning(tester);
      screen.sync.fails = const SyncOfflineException();
      await scan(tester, screen.sync.code.qrText);
      await scan(tester, screen.sync.code.qrText);
      expect(screen.sync.asked, ['connect', 'open set']);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a refused code can be typed again where the letters were wrong', (tester) async {
      await scanning(tester);
      await type(tester, '0000 0000 0000 0000');
      expect(find.textContaining('Check the letters, or make a new one on your other phone.'), findsOneWidget);
    });

    group('without a camera that may be used', () {
      setUp(() {
        camera(answer: 2);
        addTearDown(noCamera);
      });

      for (final lang in [LanguageCode.en, LanguageCode.ar]) {
        for (final guideline in [
          textContrastGuideline,
          androidTapTargetGuideline,
          iOSTapTargetGuideline,
          labeledTapTargetGuideline,
        ]) {
          testWidgets('${lang.value}: meets ${guideline.description}', (tester) async {
            await scanning(tester, lang: lang);
            await expectLater(tester, meetsGuideline(guideline));
          });
        }

        testWidgets('${lang.value}: lays out at the largest text', (tester) async {
          await scanning(tester, lang: lang, textScale: 2, size: const Size(320, 1500));
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('that is said', (tester) async {
        await scanning(tester);
        expect(find.text('Balsm needs permission to use the camera.'), findsOneWidget);
      });

      testWidgets('nothing says to point it', (tester) async {
        await scanning(tester);
        expect(find.text('Point the camera at the code on your other phone'), findsNothing);
      });

      testWidgets('no line sweeps', (tester) async {
        await scanning(tester);
        expect(find.byKey(const ValueKey('qrScanLine')), findsNothing);
      });

      testWidgets('typing is offered', (tester) async {
        await scanning(tester);
        expect(find.text('You can type the code below instead.'), findsOneWidget);
      });

      testWidgets('typing is offered aloud', (tester) async {
        final handle = tester.ensureSemantics();
        await scanning(tester);
        expect(
          tester.takeAnnouncements().map((a) => a.message),
          contains('Balsm needs permission to use the camera. You can type the code below instead.'),
        );
        handle.dispose();
      });

      testWidgets('nothing says how to hold it', (tester) async {
        final handle = tester.ensureSemantics();
        await scanning(tester);
        tester.takeAnnouncements();
        await tester.pump(scanHintEvery);
        expect(tester.takeAnnouncements(), isEmpty);
        handle.dispose();
      });
    });

    testWidgets('a line sweeps where the camera may be used', (tester) async {
      await scanning(tester);
      expect(find.byKey(const ValueKey('qrScanLine')), findsOneWidget);
    });

    testWidgets('what to point at is below the picture, not on it', (tester) async {
      await scanning(tester);
      final words = tester.getRect(find.text('Point the camera at the code on your other phone'));
      expect(words.top, greaterThanOrEqualTo(tester.getRect(find.byType(MobileScanner)).bottom));
    });

    testWidgets('a code that is too short is not tried', (tester) async {
      await scanning(tester);
      await type(tester, '0123');
      expect(find.text('The code has 16 letters and numbers.'), findsOneWidget);
    });

    testWidgets('the keyboard learns nothing from it', (tester) async {
      await scanning(tester);
      expect(tester.widget<EditableText>(find.byType(EditableText).last).enableIMEPersonalizedLearning, isFalse);
    });

    testWidgets('a phone that lost its key can scan as well', (tester) async {
      final screen = await SyncScreen.pump(
        tester,
        syncing(careForAll, state: OwnSyncState.needsPassword),
        home: (s) => Opener((context) => showOwnSyncUnlock(context, s, drive)),
      );
      await tapId(tester, 'open');
      await tapId(tester, 'ownSync.scan');
      await scan(tester, screen.sync.code.qrText);
      expect(screen.sync.asked, ['open set', 'unlock']);
    });

    for (final lang in [LanguageCode.en, LanguageCode.ar]) {
      for (final guideline in [
        textContrastGuideline,
        androidTapTargetGuideline,
        iOSTapTargetGuideline,
        labeledTapTargetGuideline,
      ]) {
        testWidgets('${lang.value}: scanning meets ${guideline.description}', (tester) async {
          await scanning(tester, lang: lang);
          await expectLater(tester, meetsGuideline(guideline));
        });

        testWidgets('${lang.value}: asking for a new code meets ${guideline.description}', (tester) async {
          final screen = await scanning(tester, lang: lang);
          screen.sync.fails = const SyncJoinOfferGoneException();
          await scan(tester, screen.sync.code.qrText);
          await expectLater(tester, meetsGuideline(guideline));
        });

        testWidgets('${lang.value}: the code meets ${guideline.description}', (tester) async {
          await showing(tester, lang: lang);
          await tapId(tester, 'ownSync.code.type');
          await expectLater(tester, meetsGuideline(guideline));
        });
      }

      testWidgets('${lang.value}: scanning lays out at the largest text', (tester) async {
        await scanning(tester, lang: lang, textScale: 2, size: const Size(320, 1500));
        expect(tester.takeException(), isNull);
      });

      testWidgets('${lang.value}: the code lays out at the largest text', (tester) async {
        await showing(tester, lang: lang, textScale: 2, size: const Size(320, 1500));
        await tapId(tester, 'ownSync.code.type');
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('the picture of the code has a name', (tester) async {
    await showing(tester);
    expect(find.bySemanticsLabel(RegExp('^Code for your other phone')), findsOneWidget);
  });

  group('the lock of the phone', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('balsm/private_screen');
    Future<LockAnswer> answered(Future<Object?> Function() answer) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) => answer());
      return PhonePrivateScreen().unlock('why');
    }

    for (final (said, answer) in [
      ('opened', LockAnswer.opened),
      ('none', LockAnswer.none),
      ('refused', LockAnswer.refused),
      (null, LockAnswer.refused),
    ]) {
      test('$said is ${answer.name}', () async => expect(await answered(() async => said), answer));
    }

    test('an error is no way past it', () async {
      expect(await answered(() async => throw PlatformException(code: 'x')), LockAnswer.refused);
    });

    test('nor is a phone that does not know the question', () async {
      expect(await answered(() async => throw MissingPluginException()), LockAnswer.refused);
    });
  });
}
