import 'package:account/account.dart' show AccountProfileUseCase, ProfileDetails, accountProfileUseCaseProvider;
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/maintenance/maintenance_controller.dart';
import 'package:app/balsm_app/maintenance/maintenance_widgets.dart';
import 'package:app/balsm_app/maintenance_device_only.dart';
import 'package:app/balsm_app/offline_banner.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/screens/auth_flow.dart';
import 'package:app/balsm_app/screens/home_screen.dart';
import 'package:app/balsm_app/screens/records_screen.dart';
import 'package:app/balsm_app/shell.dart';
import 'package:app/balsm_app/widgets/exit_confirm_scope.dart';
import 'package:core/core.dart';
import 'package:family_link/family_link.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/cov_shell_harness.dart';
import 'support/flag_overrides.dart';

const _off = MaintenanceStatus(mode: MaintenanceMode.off);
const _block = MaintenanceStatus(mode: MaintenanceMode.block);
const _readonly = MaintenanceStatus(mode: MaintenanceMode.readonly);

class _MockProfile extends Mock implements AccountProfileUseCase {}

class _Links extends FamilyLinksNotifier {
  int pulls = 0;

  @override
  Future<FamilyLinks> build() async {
    pulls++;
    return FamilyLinks.empty;
  }

  @override
  Future<void> refresh() async => pulls++;
}

final _profileId = StateProvider<HealthProfileId?>((ref) => covSelf);

