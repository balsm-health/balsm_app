/// Harness for the `cov_shell_` suites: the whole signed-in app over an
/// in-memory store, with every platform channel it opens answered.
library;

import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/care/ports/care_directory_repository.dart';
import 'package:app/balsm_app/deep_link_handler.dart';
import 'package:app/balsm_app/family/profile_family_members.dart';
import 'package:app/balsm_app/maintenance/maintenance_controller.dart';
import 'package:app/balsm_app/pregnancy/api_pregnancy_guidance.dart';
import 'package:app/balsm_app/pregnancy/profile_pregnancy_babies.dart';
import 'package:app/balsm_app/shell.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:family/family.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:profile/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

const covUser = UserId.value('u-cov-shell');
const covSelf = HealthProfileId.value('hp-cov-shell');

const covSummary = AccountSummary(
  id: covUser,
  handle: 'jane_doe',
  displayName: 'Jane Doe',
  countryCode: 'EG',
  preferredLanguage: 'en',
  deletionState: 'ACTIVE',
);

class MockCareTeamSync extends Mock implements CareTeamSyncService {}

// The shell hooks `debugPrint` into its log buffer; the binding insists on the
// original being back before a test ends.
// Null until a shell is pumped.
// ignore: use_late_for_private_fields_and_variables
void Function(String?, {int? wrapWidth})? _print;

/// A maintenance controller the test moves by hand.
class CovMaintenance extends MaintenanceController {
  CovMaintenance([this.initial = const MaintenanceStatus(mode: MaintenanceMode.off)]);

  final MaintenanceStatus initial;
  int checks = 0;

  @override
  MaintenanceStatus build() => initial;

  @override
  Future<void> check() async => checks++;

  // Reads as an action in tests.
  // ignore: use_setters_to_change_properties
  void move(MaintenanceStatus next) => state = next;
}

void _channel(WidgetTester tester, String name, Object? Function(MethodCall call) answer) {
  final channel = MethodChannel(name);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async => answer(c));
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
}

/// The plugins the shell opens: deep links and the accelerometer. Returns the
/// stream that delivers links to the app.
StreamController<Uri> mockShellPlugins(WidgetTester tester) {
  _channel(tester, 'dev.fluttercommunity.plus/sensors/method', (_) => null);
  _channel(tester, 'dev.fluttercommunity.plus/sensors/user_accel', (_) => null);
  final links = StreamController<Uri>.broadcast(sync: true);
  DeepLinkInbox.useForTest(DeepLinkInbox.forTest(links.stream));
  addTearDown(() => DeepLinkInbox.useForTest(null));
  return links;
}

typedef ShellApp = ({
  PatientAppState state,
  ProviderContainer container,
  CovMaintenance maintenance,
  MockCareTeamSync sync,
  StreamController<Uri> links,
  StreamController<bool> online,
});

/// Pumps [PatientApp] on [route] and lets the splash finish.
Future<ShellApp> pumpShell(
  WidgetTester tester, {
  String route = 'app',
  Size size = const Size(402, 1400),
  UserId? user = covUser,
  MaintenanceStatus status = const MaintenanceStatus(mode: MaintenanceMode.off),
  List<Override> overrides = const [],
  Future<AccountSummary?> Function(Ref ref)? account,
  DateTime Function() now = DateTime.now,
  PatientAppState? state,
  bool boot = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  _print = debugPrint;
  FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.dev);
  final links = mockShellPlugins(tester);
  final online = StreamController<bool>.broadcast(sync: true);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  SharedPreferences.setMockInitialValues(const {});
  final kv = await SharedPrefsKVDataSource.create();
  final consent = await AnalyticsConsent.load(kv);
  final replay = await ReplayConsent.load(kv);
  final s = (state ?? PatientAppState())..route = route;
  final maintenance = CovMaintenance(status);
  final sync = MockCareTeamSync();
  registerFallbackValue(covSelf);
  when(() => sync.sync(any())).thenAnswer((_) async {});
  final container = ProviderContainer(
    retry: noProviderRetry,
    overrides: [
      patientAppStateProvider.overrideWith((ref) => s),
      featureFlagsProvider.overrideWithValue(s.flags),
      maintenanceProvider.overrideWith(() => maintenance),
      appDatabaseProvider.overrideWithValue(db),
      currentUserIdProvider.overrideWithValue(user),
      globalKVDataSourceProvider.overrideWithValue(kv),
      analyticsConsentProvider.overrideWith((ref) => consent),
      replayConsentProvider.overrideWith((ref) => replay),
      userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
      familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
      pregnancyBabiesPortProvider.overrideWith(profilePregnancyBabiesPort),
      contentApiProvider.overrideWithValue(FakeContentApi()),
      pregnancyGuidanceSourceProvider.overrideWith(apiPregnancyGuidanceSource),
      accountSummaryProvider.overrideWith(account ?? (ref) async => covSummary),
      careTeamSyncServiceProvider.overrideWithValue(sync),
      onlineProvider.overrideWith((ref) => online.stream),
      deviceLocationProvider.overrideWith((ref) async => (position: const LatLng(31.2, 29.9), issue: null)),
      carePinsProvider.overrideWith((ref) async => const CarePinResults.fresh([])),
      careDirectoryProvider.overrideWith((ref) async => const CareResults.fresh([])),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: PatientApp(navObservers: const [], now: now)),
  );
  if (boot) {
    await tester.pump(const Duration(milliseconds: 2400));
    await frames(tester);
  }
  return (state: s, container: container, maintenance: maintenance, sync: sync, links: links, online: online);
}

/// Some screens never come to rest (spinners, the map), so frames, not settle.
Future<void> frames(WidgetTester tester, [int count = 8]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Takes the app down and lets its timers run out, so the database can close.
Future<void> unmountShell(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
  await tester.pumpAndSettle();
  debugPrint = _print!;
}

/// The four guidelines.
Future<void> expectGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}
