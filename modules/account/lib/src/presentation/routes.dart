import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'backup_actions.dart' show kBackupRestoreRoute;
import 'screens/backup_restore_screen.dart';
import 'screens/backup_settings_screen.dart';
import 'screens/country_settings_screen.dart';
import 'screens/handle_claim_screen.dart';
import 'screens/language_settings_screen.dart';
import 'screens/settings_screen.dart';

final accountRoutes = <RouteBase>[
  GoRoute(
    path: '/account/settings',
    name: 'account.settings',
    builder: (_, __) => const SettingsScreen(),
  ),
  GoRoute(
    path: '/account/country',
    name: 'account.country',
    builder: (_, __) => const CountrySettingsScreen(),
  ),
  GoRoute(
    path: '/account/language',
    name: 'account.language',
    builder: (_, __) => const LanguageSettingsScreen(),
  ),
  GoRoute(
    path: '/account/handle',
    name: 'handle.claim',
    builder: (_, __) => const HandleClaimScreen(),
  ),
  GoRoute(
    path: '/account/backup',
    name: 'account.backup',
    builder: (_, __) => const BackupSettingsScreen(),
  ),
  // Placeholder until the restore flow (Task 13) replaces its screen.
  GoRoute(
    path: '/account/backup/restore',
    name: kBackupRestoreRoute,
    builder: (_, __) => const BackupRestoreScreen(),
  ),
  // Developer route: registered always but only meaningful in dev builds.
  // `ServerSelectorScreen` lives in core (dev-gated export) and needs a
  // BalsmApiController; we read it from the provider. In non-dev builds we
  // render a harmless placeholder so the dev-only path is never exercised.
  GoRoute(
    path: '/account/developer',
    name: 'account.developer',
    builder: (context, __) {
      if (FlavorConfig.current.flavor != Flavor.dev) {
        return const SizedBox.shrink();
      }
      // Consumer, not `ProviderScope.containerOf(...).read(...)`: the builder
      // has no ref of its own, and a container read is a one-shot snapshot
      // that never rebuilds if the controller is ever re-bound.
      return Consumer(
        builder: (_, ref, __) => ServerSelectorScreen(
          controller: ref.watch(balsmApiControllerProvider),
        ),
      );
    },
  ),
];