void main() {
  group('navigation', () {
    // The phone bar is built after the screen, the rail and sidebar before it.
    Finder bar(Finder f) => f.last;
    Finder side(Finder f) => f.first;

    for (final (name, size, nth) in [
      ('phone', const Size(402, 1400), bar),
      ('rail', const Size(800, 900), side),
      ('sidebar', const Size(1500, 900), side),
    ]) {
      testWidgets('$name: each nav tab opens its screen and reads as the selected button', (tester) async {
        final handle = tester.ensureSemantics();
        final app = await pumpShell(tester, size: size);
        final nav = app.state.strings.nav;
        for (final (label, tab) in [
          (nav.tab_meds, AppTab.meds),
          (nav.tab_profile, AppTab.profile),
          (nav.tab_map, AppTab.map),
          (nav.tab_home, AppTab.home),
        ]) {
          await tester.tap(nth(find.bySemanticsLabel(label)));
          await tester.pump();
          await frames(tester);
          expect(app.state.tab, tab);
          expect(tester.getSemantics(nth(find.bySemanticsLabel(label))), isSemantics(isButton: true, isSelected: true));
        }
        await unmountShell(tester);
        handle.dispose();
      });

      testWidgets('$name: meets the guidelines', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpShell(tester, size: size);
        await expectGuidelines(tester);
        await unmountShell(tester);
        handle.dispose();
      });
    }

    testWidgets('the rail and sidebar plus button open quick log', (tester) async {
      for (final size in [const Size(800, 900), const Size(1500, 900), const Size(402, 1400)]) {
        await pumpShell(tester, size: size);
        await tester.tap(find.byIcon(LucideIcons.plus).hitTestable().first);
        await frames(tester);
        expect(tester.state<NavigatorState>(find.byType(Navigator).first).canPop(), isTrue);
        await unmountShell(tester);
      }
    });

    testWidgets('a tab change shows the skeleton and the loading bar, then the screen', (tester) async {
      final app = await pumpShell(tester);
      app.state.setTab(AppTab.records);
      await tester.pump();
      await tester.pump();
      expect(find.byType(RecordsScreen), findsNothing);
      expect(tester.widget<TopLoadingBar>(find.byType(TopLoadingBar)).loading, isTrue);

      await frames(tester);
      expect(find.byType(RecordsScreen), findsOneWidget);
      expect(find.byType(ShellTabBar), findsNothing);

      await tester.tap(find.byIcon(LucideIcons.arrowLeft).first);
      await frames(tester);
      expect(app.state.tab, AppTab.home);
      await unmountShell(tester);
    });

    testWidgets('system back steps a sub-screen up to its parent tab', (tester) async {
      final app = await pumpShell(tester);
      for (final (from, to) in [
        (AppTab.records, AppTab.home),
        (AppTab.trends, AppTab.home),
        (AppTab.prescriptions, AppTab.meds),
      ]) {
        app.state.setTab(from);
        await frames(tester);
        await tester.binding.handlePopRoute();
        await frames(tester);
        expect(app.state.tab, to);
      }
      final scope = tester.widget<ExitConfirmScope>(find.byType(ExitConfirmScope));
      expect(scope.stepBack!(), isFalse);
      app.state.go(AppRoutes.welcome);
      await frames(tester);
      expect(tester.widget<ExitConfirmScope>(find.byType(ExitConfirmScope)).stepBack!(), isFalse);
      await unmountShell(tester);
    });
  });

  testWidgets('going offline puts the banner above the screen', (tester) async {
    final app = await pumpShell(tester);
    expect(find.text(app.state.strings.common.offline_banner), findsNothing);
    app.online.add(false);
    await frames(tester);
    expect(find.byType(OfflineBanner), findsOneWidget);
    expect(find.text(app.state.strings.common.offline_banner), findsOneWidget);
    await unmountShell(tester);
  });

  group('boot splash', () {
    testWidgets('waits for the account, and lets it through once it arrives', (tester) async {
      final app = await pumpShell(
        tester,
        boot: false,
        account: (ref) => Future<AccountSummary?>.delayed(const Duration(seconds: 4), () => covSummary),
      );
      final splash = find.byType(AnimatedOpacity).last;
      await tester.pump(const Duration(milliseconds: 2400));
      expect(find.bySemanticsLabel(app.state.strings.boot.boot_preparing), findsOneWidget);
      expect(tester.widget<AnimatedOpacity>(splash).opacity, 1);
      await tester.pump(const Duration(seconds: 2));
      await frames(tester);
      expect(tester.widget<AnimatedOpacity>(splash).opacity, 0);
      await unmountShell(tester);
    });

    testWidgets('gives up after eight seconds when the account never arrives', (tester) async {
      await pumpShell(
        tester,
        boot: false,
        account: (ref) => Future<AccountSummary?>.delayed(const Duration(seconds: 20), () => covSummary),
      );
      final splash = find.byType(AnimatedOpacity).last;
      await tester.pump(const Duration(seconds: 3));
      expect(tester.widget<AnimatedOpacity>(splash).opacity, 1);
      await tester.pump(const Duration(seconds: 6));
      expect(tester.widget<AnimatedOpacity>(splash).opacity, 0);
      await unmountShell(tester);
    });
  });

  group('maintenance', () {
    testWidgets('a block covers the signed-in app and closes what was pushed over it', (tester) async {
      final app = await pumpShell(tester);
      await tester.tap(find.byIcon(LucideIcons.plus).hitTestable().first);
      await frames(tester);

      app.maintenance.move(_block);
      await frames(tester);

      expect(find.byType(MaintenanceScreen), findsOneWidget);
      expect(tester.state<NavigatorState>(find.byType(Navigator).first).canPop(), isFalse);
      await unmountShell(tester);
    });

    testWidgets('on welcome, device-only leaves a read-only window but not a block', (tester) async {
      final app = await pumpShell(tester, route: AppRoutes.welcome, user: null, status: _readonly);
      expect(find.byType(MaintenanceScreen), findsOneWidget);

      tester.widget<MaintenanceScreen>(find.byType(MaintenanceScreen)).onDeviceOnly!();
      await frames(tester);

      expect(app.container.read(maintenanceDeviceOnlyProvider), isTrue);
      expect(app.state.authIntent, AuthIntent.deviceOnly);
      expect(app.state.route, AppRoutes.phone);
      expect(find.byType(MaintenanceScreen), findsNothing);
      expect(find.byType(AuthRouter), findsOneWidget);

      app.maintenance.move(_block);
      await frames(tester);
      expect(find.byType(MaintenanceScreen), findsOneWidget);

      app.maintenance.move(_off);
      await frames(tester);
      expect(find.byType(MaintenanceScreen), findsNothing);
      await unmountShell(tester);
    });

    testWidgets('the walkthrough is never covered', (tester) async {
      await pumpShell(tester, route: AppRoutes.walkthrough, user: null, status: _block);
      expect(find.byType(MaintenanceScreen), findsNothing);
      await unmountShell(tester);
    });
  });

  group('foreground', () {
    testWidgets('resume rechecks maintenance and syncs the care team', (tester) async {
      final app = await pumpShell(
        tester,
        overrides: [currentProfileIdProvider.overrideWith((ref) => ref.watch(_profileId))],
      );
      clearInteractions(app.sync);
      app.container.read(_profileId.notifier).state = const HealthProfileId.value('hp-other');
      await frames(tester);
      verify(() => app.sync.sync(const HealthProfileId.value('hp-other'))).called(1);

      final checks = app.maintenance.checks;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(app.maintenance.checks, checks);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester);
      expect(app.maintenance.checks, checks + 1);
      verify(() => app.sync.sync(const HealthProfileId.value('hp-other'))).called(1);
      await unmountShell(tester);
    });

    testWidgets('nothing syncs while actions are paused', (tester) async {
      final app = await pumpShell(tester, status: _readonly);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester);
      verifyNever(() => app.sync.sync(any()));
      await unmountShell(tester);
    });

    testWidgets('family links are pulled with both family flags on', (tester) async {
      final state = PatientAppState()..attachFlags(flagsWith({AppFlags.motherChild: true, AppFlags.familyLink: true}));
      final links = _Links();
      await pumpShell(tester, state: state, overrides: [familyLinksProvider.overrideWith(() => links)]);
      final pulls = links.pulls;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester);
      expect(links.pulls, greaterThan(pulls));
      await unmountShell(tester);
    });

    testWidgets('the day changing redraws the app, at midnight and on resume', (tester) async {
      var clock = DateTime(2030, 1, 1, 23, 59, 58);
      final app = await pumpShell(tester, now: () => clock, boot: false);
      var days = 0;
      app.state.addListener(() => days++);

      // Early by the timer's clock: the same day, so only re-armed.
      await tester.pump(const Duration(seconds: 3));
      expect(days, 0);
      clock = DateTime(2030, 1, 2, 0, 0, 1);
      await tester.pump(const Duration(seconds: 4));
      expect(days, 1);

      clock = DateTime(2030, 1, 3, 8);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester);
      expect(days, 2);
      await unmountShell(tester);
    });
  });

  group('account', () {
    testWidgets('a signed-in account restores its saved gender', (tester) async {
      final profile = _MockProfile();
      when(profile.load).thenAnswer((_) async => const ProfileDetails(gender: Gender.female));
      final app = await pumpShell(tester, overrides: [accountProfileUseCaseProvider.overrideWithValue(profile)]);
      expect(app.state.gender, Gender.female);
      await unmountShell(tester);
    });

    testWidgets('offline keeps the gender it had', (tester) async {
      final profile = _MockProfile();
      when(profile.load).thenThrow(StateError('offline'));
      final app = await pumpShell(tester, overrides: [accountProfileUseCaseProvider.overrideWithValue(profile)]);
      expect(app.state.gender, Gender.other);
      await unmountShell(tester);
    });

    testWidgets('turning Mother & Child off switches back to the account holder', (tester) async {
      final flags = flagsWith({AppFlags.motherChild: false});
      final state = PatientAppState()..attachFlags(flags);
      await pumpShell(
        tester,
        state: state,
        overrides: [
          currentProfileIdProvider.overrideWithValue(const HealthProfileId.value('hp-child')),
          selfProfileIdProvider.overrideWith((ref) async => covSelf),
        ],
      );
      expect(find.byType(HomeScreen), findsOneWidget);
      await unmountShell(tester);
    });
  });

  testWidgets('wide panes contain the screen; narrow ones let it fill', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (width, contained) in [(1200.0, BalsmWindow.appContentMax), (500.0, 500.0)]) {
      tester.view.physicalSize = Size(width, 600);
      await tester.pumpWidget(
        const MaterialApp(home: AdaptiveFrame(child: SizedBox.expand(key: Key('pane')))),
      );
      expect(tester.getSize(find.byKey(const Key('pane'))).width, closeTo(contained, 2));
    }
  });

  testWidgets('the tab bar clears a solid system navigation bar', (tester) async {
    expect(tabBarBottomPadding(0), 22);
    expect(tabBarBottomPadding(34), 34);
    expect(tabBarBottomPadding(48), 48);
  });
}
