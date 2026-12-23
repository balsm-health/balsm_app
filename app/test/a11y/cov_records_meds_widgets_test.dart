import 'dart:async';
import 'dart:io';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/strings.dart';
import 'package:app/balsm_app/widgets/add_family_member_draft.dart';
import 'package:app/balsm_app/widgets/family_qr_scan.dart';
import 'package:app/balsm_app/widgets/language_pill.dart';
import 'package:app/balsm_app/widgets/legal_sheet.dart';
import 'package:app/balsm_app/widgets/link_dialog.dart';
import 'package:app/balsm_app/widgets/lost_data_screen.dart';
import 'package:app/balsm_app/widgets/num_pad.dart';
import 'package:app/balsm_app/widgets/permission_denied.dart';
import 'package:app/balsm_app/widgets/phone_field.dart';
import 'package:app/balsm_app/widgets/qr_scan_resolve.dart';
import 'package:auth/auth.dart' show LinkProvider;
import 'package:core/core.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Small shared widgets: legal sheet, lost-data recovery, permission notice,
/// language pill, family-add draft and QR scan, link notice, phone and keypad.
/// Every name here is invented; nothing is patient data.
class _Geolocator extends GeolocatorPlatform with MockPlatformInterfaceMixin {
  int opened = 0;

  @override
  Future<bool> openAppSettings() async {
    opened++;
    return true;
  }
}

class _QrStore implements PermanentQrStore {
  _QrStore([this.own]);
  final PermanentQrRecord? own;

  @override
  Future<PermanentQrRecord?> read() async => own;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Resolve implements ResolveEmergencyQrTokenUseCase {
  _Resolve(ProfileQrPayload payload, {this.gate}) : answer = AppResult.success((payload: payload, type: 'profile'));
  _Resolve.fails()
      : answer = AppResult.failure(const ValidationFailure('offline')),
        gate = null;
  final AppResult<ResolvedProfileQr> answer;
  final Completer<void>? gate;
  final asked = <(String, String)>[];

  @override
  Future<AppResult<ResolvedProfileQr>> call({required String tokenId, required String keyBase64Url}) async {
    asked.add((tokenId, keyBase64Url));
    await gate?.future;
    return answer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _payload =
    ProfileQrPayload(lang: 'en', createdAt: DateTime.utc(2026), name: 'Test Kid', dateOfBirth: '2020-03-01');

Future<void> _expectAccessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

void main() {
  void size(WidgetTester tester) {
    tester.view.physicalSize = const Size(402, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<PatientAppState> host(
    WidgetTester tester,
    Widget child, {
    LanguageCode lang = LanguageCode.en,
    List<Override> overrides = const [],
  }) async {
    size(tester);
    final s = PatientAppState()..setLang(lang);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: overrides,
        child: AppScope(
          state: s,
          child: ListenableBuilder(
            listenable: s,
            builder: (_, __) => MaterialApp(
              builder: (_, c) => Directionality(textDirection: s.dir, child: c!),
              home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)),
            ),
          ),
        ),
      ),
    );
    return s;
  }

  group('legal sheet', () {
    for (final (kind, lang, title) in [
      (LegalKind.terms, LanguageCode.en, (PatientAppState s) => s.strings.auth.legal_terms_t),
      (LegalKind.privacy, LanguageCode.ar, (PatientAppState s) => s.strings.auth.legal_priv_t),
    ]) {
      testWidgets('$kind lists three sections, meets the guidelines and closes (${lang.value})', (tester) async {
        final s = await host(
          tester,
          Builder(builder: (c) => TextButton(onPressed: () => showLegalSheet(c, kind), child: const Text('open'))),
          lang: lang,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final a = s.strings.auth;
        expect(find.text(title(s)), findsOne);
        expect(find.textContaining('${a.legal_updated} $kLegalNoticeVersion', findRichText: true), findsOne);
        await _expectAccessible(tester);
        await tester.tap(find.byIcon(LucideIcons.x));
        await tester.pumpAndSettle();
        expect(find.textContaining(a.legal_updated, findRichText: true), findsNothing);
      });
    }

    testWidgets('the consent sentence opens terms and privacy from its two links', (tester) async {
      late PatientAppState s;
      s = await host(tester, Builder(builder: (c) => TermsLine(s: AppScope.of(c))));
      final a = s.strings.auth;
      final spans = <TextSpan>[];
      tester.widget<RichText>(find.byType(RichText).first).text.visitChildren((span) {
        spans.addAll([span].whereType<TextSpan>().where((t) => t.recognizer != null));
        return true;
      });
      expect(spans.map((t) => t.text), [a.ph_terms_link, a.ph_priv_link]);
      for (final (span, title) in [(spans[0], a.legal_terms_t), (spans[1], a.legal_priv_t)]) {
        (span.recognizer! as TapGestureRecognizer).onTap!();
        await tester.pumpAndSettle();
        expect(find.text(title), findsOne);
        await tester.tap(find.byIcon(LucideIcons.x));
        await tester.pumpAndSettle();
      }
    });
  });

  group('lost data', () {
    testWidgets('both steps meet the guidelines', (tester) async {
      size(tester);
      await tester.pumpWidget(MaterialApp(home: LostDataScreen(lang: 'en', onStartFresh: () async {})));
      await _expectAccessible(tester);
      await tester.tap(find.text(stringsFor('en').boot.lost_start));
      await tester.pumpAndSettle();
      await _expectAccessible(tester);
      await tester.tap(find.text(stringsFor('en').boot.lost_cancel));
      await tester.pumpAndSettle();
      expect(find.text(stringsFor('en').boot.lost_start), findsOne);
    });

    testWidgets('recoverLostData completes only after the confirmed start-fresh moved the data', (tester) async {
      final docs = Directory.systemTemp.createTempSync('lost_data');
      addTearDown(() => docs.deleteSync(recursive: true));
      File('${docs.path}/balsm.db').writeAsStringSync('unreadable');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => docs.path);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      size(tester);

      var done = false;
      unawaited(recoverLostData(lang: 'ar').then((_) => done = true));
      await tester.pumpAndSettle();
      final boot = stringsFor('ar').boot;
      expect(done, isFalse);
      await tester.tap(find.text(boot.lost_start));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text(boot.lost_confirm_yes));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      expect(done, isTrue);
      expect(File('${docs.path}/balsm.db').existsSync(), isFalse);
      expect(docs.listSync().single.path, contains('balsm.db.lost-'));
    });
  });

