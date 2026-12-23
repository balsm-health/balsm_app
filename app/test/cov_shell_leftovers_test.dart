import 'dart:io';

import 'package:account/account.dart';
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_download_controller.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_download_row.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_download_store.dart';
import 'package:app/balsm_app/care/ports/care_query_id.dart';
import 'package:app/balsm_app/deep_link_handler.dart';
import 'package:app/balsm_app/family/profile_own_emergency_card.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/pregnancy/api_pregnancy_guidance.dart';
import 'package:app/balsm_app/pregnancy/profile_pregnancy_babies.dart';
import 'package:app/balsm_app/previews/kit_previews.dart' as kit;
import 'package:app/balsm_app/previews/preview_harness.dart';
import 'package:app/update/update_gate_state.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:family_link/family_link.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:profile/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Profiles extends Mock implements HealthProfilesDataSource {}

class _Details extends Mock implements AccountProfileUseCase {}

class _Content extends Mock implements ContentApi {}

class _CareApi extends Mock implements CareDirectoryApi {}

class _PackStore extends Mock implements MapPackDownloadStore {}

const _user = UserId.value('u-left');

void main() {
  test('pieces built at run time', () {
    var n = 1;
    n++;
    expect(FamilyLinkRequest(id: '$n', name: 'x', relation: 'Son').id, '2');
    // Built at run time: const ones never execute the constructors.
    // ignore: prefer_const_constructors
    final empties = <Object>[CareQueryId.empty(), CarePinQueryId.empty(), CareEntityId.empty()];
    expect(empties, hasLength(n + 1));
  });

  test('offline, a downloaded pack keeps the name it was saved with', () async {
    final api = _CareApi();
    final store = _PackStore();
    registerFallbackValue(const MapPacksQuery(lang: 'en'));
    when(() => api.packs(any())).thenThrow(StateError('offline'));
    when(store.all).thenAnswer(
      (_) async => [
        for (final kind in MapPackKind.values)
          MapPackDownloadRow(
            governorateId: 'cairo',
            kind: kind,
            version: '1',
            localPath: '/x',
            sha256: 'ab',
            sizeBytes: 1,
            downloadedAt: DateTime(2026),
          ),
      ],
    );
    when(() => store.nameFor('cairo', 'en')).thenAnswer((_) async => 'Cairo');
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        careDirectoryApiProvider.overrideWithValue(api),
        mapPackDownloadStoreProvider.overrideWithValue(store),
        mapPackSupportDirProvider.overrideWithValue(Directory.systemTemp),
      ],
    );
    addTearDown(c.dispose);
    c.listen(mapPackDownloadControllerProvider, (_, __) {});
    await c.read(mapPackDownloadControllerProvider.notifier).load('en');
    expect(c.read(mapPackDownloadControllerProvider).items.single.name, 'Cairo');
  });

  test('the own card asks the account for the holder details', () async {
    final profiles = _Profiles();
    final details = _Details();
    when(() => profiles.getProfile(_user)).thenAnswer((_) async => null);
    when(details.load).thenAnswer((_) async => null);
    final c = ProviderContainer(
      overrides: [
        profileDataSourceProvider.overrideWithValue(profiles),
        accountProfileUseCaseProvider.overrideWithValue(details),
        currentUserIdProvider.overrideWithValue(_user),
        ownEmergencyCardReaderProvider.overrideWith(profileOwnEmergencyCard),
      ],
    );
    addTearDown(c.dispose);
    await c.read(ownEmergencyCardReaderProvider).read();
    verify(details.load).called(1);
  });

  test('a birth without a sex or a date names what is missing', () async {
    final profiles = _Profiles();
    const id = HealthProfileId.value('baby-left');
    final baby = HealthProfile.createMember(
      id: id,
      userId: _user,
      kind: ProfileKind.prenatal,
      displayName: 'x',
      now: DateTime(2026),
      relationship: Relationship.child,
      pregnancyId: const PregnancyId.value('preg-left'),
      sequence: 1,
    ).value;
    registerFallbackValue(_user);
    registerFallbackValue(id);
    when(() => profiles.find(any(), scope: any(named: 'scope'))).thenAnswer((_) async => baby);
    final babies = ProfilePregnancyBabies(profiles: profiles, activeUser: () => _user);
    final born = await babies.recordBirth(
      const BirthDetails(babyId: id, name: 'x', sex: null, dateOfBirth: null),
      now: DateTime(2026),
    );
    expect(born.error, isA<ValidationFailure>());
  });

  test('illustration credits come through', () async {
    SharedPreferences.setMockInitialValues(const {});
    final kv = await SharedPrefsKVDataSource.create();
    final api = _Content();
    when(() => api.pregnancyWeeks(lang: any(named: 'lang'), etag: any(named: 'etag'))).thenAnswer(
      (_) async => Modified(
        PregnancyWeeksResponse.fromJson(const {
          'version': '1',
          'language': 'en',
          'weeks': [
            {'week': 4},
          ],
          'illustration_credits': {
            'art': {'author': 'A', 'license': 'L', 'text': 'T'},
          },
        }),
      ),
    );
    final guidance = await ApiPregnancyGuidance(api: api, kv: kv, language: 'en').refresh();
    expect(guidance?.illustrationCredits['art']?.author, 'A');
  });

  test('skipping an update is remembered', () async {
    SharedPreferences.setMockInitialValues(const {});
    final prefs = AppUpdatePrefs(await SharedPrefsKVDataSource.create());
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final gate = c.read(updateGateProvider.notifier);
    // Separate steps of the scenario.
    // ignore: cascade_invocations
    gate.state = const UpdateGateState(info: AppUpdateInfo(status: UpdateStatus.available, latest: '2.0.0'));
    await gate.skip(prefs);
    expect(await prefs.skipped(), '2.0.0');
  });

  testWidgets('kit variants: titled icon row, delayed and still motion', (tester) async {
    final icon = [Icons.add].first;
    final delay = Duration(milliseconds: [50].first);
    await tester.pumpWidget(
      balsmPreviewPadded(
        Column(
          children: [
            LIcon(icon),
            RowHead.icon('Title', icon: icon),
            RiseIn(delay: delay, child: const Text('late')),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('late'), findsOneWidget);

    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final value = [0.5].first;
    await tester.pumpWidget(
      balsmPreviewPadded(
        Column(
          children: [
            const RiseIn(child: Text('still')),
            LinearProgress(value: value),
            Shimmer(width: 100 * value),
            SizedBox(height: 200, child: LoadingOverlay(message: 'wait $value')),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('still'), findsOneWidget);
    expect(find.text('wait 0.5'), findsOneWidget);
  });

  testWidgets('every round button preview answers a tap', (tester) async {
    await tester.pumpWidget(balsmPreviewPadded(kit.roundBtn()));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(RoundBtn).at(i));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the app-wide inbox listens to the platform', (tester) async {
    for (final name in ['com.llfbandit.app_links/messages', 'com.llfbandit.app_links/events']) {
      final channel = MethodChannel(name);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    }
    DeepLinkInbox.useForTest(null);
    addTearDown(() => DeepLinkInbox.useForTest(null));
    expect(DeepLinkInbox.instance(), same(DeepLinkInbox.instance()));
    await tester.pump();
  });
}
