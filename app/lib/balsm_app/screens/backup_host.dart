import 'dart:async';

import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../shell.dart' show AdaptiveFrame, kAppSupportedLocales;
import 'restore_flow.dart';

/// Opens the account module's backup settings (`account.backup`).
void openBackupSettings(BuildContext context) => unawaited(_open(context, '/backup'));

/// Opens the restore flow (`account.backup.restore`) over a phone that
/// already has data, so it asks before replacing it.
void openBackupRestoreFlow(BuildContext context) => unawaited(_open(context, '/restore'));

const _exitBase = 'backup.exit_base';

/// Hosts the account module's backup screens in a small, scoped [GoRouter]:
/// the prototype shell has no router of its own, and these screens navigate
/// by route name (`context.pop()`, `pushNamed`). An invisible exit-base sits
/// beneath them so a pop always has somewhere to land; popping back to it
/// dismisses the outer route (see `_pushSessionsRouted` for the same trick).
///
/// The module's copy follows the process locale, which nothing else sets, so
/// it is set to the app's language first; the scoped app's framework
/// localizations follow it too.
Future<void> _open(BuildContext context, String initialLocation) async {
  final s = AppScope.of(context);
  final theme = Theme.of(context);
  final rootNav = Navigator.of(context, rootNavigator: true);
  final locale = Locale(s.lang.value);
  LocalizationUtil.setLocale(locale);
  await accountStrings.loadFor(locale);
  final router = GoRouter(
    initialLocation: initialLocation,
    observers: [_ExitObserver(rootNav)],
    routes: [
      GoRoute(
        path: '/',
        name: _exitBase,
        builder: (_, __) => const SizedBox.shrink(),
        routes: [
          GoRoute(path: 'backup', name: 'account.backup', builder: (_, __) => const BackupSettingsScreen()),
          GoRoute(
            path: 'restore',
            name: kBackupRestoreRoute,
            builder: (_, __) => const RestoreFlow(replaceExisting: true),
          ),
        ],
      ),
    ],
  );
  rootNav.push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'profile/backup'),
      // The system Back reaches the shell's navigator first (it registered
      // first), which would close all of the backup screens at once. Hand it
      // to the scoped router instead: it closes the top screen or sheet, and
      // the exit-base pops this route when the last one goes.
      builder: (_) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(router.routerDelegate.popRoute());
        },
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: theme,
          // A nested app starts its own Localizations: without these the
          // framework's strings (and any date it formats) fall back to English.
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: kAppSupportedLocales,
          locale: locale,
          routerConfig: router,
          builder: (_, child) => Directionality(
            textDirection: s.dir,
            // The nested app sits above the shell's AccentScope, so it
            // publishes the app accent itself: section icons, badges, buttons,
            // switches and checkboxes follow it (`--app-accent`), not the
            // kit's blue fallback.
            child: AccentScope(
              accent: s.accent,
              child: AdaptiveFrame(child: child ?? const SizedBox.shrink()),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Leaves the scoped router when a screen pops back onto the exit-base.
class _ExitObserver extends NavigatorObserver {
  _ExitObserver(this.rootNav);
  final NavigatorState rootNav;
  bool _done = false;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_done || previousRoute?.settings.name != _exitBase) return;
    _done = true;
    // Deferred: the scoped navigator is mid-pop.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (rootNav.canPop()) rootNav.pop();
    });
  }
}
