import 'dart:async';

import 'package:account/account.dart';
import 'package:account/src/i18n/strings.dart';
import 'package:account/src/presentation/providers/account_setting_change.dart';
import 'package:account/src/presentation/providers/handle_check.dart';
import 'package:account/src/presentation/screens/backup_settings_screen.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Backup extends Mock implements BackupService {}

class _Repo extends Mock implements ReadAccountRepository {}

const _summary = AccountSummary(
  id: UserId.value('u-test'),
  handle: 'test_handle',
  countryCode: 'EG',
  preferredLanguage: 'en',
  deletionState: 'ACTIVE',
);

void main() {
  final m = accountStrings.current;
  late FakeAccountApi api;
  late _Repo repo;
  late _Backup backup;
  late ProviderContainer container;

  void flavor(Flavor f) => FlavorConfig.init(
        brand: AppBrand.balsm,
        flavor: f,
        servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
      );

  setUp(() {
    flavor(Flavor.prod);
    api = FakeAccountApi();
    repo = _Repo();
    backup = _Backup();
    when(() => repo.refresh(any())).thenAnswer((_) async {});
  });

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  List<Override> overrides(Future<AccountSummary?> Function() summary) => [
        accountSummaryProvider.overrideWith((ref) => summary()),
        readAccountRepositoryProvider.overrideWithValue(repo),
        accountApiProvider.overrideWithValue(api),
        backupServiceProvider.overrideWithValue(backup),
        translationCatalogProvider.overrideWithValue(FakeTranslationCatalog()),
        eventBusProvider.overrideWithValue(FakeEventBus()),
      ];

  void size(WidgetTester tester) {
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    Future<AccountSummary?> Function()? summary,
    bool settle = true,
  }) async {
    size(tester);
    container = ProviderContainer(retry: noProviderRetry, overrides: overrides(summary ?? () async => _summary));
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: MaterialApp(home: screen)),
    );
    await (settle ? tester.pumpAndSettle : tester.pump)();
  }

  Future<GoRouter> pumpRouter(WidgetTester tester, List<RouteBase> routes, String at) async {
    size(tester);
    final router = GoRouter(initialLocation: at, routes: routes);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [
          ...overrides(() async => _summary),
          balsmApiControllerProvider.overrideWithValue(FakeBalsmApiController()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  group('country', () {
    testWidgets('says which country is selected and is accessible', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const CountrySettingsScreen());
      await expectAccessible(tester);
      expect(
        tester.getSemantics(find.text('Egypt')),
        isSemantics(label: 'Egypt\n${m.selected}', isButton: true, hasTapAction: true),
      );
      expect(tester.getSemantics(find.text('Saudi Arabia')), isSemantics(label: 'Saudi Arabia', isButton: true));
      semantics.dispose();
    });

    testWidgets('empty: no account', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const CountrySettingsScreen(), summary: () async => null);
      expect(find.text(m.noAccount), findsOneWidget);
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('loading, then a load error that can be retried', (tester) async {
      final semantics = tester.ensureSemantics();
      final answer = Completer<AccountSummary?>();
      await pump(tester, const CountrySettingsScreen(), summary: () => answer.future, settle: false);
      expect(find.byType(BalsmLoadingIndicator), findsOneWidget);
      answer.completeError(Exception('down'));
      await tester.pumpAndSettle();
      await expectAccessible(tester);
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      verify(() => repo.refresh('self')).called(1);
      semantics.dispose();
    });

    testWidgets('confirm, change, then show the new authority', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const CountrySettingsScreen());
      await tester.tap(find.text('Egypt'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      await tester.tap(find.text('Saudi Arabia'));
      await tester.pumpAndSettle();
      await expectAccessible(tester);
      await tester.tap(find.text(coreMessagesOf(tester.element(find.byType(AlertDialog))).common.cancel));
      await tester.pumpAndSettle();
      verifyNever(() => repo.refresh(any()));

      await tester.tap(find.text('Saudi Arabia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(coreMessagesOf(tester.element(find.byType(AlertDialog))).common.continue_));
      await tester.pumpAndSettle();
      expect(find.text(m.privacyDisclosureBody('Saudi SDAIA')), findsOneWidget);
      await expectAccessible(tester);
      await tester.tap(find.text(m.iUnderstand));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      verify(() => repo.refresh('self')).called(1);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('a failed change is shown', (tester) async {
      await pump(tester, const CountrySettingsScreen());
      final change = accountSettingChangeProvider(AccountSetting.country);
      container.read(change.notifier).state = const AccountSettingChange(failure: OfflineFailure());
      await tester.pumpAndSettle();
      expect(find.text(m.account.offline), findsOneWidget);
      container.read(change.notifier).state = const AccountSettingChange(busy: true);
      await tester.pump();
      expect(find.byType(BalsmLoadingIndicator), findsOneWidget);
    });
  });

  group('language', () {
    testWidgets('marks the current language selected; choosing Arabic flips to RTL', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const LanguageSettingsScreen());
      await expectAccessible(tester);
      expect(
        tester.getSemantics(find.text(LanguageCode.en.nativeName)),
        isSemantics(isButton: true, isSelected: true),
      );
      await tester.tap(find.text(LanguageCode.ar.nativeName));
      await tester.pumpAndSettle();
      expect(Directionality.of(tester.element(find.byType(ListView))), TextDirection.rtl);
      expect(api.language, 'ar');
      verify(() => repo.refresh('self')).called(1);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('a failure is shown', (tester) async {
      await pump(tester, const LanguageSettingsScreen());
      container.read(accountSettingChangeProvider(AccountSetting.language).notifier).state =
          const AccountSettingChange(failure: OfflineFailure());
      await tester.pumpAndSettle();
      expect(find.text(m.account.offline), findsOneWidget);
    });

    testWidgets('an unknown stored language highlights the first option', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        const LanguageSettingsScreen(),
        summary: () async => _summary.copyWith(preferredLanguage: 'zz'),
      );
      expect(tester.getSemantics(find.text(LanguageCode.en.nativeName)), isSemantics(isSelected: true));
      semantics.dispose();
    });

    testWidgets('empty, loading and error states', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const LanguageSettingsScreen(), summary: () async => null);
      expect(find.text(m.noAccount), findsOneWidget);
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('load error can be retried', (tester) async {
      final semantics = tester.ensureSemantics();
      final answer = Completer<AccountSummary?>();
      await pump(tester, const LanguageSettingsScreen(), summary: () => answer.future, settle: false);
      expect(find.byType(BalsmLoadingIndicator), findsOneWidget);
      answer.completeError(Exception('down'));
      await tester.pumpAndSettle();
      await expectAccessible(tester);
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      verify(() => repo.refresh('self')).called(1);
      semantics.dispose();
    });
  });

  group('claiming a handle', () {
    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(HandleCheckNotifier.debounce);
      await tester.pumpAndSettle();
    }

    testWidgets('empty field is accessible and the action is disabled', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const HandleClaimScreen());
      await expectAccessible(tester);
      expect(tester.widget<BalsmButton>(find.byType(BalsmButton)).onPressed, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await type(tester, 'x');
      await type(tester, '');
      expect(find.text(m.handleFormatHint), findsNothing);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('strips @ and capitals, announces the result and claims', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpRouter(
        tester,
        [
          GoRoute(
            path: '/',
            builder: (_, __) => const Scaffold(),
            routes: [
              GoRoute(path: 'claim', builder: (_, __) => const HandleClaimScreen()),
            ],
          ),
        ],
        '/claim',
      );
      await tester.enterText(find.byType(TextField), '@Nadia');
      await tester.pump();
      expect(find.byType(BalsmLoadingIndicator), findsOneWidget);
      await tester.pump(HandleCheckNotifier.debounce);
      await tester.pumpAndSettle();
      expect(find.text('nadia'), findsOneWidget);
      expect(tester.getSemantics(find.text(m.handle.available)), isSemantics(isLiveRegion: true));
      await expectAccessible(tester);
      await tester.tap(find.byType(BalsmButton));
      await tester.pumpAndSettle();
      expect(api.handle, 'nadia');
      expect(find.byType(HandleClaimScreen), findsNothing);
      semantics.dispose();
    });

    testWidgets('a taken handle offers alternatives that can be picked', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const HandleClaimScreen());
      await type(tester, 'admin');
      expect(find.text(m.handle.taken), findsOneWidget);
      await expectAccessible(tester);
      expect(tester.getSemantics(find.text('@admin1')), isSemantics(isButton: true, hasTapAction: true));
      await tester.tap(find.text('@admin1'));
      await tester.pump(HandleCheckNotifier.debounce);
      await tester.pumpAndSettle();
      expect(find.text(m.handle.available), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a handle of only underscores has nothing to suggest from', (tester) async {
      api.taken.add('___');
      await pump(tester, const HandleClaimScreen());
      await type(tester, '___');
      expect(find.text(m.suggestions), findsNothing);
    });

    testWidgets('a very long taken handle gets suggestions within 30 characters', (tester) async {
      api.taken.add('a' * 30);
      await pump(tester, const HandleClaimScreen());
      // The test font is far wider than the app's: give the 30-character pill room.
      tester.view.physicalSize = const Size(800, 1400);
      await type(tester, 'a' * 30);
      expect(find.text('@${'a' * 28}1'), findsOneWidget);
    });

    testWidgets('a failed check or claim is explained', (tester) async {
      await pump(tester, const HandleClaimScreen());
      void show(HandleCheck check) => container.read(handleCheckProvider.notifier).state = check;
      show(const HandleCheck(handle: 'abc', checkFailed: true));
      await tester.pumpAndSettle();
      expect(find.text(m.handleCheckFailed), findsOneWidget);
      show(const HandleCheck(handle: 'abc', claimFailure: OfflineFailure()));
      await tester.pumpAndSettle();
      expect(find.text(m.account.offline), findsOneWidget);
    });
  });

  group('backup', () {
    Future<void> open(WidgetTester tester, String row) async {
      await pump(tester, const BackupSettingsScreen());
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
    }

    void upload(SyncState result) => when(() => backup.backUpNow()).thenAnswer((_) async {
          container.read(syncStatusProvider.notifier).set(result);
        });

    testWidgets('back up now provisions, shows the code once and reports success', (tester) async {
      final semantics = tester.ensureSemantics();
      when(() => backup.isProvisioned()).thenAnswer((_) async => false);
      when(() => backup.provisionIfNeeded()).thenAnswer((_) async => 'CODE-TEST');
      upload(SyncState.synced);
      await open(tester, m.backupNow);
      // No guideline run on this dialog: it is core's, and its SelectableText fails the tap target size (reported).
      expect(find.text('CODE-TEST'), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.text(m.backupComplete), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a failed upload is not reported as complete', (tester) async {
      when(() => backup.isProvisioned()).thenAnswer((_) async => true);
      upload(SyncState.offline);
      await open(tester, m.backupNow);
      expect(find.text(m.backupComplete), findsNothing);
      expect(find.text(m.backupFailed), findsOneWidget);
    });

    testWidgets('leaving mid-upload neither throws nor reports', (tester) async {
      final answer = Completer<void>();
      when(() => backup.isProvisioned()).thenAnswer((_) async => true);
      when(() => backup.backUpNow()).thenAnswer((_) => answer.future);
      await open(tester, m.backupNow);
      await tester.pumpWidget(const SizedBox());
      answer.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('viewing the code: none yet, then the stored one', (tester) async {
      when(() => backup.revealCode()).thenAnswer((_) async => null);
      await open(tester, m.viewRecoveryCode);
      expect(find.text(m.noBackupYet), findsOneWidget);
      when(() => backup.revealCode()).thenAnswer((_) async => 'CODE-TEST');
      await tester.tap(find.text(m.viewRecoveryCode));
      await tester.pumpAndSettle();
      expect(find.text('CODE-TEST'), findsOneWidget);
    });

    testWidgets('changing the code asks first', (tester) async {
      final semantics = tester.ensureSemantics();
      when(() => backup.rotate()).thenAnswer((_) async => 'CODE-NEW');
      await open(tester, m.rotateRecoveryCode);
      await expectAccessible(tester);
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      verifyNever(() => backup.rotate());

      await tester.tap(find.text(m.rotateRecoveryCode));
      await tester.pumpAndSettle();
      await tester.tap(find.text(m.rotateAction));
      await tester.pumpAndSettle();
      expect(find.text('CODE-NEW'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('settings', () {
    final destinations = <(String, String)>[
      (m.account.country, 'account.country'),
      (m.account.language, 'account.language'),
      (m.rowHandle, 'handle.claim'),
      (m.backupTitle, 'account.backup'),
      (m.rowSessions, 'account.sessions'),
      (m.rowDeleteAccount, 'account.delete'),
      (m.rowEmergencyCard, 'emergency.card'),
    ];
    List<RouteBase> routes() => [
          GoRoute(path: '/', builder: (_, __) => const SettingsScreen()),
          for (final (_, name) in destinations)
            GoRoute(path: '/$name', name: name, builder: (_, __) => Text('page $name')),
        ];

    for (final (label, name) in destinations) {
      testWidgets('the $name row opens its route', (tester) async {
        await pumpRouter(tester, routes(), '/');
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(find.text('page $name'), findsOneWidget);
      });
    }

    testWidgets('a route no module registered says so', (tester) async {
      await pumpRouter(tester, [GoRoute(path: '/', builder: (_, __) => const SettingsScreen())], '/');
      await tester.tap(find.text(m.rowSessions));
      await tester.pumpAndSettle();
      expect(find.text(m.notAvailableYet), findsOneWidget);
    });

    testWidgets('empty: no account yet', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const SettingsScreen(), summary: () async => null);
      expect(find.text(m.notSet), findsOneWidget);
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('dev builds add the server switcher, showing the default server', (tester) async {
      final semantics = tester.ensureSemantics();
      flavor(Flavor.dev);
      await pump(tester, const SettingsScreen());
      expect(find.text('http://localhost:5050'), findsOneWidget);
      await expectAccessible(tester);
      semantics.dispose();
    });

    testWidgets('dev builds show the active client and open the switcher', (tester) async {
      flavor(Flavor.dev);
      size(tester);
      final controller = FakeBalsmApiController();
      final router = GoRouter(initialLocation: '/account/settings', routes: accountRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrides(() async => _summary),
            balsmApiControllerProvider.overrideWithValue(controller),
            balsmApiClientProvider.overrideWithValue(controller.client),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('http://localhost:5000'), findsOneWidget);
      await tester.tap(find.text('Switch server'));
      await tester.pumpAndSettle();
      expect(find.byType(ServerSelectorScreen), findsOneWidget);
    });
  });

  group('routes', () {
    final screens = <(String, Type)>[
      ('/account/settings', SettingsScreen),
      ('/account/country', CountrySettingsScreen),
      ('/account/language', LanguageSettingsScreen),
      ('/account/handle', HandleClaimScreen),
      ('/account/backup', BackupSettingsScreen),
    ];
    for (final (path, screen) in screens) {
      testWidgets('$path opens $screen', (tester) async {
        await pumpRouter(tester, accountRoutes, path);
        expect(find.byType(screen), findsOneWidget);
      });
    }

    testWidgets('the developer route is blank outside dev builds', (tester) async {
      await pumpRouter(tester, accountRoutes, '/account/developer');
      expect(find.byType(ServerSelectorScreen), findsNothing);
    });
  });

  test('state values hash consistently with equality', () {
    expect(const HandleCheck(handle: 'a').hashCode, const HandleCheck(handle: 'a').hashCode);
    expect(const AccountSettingChange(pending: 'a').hashCode, const AccountSettingChange(pending: 'a').hashCode);
  });
}
