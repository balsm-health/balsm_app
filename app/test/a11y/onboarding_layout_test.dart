/// The first screens on real iPhones and iPads, at the system text sizes the
/// simulator testers used: the walkthrough, the welcome screen, "Account on
/// this device" and the side rail, in English and Arabic.
///
/// Sizes and safe areas are the devices' own (points). Every name and value
/// here is invented for the test; nothing is patient data.
library;

import 'dart:async' show unawaited;

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:app/balsm_app/dev/shake_to_dev_config.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/screens/device_only_detect.dart';
import 'package:app/balsm_app/screens/walkthrough_screen.dart';
import 'package:app/balsm_app/shell.dart' show ShellSideNav;
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart'
    show DisclosureAcceptance, DisclosureDao, DisclosureId, disclosureDaoProvider;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_svg/flutter_svg.dart' show SvgPicture;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_fonts.dart';
import '../support/flag_overrides.dart';
import '../support/screen_sweep.dart';
import '../support/server_providers.dart';

typedef _Device = ({String name, Size size, double top, double bottom});

const _Device _se = (name: 'iPhone SE', size: Size(375, 667), top: 20, bottom: 0);
const _Device _mini = (name: 'iPhone 13 mini', size: Size(375, 812), top: 50, bottom: 34);
const _Device _iPhone17e = (name: 'iPhone 17e', size: Size(390, 844), top: 47, bottom: 34);
const _Device _iPhone14Pro = (name: 'iPhone 14 Pro', size: Size(393, 852), top: 59, bottom: 34);
const _Device _iPhone17Pro = (name: 'iPhone 17 Pro', size: Size(402, 874), top: 62, bottom: 34);
const _Device _iPhoneMax = (name: 'iPhone 17 Pro Max', size: Size(440, 956), top: 62, bottom: 34);
const _Device _iPad = (name: 'iPad Air 11"', size: Size(820, 1180), top: 24, bottom: 20);

/// iOS "accessibility-medium".
const double _axMedium = 28 / 17;

/// iOS "accessibility-extra-large", as the shell clamps it.
const double _axExtraLarge = largeTextScale;

/// The widget that says there is more to scroll to.
final Finder _cue = find.byKey(const Key('moreBelow'));

class _MockDisclosureDao extends Mock implements DisclosureDao {}

final _iOS = TargetPlatformVariant.only(TargetPlatform.iOS);

