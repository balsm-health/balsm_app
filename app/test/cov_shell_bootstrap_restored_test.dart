import 'package:app/balsm_app/auth/go_online_controller.dart';
import 'package:app/balsm_app/prefs.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:profile/profile.dart';

import 'support/cov_shell_boot.dart';
import 'support/cov_shell_harness.dart';

void main() {
  testWidgets(
    'a restored online session is picked up, with the edge-to-edge bar on Android',
    (tester) async {
      final (_, keys) = bootDevice(tester);
      final print = debugPrint;
      keys[OfflineAccountService.kUserId] = bootUser.value;
      keys[kAccountModeKey] = AccountMode.online.wire;
      keys[OfflineAccountService.kRefreshToken] = 'refresh';
      keys[GoOnlineController.kLocalId] = bootUser.value;
      await tester.runAsync(() async {
        await PatientAppPrefs(await SharedPrefsKVDataSource.create()).setSignedIn(true);
      });
      final profiles = BootProfiles();
      when(() => profiles.getProfile(bootUser)).thenAnswer(
        (_) async => HealthProfile.createMember(
          id: const HealthProfileId.value('hp-boot'),
          userId: bootUser,
          kind: ProfileKind.dependent,
          displayName: 'x',
          now: DateTime(2026),
          relationship: Relationship.child,
          dateOfBirth: DateTime(2020),
          sex: Sex.female,
        ).value,
      );
      final container = await boot(tester, overrides: [profileDataSourceProvider.overrideWithValue(profiles)]);
      expect(container.read(currentUserIdProvider), bootUser);
      await tester.runAsync(() async {
        final card = await container.read(emergencySnapshotReaderProvider).readSnapshot();
        expect(card?.allergyNames, isEmpty);
        await container.read(careTeamSyncServiceProvider).sync(covSelf);
      });
      await bootIo(tester);
      await bootDown(tester, container);
      debugPrint = print;
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );
}