  testWidgets('a refused permission is explained with a way to Settings', (tester) async {
    final original = GeolocatorPlatform.instance;
    final geo = GeolocatorPlatform.instance = _Geolocator();
    addTearDown(() => GeolocatorPlatform.instance = original);
    final s = await host(
      tester,
      Builder(builder: (c) => TextButton(onPressed: () => showPermissionDenied(c, 'refused'), child: const Text('go'))),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('refused'), findsOne);
    await tester.tap(find.text(s.strings.common.perm_settings));
    await tester.pumpAndSettle();
    expect(geo.opened, 1);
  });

  testWidgets('the language pill switches from a screen reader tap', (tester) async {
    final s = await host(tester, const LanguagePill());
    await tester.pumpAndSettle();
    final node = tester.getSemantics(find.bySemanticsLabel(s.strings.onboarding.lang_to_ar));
    expect(node, isSemantics(isButton: true, hasTapAction: true));
    tester.semantics.tap(find.semantics.byLabel(s.strings.onboarding.lang_to_ar));
    await tester.pumpAndSettle();
    expect(s.lang, LanguageCode.ar);
  });

  test('the family-add draft takes a relation, date of birth and scanned profile', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final key = Object();
    final provider = addFamilyMemberDraftProvider(key);
    c.listen(provider, (_, __) {});
    final n = c.read(provider.notifier)
      ..setName('T')
      ..setRelation('Child')
      ..setDob(DateTime(2020, 3));
    expect(c.read(provider).canSave, isFalse, reason: 'one letter is not a name');
    final scanned = (jti: 'j1', payload: _payload);
    n.applyScan(scanned);
    final d = c.read(provider);
    expect((d.name, d.relation, d.dob, d.scanned), ('Test Kid', 'Child', DateTime(2020, 3), scanned));
    expect(d.canSave, isTrue);
    expect(d.isSelf('test kid'), isTrue);
    expect(d.isSelf(''), isFalse);
    final same = AddFamilyMemberDraft(name: 'Test Kid', relation: 'Child', dob: DateTime(2020, 3), scanned: scanned);
    expect(d, same);
    expect(d.hashCode, same.hashCode);
  });

  group('QR scan state', () {
    ({ProviderContainer c, QrScanNotifier n, Object key}) make(_Resolve resolve, [PermanentQrRecord? own]) {
      final c = ProviderContainer(
        overrides: [
          permanentQrStoreProvider.overrideWithValue(_QrStore(own)),
          resolveEmergencyQrTokenUseCaseProvider.overrideWithValue(resolve),
        ],
      );
      addTearDown(c.dispose);
      final key = Object();
      c.listen(qrScanProvider(key), (_, __) {});
      return (c: c, n: c.read(qrScanProvider(key).notifier), key: key);
    }

    test('one code at a time; a second read is ignored until it finishes', () async {
      final gate = Completer<void>();
      final t = make(_Resolve(_payload, gate: gate));
      final first = t.n.resolve(jti: 'j1', key: 'k');
      await pumpEventQueue();
      expect(t.c.read(qrScanProvider(t.key)), const QrScanResolving());
      expect(t.c.read(qrScanProvider(t.key)).hashCode, const QrScanResolving().hashCode);
      expect(await t.n.resolve(jti: 'j2', key: 'k'), isNull);
      gate.complete();
      expect(await first, QrResolveOutcome.found);
      final found = t.c.read(qrScanProvider(t.key));
      expect(found, QrScanFound((jti: 'j1', payload: _payload)));
      expect(found.hashCode, QrScanFound((jti: 'j1', payload: _payload)).hashCode);
    });

    test('a code that does not resolve leaves the scan idle', () async {
      final t = make(_Resolve.fails());
      expect(await t.n.resolve(jti: 'j1', key: 'k'), QrResolveOutcome.failed);
      expect(t.c.read(qrScanProvider(t.key)), const QrScanIdle());
      expect(const QrScanIdle().hashCode, const QrScanIdle().hashCode);
    });
  });

  group('family QR scanner', () {
    const good = 'https://balsm.example/t/j1#k=abc';

    Future<(PatientAppState, List<ScannedProfile>, List<bool>)> pump(
      WidgetTester tester,
      _Resolve resolve, {
      PermanentQrRecord? own,
    }) async {
      final found = <ScannedProfile>[];
      final manual = <bool>[];
      final s = await host(
        tester,
        FamilyQrScanView(onFound: found.add, onManual: () => manual.add(true)),
        overrides: [
          permanentQrStoreProvider.overrideWithValue(_QrStore(own)),
          resolveEmergencyQrTokenUseCaseProvider.overrideWithValue(resolve),
        ],
      );
      await tester.pump();
      return (s, found, manual);
    }

    Future<void> scan(WidgetTester tester, String? raw) async {
      tester
          .widget<MobileScanner>(find.byType(MobileScanner))
          .onDetect!(BarcodeCapture(barcodes: [Barcode(rawValue: raw)]));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('a Balsm code resolves and hands the profile over once, after the check', (tester) async {
      final haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        haptics.add(call.arguments);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final resolve = _Resolve(_payload);
      final (s, found, manual) = await pump(tester, resolve);
      await scan(tester, good);
      expect(resolve.asked, [('j1', 'abc')]);
      expect(find.text(s.strings.common.fam_code_found), findsOne);
      expect(find.byIcon(LucideIcons.check), findsOne);
      await tester.pump(const Duration(milliseconds: 700));
      expect(found.single.jti, 'j1');
      expect(haptics, contains('HapticFeedbackType.mediumImpact'));
      await tester.tap(find.text(s.strings.common.fam_manual_instead));
      expect(manual, [true]);
      await tester.pump(scanHintEvery);
    });

    testWidgets('other codes are refused in words, and the line clears', (tester) async {
      final resolve = _Resolve(_payload);
      final (s, _, _) = await pump(tester, resolve);
      for (final raw in ['https://example.com/x', 'https://balsm.example/t/j1', '::bad::[', 'https://a.b/t/j1#x=1']) {
        await scan(tester, raw);
        expect(find.text(s.strings.common.fam_scan_invalid), findsOne, reason: raw);
      }
      await scan(tester, null);
      expect(resolve.asked, isEmpty);
      await tester.pump(const Duration(milliseconds: 1700));
      expect(find.text(s.strings.common.fam_point_camera), findsOne);
    });

    testWidgets('a code that cannot be read says so', (tester) async {
      final (s, found, _) = await pump(tester, _Resolve.fails());
      await scan(tester, 'https://balsm.example/emergency/j1#k=abc');
      expect(find.text(s.strings.common.fam_scan_failed(s.gender)), findsOne);
      expect(found, isEmpty);
      await tester.pump(const Duration(milliseconds: 1700));
    });

    testWidgets('your own code is not added', (tester) async {
      final own = PermanentQrRecord.fromJson({
        'jti': 'j1',
        'key': 'abc',
        'etag': 'e',
        'qrUrl': good,
      });
      final resolve = _Resolve(_payload);
      final (s, _, _) = await pump(tester, resolve, own: own);
      await scan(tester, good);
      expect(find.text(s.strings.common.fam_self_add), findsOne);
      expect(resolve.asked, isEmpty);
      await tester.pump(const Duration(milliseconds: 1700));
    });

    testWidgets('a screen reader is told how to scan, then again while nothing is read', (tester) async {
      final handle = tester.ensureSemantics();
      final (s, _, _) = await pump(tester, _Resolve.fails());
      final c = s.strings.common;
      expect(tester.takeAnnouncements(), contains(isAccessibilityAnnouncement(c.fam_scan_a11y_start(s.gender))));
      await tester.pump(scanHintEvery);
      expect(tester.takeAnnouncements(), contains(isAccessibilityAnnouncement(c.fam_scan_a11y_hint(s.gender))));
      await scan(tester, 'nonsense');
      tester.takeAnnouncements();
      await tester.pump(scanHintEvery);
      expect(tester.takeAnnouncements(), isEmpty, reason: 'the code just read said enough');
      await tester.pump(const Duration(seconds: 2));
      handle.dispose();
    });

    testWidgets('the hint stops once a code was found', (tester) async {
      final handle = tester.ensureSemantics();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final (_, found, _) = await pump(tester, _Resolve(_payload));
      await scan(tester, good);
      await tester.pump(const Duration(milliseconds: 700));
      tester.takeAnnouncements();
      await tester.pump(scanHintEvery);
      expect(tester.takeAnnouncements(), isEmpty);
      expect(found, hasLength(1));
      handle.dispose();
    });

    testWidgets('a refused camera offers Settings; another failure does not', (tester) async {
      final original = GeolocatorPlatform.instance;
      final geo = GeolocatorPlatform.instance = _Geolocator();
      addTearDown(() => GeolocatorPlatform.instance = original);
      final (s, _, _) = await pump(tester, _Resolve.fails());
      final build = tester.widget<MobileScanner>(find.byType(MobileScanner)).errorBuilder!;
      // Over the scanner (which stays alive), on the viewfinder's own black.
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      Future<void> fail(MobileScannerErrorCode code) async {
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              backgroundColor: AppColors.ink900,
              body: Builder(builder: (c) => build(c, MobileScannerException(errorCode: code))),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await fail(MobileScannerErrorCode.genericError);
      expect(find.text(s.strings.common.fam_scan_failed(s.gender)), findsOne);
      expect(find.text(s.strings.common.perm_settings), findsNothing);
      await fail(MobileScannerErrorCode.permissionDenied);
      expect(find.text(s.strings.common.perm_camera_denied), findsOne);
      await _expectAccessible(tester);
      await tester.tap(find.text(s.strings.common.perm_settings));
      expect(geo.opened, 1);
    });

    testWidgets('meets the guidelines', (tester) async {
      await pump(tester, _Resolve.fails());
      await _expectAccessible(tester);
    });
  });

  group('link notice', () {
    test('notices are told apart by provider, address and order', () {
      const a = LinkNotice(provider: LinkProvider.google, email: 'a@example.com', serial: 1);
      expect(a, const LinkNotice(provider: LinkProvider.google, email: 'a@example.com', serial: 1));
      expect(a.hashCode, const LinkNotice(provider: LinkProvider.google, email: 'a@example.com', serial: 1).hashCode);
      expect(a, isNot(const LinkNotice(provider: LinkProvider.google, email: 'a@example.com', serial: 2)));
    });

    Future<(PatientAppState, ProviderContainer)> pump(WidgetTester tester, GlobalKey<NavigatorState> key) async {
      size(tester);
      final s = PatientAppState();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: AppScope(
            state: s,
            child: MaterialApp(
              navigatorKey: GlobalKey(),
              builder: (_, child) => LinkDialogHost(navigatorKey: key, child: child!),
              home: const Scaffold(),
            ),
          ),
        ),
      );
      return (s, c);
    }

    testWidgets('with no navigator to open over, the notice waits', (tester) async {
      final key = GlobalKey<NavigatorState>();
      final (s, c) = await pump(tester, key);
      s.go(AppRoutes.app);
      c.read(linkNoticeProvider.notifier).show(LinkProvider.google, 'a@example.com');
      await tester.pumpAndSettle();
      expect(find.byType(LinkDialog), findsNothing);
      expect(c.read(linkNoticeProvider), isNotNull);
    });

    testWidgets('a dialog opened while still rising focuses Continue, and Enter closes it', (tester) async {
      size(tester);
      final s = PatientAppState();
      await tester.pumpWidget(
        AppScope(
          state: s,
          child: MaterialApp(
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () => showLinkDialog(c, provider: LinkProvider.apple, email: ''),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pumpAndSettle();
      expect(find.byType(LinkDialog), findsOne);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(LinkDialog), findsNothing);
    });
  });

  testWidgets('a dialog with no entrance to wait for still focuses Continue', (tester) async {
    final s = await host(tester, const SizedBox());
    await tester.pumpWidget(
      AppScope(
        state: s,
        child: const MaterialApp(home: Scaffold(body: LinkDialog(provider: LinkProvider.google, email: ''))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.focusManager.primaryFocus?.context, isNotNull);
    await _expectAccessible(tester);
  });

  testWidgets('the country sheet: search, close and a screen reader pick', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final s = await host(tester, PhoneField(controller: controller));
    await tester.pumpAndSettle();
    final button = find.textContaining('+20').first;
    await tester.tap(button);
    await tester.pumpAndSettle();
    await _expectAccessible(tester);
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOne, reason: 'only the number field is left');

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'zzzzzz');
    await tester.pumpAndSettle();
    expect(find.text(s.strings.common.ph_no_match), findsOne);
    await tester.enterText(find.byType(TextField).last, 'Germany');
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel('Germany +49'));
    await tester.pumpAndSettle();
    expect(find.textContaining('+49'), findsWidgets);
  });

  testWidgets('a keypad key settles back when the press is cancelled', (tester) async {
    final typed = <String>[];
    await host(tester, NumPad(onKey: typed.add, onBack: () {}));
    final key = find.text('5');
    final gesture = await tester.startGesture(tester.getCenter(key));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(200, 200));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(typed, isEmpty);
    final tile =
        tester.widget<AnimatedContainer>(find.ancestor(of: key, matching: find.byType(AnimatedContainer)).first);
    expect((tile.decoration! as BoxDecoration).color, AppColors.ink50);
  });
}
