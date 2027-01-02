import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:core/core.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flag_overrides.dart';

/// A finished backup from an hour ago.
final SyncStatus backedUp =
    SyncStatus(state: SyncState.synced, lastSyncedAt: DateTime.now().subtract(const Duration(hours: 1)));

/// [n] synthetic family members.
List<FamilyMember> familyOf(int n) => List.generate(
      n,
      (i) => FamilyMember(
        id: HealthProfileId.value('test-member-$i'),
        kind: ProfileKind.dependent,
        displayName: 'Member $i',
      ),
    );

const FamilyMember unborn =
    FamilyMember(id: HealthProfileId.value('test-baby'), kind: ProfileKind.prenatal, displayName: 'Baby');

/// App state with backup [on] to [target], in [lang].
Future<PatientAppState> backupState({
  bool on = true,
  BackupTarget target = BackupTarget.drive,
  LanguageCode lang = LanguageCode.en,
}) async {
  final s = PatientAppState()
    ..attachFlags(flagsWith({AppFlags.cloudBackup: true}))
    // Assigned rather than setLang(), which also writes prefs.
    ..lang = lang;
  await s.backup.setTarget(target);
  await s.backup.setEnabled(on);
  return s;
}

/// Pumps [home] on a phone for an account with [members] family members and
/// a measured phone; [status] defaults to [backedUp].
Future<ProviderContainer> pumpProfilesData(
  WidgetTester tester,
  PatientAppState state,
  Widget home, {
  SyncStatus? status,
  int members = 2,
  double textScale = 1,
  Size size = const Size(390, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    retry: noProviderRetry,
    overrides: [
      backupPrefsProvider.overrideWith((_) => state.backup),
      familyMembersProvider.overrideWith((_) => Stream.value(familyOf(members))),
      storageUsageProvider.overrideWith((_) async => const StorageUsage({UsageCategory.scans: 4 << 20})),
    ],
  );
  addTearDown(container.dispose);
  container.read(syncStatusProvider.notifier).current = status ?? backedUp;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: AppScope(
        state: state,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Directionality(textDirection: state.dir, child: child!),
          ),
          home: home,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Taps the "Profiles and data" row and waits for its sheet.
Future<void> openProfilesData(WidgetTester tester) async {
  await tester.tap(find.bySemanticsIdentifier('storage.profilesData'));
  await tester.pumpAndSettle();
}