void main() {
  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(const DisclosureId.value('consolidated'));
  });

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      googleServerClientId: 'web-client.apps.googleusercontent.com',
      googleIosClientId: 'ios-client.apps.googleusercontent.com',
    );
  });

  Future<ScreenHarness> open(
    WidgetTester tester,
    _Device device,
    SweepLanguage language,
    double scale,
    Future<void> Function(ScreenHarness h) show,
  ) async {
    final h = ScreenHarness(tester, size: device.size, language: language, textScale: scale);
    await h.setUp();
    final insets = FakeViewPadding(top: device.top, bottom: device.bottom);
    tester.view.padding = insets;
    tester.view.viewPadding = insets;
    h.state.attachFlags(
      flagsWith({AppFlags.cloudBackup: true, AppFlags.signInApple: true, AppFlags.signInGoogle: true}),
    );
    try {
      await show(h);
    } finally {
      h.restoreErrorHandler();
    }
    return h;
  }

  Future<void> walkthrough(ScreenHarness h) => h.pump(const WalkthroughScreen(), wait: briefly);

  Future<void> secondSlide(ScreenHarness h) async {
    await walkthrough(h);
    await h.tester.tap(find.text(h.state.strings.walkthrough.wt_next));
    await h.frames(briefly);
  }

  Future<void> lastSlide(ScreenHarness h) async {
    await secondSlide(h);
    await h.tester.tap(find.text(h.state.strings.walkthrough.wt_next));
    await h.frames(briefly);
  }

  Future<void> welcome(ScreenHarness h, {bool canShake = true, List<Override> more = const []}) {
    final disclosure = _MockDisclosureDao();
    when(() => disclosure.watchAcceptance(any(), any())).thenAnswer((_) => Stream<DisclosureAcceptance?>.value(null));
    return h.pump(
      const AuthRouter(),
      overrides: [
        disclosureDaoProvider.overrideWithValue(disclosure),
        serverSocialProvidersProvider.overrideWith(FixedServerSocialProviders.new),
        canShakeProvider.overrideWith((_) async => canShake),
        ...more,
      ],
    );
  }

  /// As a simulator or emulator shows it: with the Dev Config pill.
  Future<void> welcomeWithDevPill(ScreenHarness h) => welcome(h, canShake: false);

  Future<void> deviceOnly(ScreenHarness h, {List<Override> more = const []}) async {
    await welcome(h, more: more);
    h.state
      ..setAuthIntent(AuthIntent.deviceOnly)
      ..go(AppRoutes.phone);
    await h.frames(settle);
  }

  /// The same form with a backup found in iCloud: its card sits above the form.
  Future<void> deviceOnlyWithBackup(ScreenHarness h) => deviceOnly(
        h,
        more: [
          deviceOnlyBackupDetectorProvider.overrideWithValue(
            () async => ICloudBackupsDetected([
              BackupCandidate(
                backupId: 'b1',
                header: ManifestHeader(
                  createdAt: DateTime.utc(2026, 11, 20),
                  deviceInstallId: 'install-b1',
                  deviceModel: 'iPhone 17',
                  platform: 'ios',
                  appVersion: '1.0',
                  sizeBytes: 1 << 20,
                ),
              ),
            ]),
          ),
        ],
      );

  ScrollPosition page(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable)).first,
      )
      .position;

  /// A label shows whole: on lines of whole words, none ellipsised.
  void Function(String label) expectWhole(WidgetTester tester) => (label) {
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.text(label).last, matching: find.byType(RichText)),
        );
        expect(p.didExceedMaxLines, isFalse, reason: '"$label" ellipsised');
        expect(p.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 1), reason: '"$label" split');
      };

  for (final language in sweepLanguages) {
    for (final (device, scale) in [
      (_iPad, _axMedium),
      (_iPhone17e, _axExtraLarge),
      (_se, _axExtraLarge),
      (_iPhone17Pro, 1.3),
      (_se, 1.3),
    ]) {
      final at = '${device.name} · ${language.name} · ×${scale.toStringAsFixed(2)}';

      testWidgets('walkthrough demo card: nothing overflows · $at', (tester) async {
        final h = await open(tester, device, language, scale, secondSlide);
        await h.verifyLayout();
        await h.unmount();
      });

      testWidgets('walkthrough demo card: every tab shows its whole name · $at', (tester) async {
        final h = await open(tester, device, language, scale, secondSlide);
        final wt = h.state.strings.walkthrough;
        [wt.wt_demo_record, wt.wt_demo_checkin, wt.wt_demo_nearby].forEach(expectWhole(tester));
        await h.unmount();
      });

      testWidgets('walkthrough: Back and Next show their whole labels · $at', (tester) async {
        final h = await open(tester, device, language, scale, secondSlide);
        [h.state.strings.common.back, h.state.strings.walkthrough.wt_next].forEach(expectWhole(tester));
        await h.unmount();
      });

      testWidgets('walkthrough: Back and Get started show their whole labels · $at', (tester) async {
        final h = await open(tester, device, language, scale, lastSlide);
        [h.state.strings.common.back, h.state.strings.walkthrough.wt_start].forEach(expectWhole(tester));
        await h.unmount();
      });
    }

    testWidgets('walkthrough page 1, very large text: says there is more below · ${language.name}', (tester) async {
      final h = await open(tester, _se, language, _axExtraLarge, walkthrough);
      expect(page(tester).maxScrollExtent, greaterThan(0));
      expect(_cue, findsOneWidget);
      await h.unmount();
    });

    testWidgets('walkthrough page 1, very large text: the cue goes at the end · ${language.name}', (tester) async {
      final h = await open(tester, _se, language, _axExtraLarge, walkthrough);
      page(tester).jumpTo(page(tester).maxScrollExtent);
      await briefly(tester);
      expect(_cue, findsNothing);
      await h.unmount();
    });

    testWidgets('walkthrough page 2, very large text: says there is more below · ${language.name}', (tester) async {
      final h = await open(tester, _iPhone17e, language, _axExtraLarge, secondSlide);
      expect(_cue, findsOneWidget);
      await h.unmount();
    });

    testWidgets('walkthrough page 1, designed size: fits, no cue · ${language.name}', (tester) async {
      final h = await open(tester, _iPhone17Pro, language, 1, walkthrough);
      expect(_cue, findsNothing);
      await h.unmount();
    });

    for (final (device, scale) in [(_iPhone17e, _axExtraLarge), (_se, _axExtraLarge), (_se, 1.0)]) {
      testWidgets(
        'welcome: Apple and Google buttons show their whole labels · ${device.name} · ${language.name} · ×$scale',
        (tester) async {
          final h = await open(tester, device, language, scale, welcome);
          final o = h.state.strings.onboarding;
          [o.w_apple, o.w_google].forEach(expectWhole(tester));
          await h.unmount();
        },
        variant: _iOS,
      );
    }

    for (final (device, scale) in [
      (_se, 1.0),
      (_iPhone17e, 1.0),
      (_iPhone14Pro, 1.0),
      (_iPhone17Pro, 1.0),
      (_iPhoneMax, 1.0),
      (_iPad, 1.0),
      (_iPhone14Pro, 1.3),
    ]) {
      testWidgets(
        'welcome: the logo is whole, under the status bar · ${device.name} · ${language.name} · ×$scale',
        (tester) async {
          final h = await open(tester, device, language, scale, welcome);
          final viewport = tester.getRect(find.byType(Scrollable).first);
          expect(tester.getRect(find.byType(SvgPicture).first).top, greaterThanOrEqualTo(viewport.top));
          expect(viewport.top, greaterThanOrEqualTo(device.top));
          await h.unmount();
        },
        variant: _iOS,
      );
    }

    for (final device in [_se, _mini, _iPhone17e, _iPhone14Pro, _iPhone17Pro, _iPhoneMax, _iPad]) {
      testWidgets(
        'welcome, designed size: the whole page fits, no arrow · ${device.name} · ${language.name}',
        (tester) async {
          final h = await open(tester, device, language, 1, welcome);
          expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0);
          expect(_cue, findsNothing);
          await h.unmount();
        },
        variant: _iOS,
      );

      testWidgets(
        'welcome: every way in is on screen without scrolling · ${device.name} · ${language.name}',
        (tester) async {
          final h = await open(tester, device, language, 1, welcome);
          final viewport = tester.getRect(find.byType(Scrollable).first);
          expect(
            tester.getRect(find.text(h.state.strings.onboarding.w_device)).bottom,
            lessThanOrEqualTo(viewport.bottom),
          );
          await h.unmount();
        },
        variant: _iOS,
      );
    }

    testWidgets(
      'welcome with the Dev Config pill: the whole page still fits · ${language.name}',
      (tester) async {
        final h = await open(tester, _iPhone17Pro, language, 1, welcomeWithDevPill);
        expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0);
        await h.unmount();
      },
      variant: _iOS,
    );

    for (final (name, device, scale, show) in [
      ('welcome', _se, _axExtraLarge, welcome),
      ('welcome', _iPhone17Pro, _axExtraLarge, welcomeWithDevPill),
      ('welcome', _iPad, _axExtraLarge, welcome),
      ('walkthrough', _se, _axExtraLarge, walkthrough),
      ('account on this device', _iPhone17e, _axExtraLarge, deviceOnly),
    ]) {
      testWidgets(
        '$name: the arrow is under the page, not over it · ${device.name} · ${language.name}',
        (tester) async {
          final h = await open(tester, device, language, scale, show);
          final page = tester.getRect(find.byType(Scrollable).first);
          expect(tester.getRect(_cue).top, greaterThanOrEqualTo(page.bottom));
          await h.unmount();
        },
        variant: _iOS,
      );
    }

    testWidgets(
      'account on this device, iPad at accessibility-medium: restore link is on screen · ${language.name}',
      (tester) async {
        final h = await open(tester, _iPad, language, _axMedium, deviceOnly);
        final viewport = tester.getRect(find.byType(Scrollable).first);
        final link = tester.getRect(find.bySemanticsIdentifier('deviceOnly.restoreLink'));
        expect(link.bottom, lessThanOrEqualTo(viewport.bottom));
        await h.unmount();
      },
      variant: _iOS,
    );

    testWidgets(
      'account on this device, iPad at accessibility-medium: the form uses the height there is · ${language.name}',
      (tester) async {
        final h = await open(tester, _iPad, language, _axMedium, deviceOnly);
        expect(tester.getRect(find.byType(Scrollable).first).bottom, greaterThan(_iPad.size.height - 40));
        await h.unmount();
      },
      variant: _iOS,
    );

    testWidgets(
      'account on this device, very large text: says there is more below · ${language.name}',
      (tester) async {
        final h = await open(tester, _iPhone17e, language, _axExtraLarge, deviceOnly);
        expect(_cue, findsOneWidget);
        await h.unmount();
      },
      variant: _iOS,
    );

    testWidgets(
      'account on this device, very large text: the example e-mail stays on one line · ${language.name}',
      (tester) async {
        final h = await open(tester, _iPhone17e, language, _axExtraLarge, deviceOnly);
        final hint = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.text(h.state.strings.emergency.em_ph), matching: find.byType(RichText)),
        );
        expect(hint.size.height, lessThan(2 * hint.getMinIntrinsicHeight(double.infinity)));
        await h.unmount();
      },
      variant: _iOS,
    );

    testWidgets(
      'account on this device, a backup found: the e-mail field can be tapped without scrolling · ${language.name}',
      (tester) async {
        final h = await open(tester, _iPhone17Pro, language, 1, deviceOnlyWithBackup);
        expect(find.byKey(const ValueKey('emailField')).hitTestable(), findsOneWidget);
        await h.unmount();
      },
      variant: _iOS,
    );

    testWidgets(
      'account on this device: the terms and privacy links share one row · ${language.name}',
      (tester) async {
        final h = await open(tester, _iPhone17Pro, language, 1, deviceOnly);
        final a = h.state.strings.auth;
        expect(tester.getCenter(find.text(a.ph_terms_link)).dy, tester.getCenter(find.text(a.ph_priv_link)).dy);
        await h.unmount();
      },
      variant: _iOS,
    );

    Future<void> consent(ScreenHarness h) async {
      await deviceOnly(h);
      final screen = h.tester.element(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_PhoneScreen'));
      unawaited(enterAfterSignIn(screen, screen as WidgetRef, h.state));
      await h.frames(settle);
    }

    for (final (device, scale) in [(_se, 1.0), (_iPhone17e, _axExtraLarge)]) {
      testWidgets(
        'consent: "Scroll down to continue" is by the button from the start · ${device.name} · ${language.name}',
        (tester) async {
          final h = await open(tester, device, language, scale, consent);
          final hint = tester.getRect(find.text(h.state.strings.privacy.pv_scroll_hint));
          final button = tester.getRect(find.text(h.state.strings.privacy.pv_agree));
          expect(hint.bottom, lessThanOrEqualTo(button.top));
          expect(hint.top, greaterThanOrEqualTo(tester.getRect(find.byType(Scrollable).last).bottom));
          await h.unmount();
        },
        variant: _iOS,
      );
    }

    testWidgets(
      'consent: the hint goes once the end is reached · ${language.name}',
      (tester) async {
        final h = await open(tester, _se, language, 1, consent);
        tester.state<ScrollableState>(find.byType(Scrollable).last).position.jumpTo(
              tester.state<ScrollableState>(find.byType(Scrollable).last).position.maxScrollExtent,
            );
        await h.frames(briefly);
        expect(find.text(h.state.strings.privacy.pv_scroll_hint), findsNothing);
        await h.unmount();
      },
      variant: _iOS,
    );

    Future<void> rail(ScreenHarness h) => h.pump(const Row(children: [ShellSideNav(), Expanded(child: SizedBox())]));

    for (final scale in [1.0, 1.3, _axMedium, _axExtraLarge]) {
      final at = '${language.name} · ×${scale.toStringAsFixed(2)}';
      testWidgets('side rail: every tab name is whole · $at', (tester) async {
        final h = await open(tester, _iPad, language, scale, rail);
        final nav = h.state.strings.nav;
        [nav.tab_home, nav.tab_map, nav.tab_meds, nav.tab_profile].forEach(expectWhole(tester));
        await h.unmount();
      });

      testWidgets('side rail: no layout error, on a phone on its side too · $at', (tester) async {
        final h = await open(
          tester,
          (name: 'landscape', size: const Size(874, 402), top: 0, bottom: 21),
          language,
          scale,
          rail,
        );
        await h.verifyLayout();
        await h.unmount();
      });

      testWidgets('side rail: tap targets · $at', (tester) async {
        final h = await open(tester, _iPad, language, scale, rail);
        await h.verifyTapTargets();
        await h.unmount();
      });
    }

    testWidgets('side rail: 72 wide at the designed size · ${language.name}', (tester) async {
      final h = await open(tester, _iPad, language, 1, rail);
      expect(tester.getSize(find.byType(ShellSideNav)).width, BalsmWindow.railW);
      await h.unmount();
    });
  }
}
