import 'dart:io';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_download_controller.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_list_item.dart';
import 'package:app/balsm_app/care/ports/care_directory_repository.dart';
import 'package:app/balsm_app/screens/care_import_sheet.dart';
import 'package:app/balsm_app/screens/care_team_screen.dart';
import 'package:app/balsm_app/screens/map_packs_sheet.dart';
import 'package:app/balsm_app/screens/map_screen.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:profile/profile.dart';

/// Care team, contact import, care map and map packs against Flutter's four
/// accessibility guidelines, with data and empty. Every name is invented.
const _at = LatLng(30.0444, 31.2357);
const _place = CareEntity(
  id: 'p',
  type: CareEntityType.pharmacy,
  name: (en: 'Test Pharmacy', ar: 'صيدلية تجريبية'),
  addr: (en: 'Test Street', ar: 'شارع تجريبي'),
  distance: '0.3 km',
  hours: '24 h',
  rating: '4.5',
  phone: '000',
  position: _at,
);

class _Repo implements CareDirectoryRepository {
  _Repo(this.places);
  final List<CareEntity> places;

  @override
  Future<CarePinResults> pins(
    LatLng center,
    CareSearch search, {
    bool noFloor = false,
    CancelToken? cancelToken,
  }) async =>
      CarePinResults.fresh([for (final e in places) CarePin.of(e)]);

  @override
  Future<CareResults> nearby(LatLng center, CareSearch search, {CancelToken? cancelToken}) async =>
      CareResults.fresh(places);

  @override
  Future<CareEntity?> byId(String id, LatLng center, {CancelToken? cancelToken}) async => places.firstOrNull;
}

class _Packs extends StateNotifier<MapPackDownloadState> implements MapPackDownloadController {
  _Packs(super._state);

  @override
  Future<void> load(String lang) async {}
  @override
  Future<void> download(String governorateId) async {}
  @override
  void cancel(String governorateId) {}
  @override
  Future<void> delete(String governorateId) async {}
}

class _Picker implements ContactPicker {
  _Picker(this.batch);
  final List<ImportedContact> batch;

  @override
  bool get isAvailable => true;

  @override
  Future<List<ImportedContact>?> pick() async => batch;
}

final _team = [
  CareProvider(
    id: const CareProviderId.value('cp'),
    healthProfileId: const HealthProfileId.value('hp'),
    type: CareProviderType.doctor,
    name: 'Test Doctor',
    specialty: 'Test specialty',
    phone: '000',
    mapUrl: 'https://maps.example.test/x',
    notes: 'Test note',
    createdAt: DateTime.utc(2026),
  ),
  CareProvider(
    id: const CareProviderId.value('cp2'),
    healthProfileId: const HealthProfileId.value('hp'),
    type: CareProviderType.lab,
    name: 'Test Lab',
    createdAt: DateTime.utc(2026),
  ),
];

void main() {
  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<PatientAppState> pump(
    WidgetTester tester,
    Widget screen, {
    List<Override> overrides = const [],
    double height = 1400,
  }) async {
    final state = PatientAppState();
    // The map's tile cache asks for a directory.
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, (_) async => Directory.systemTemp.path);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null));
    tester.view.physicalSize = Size(402, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Map tiles cannot load in a test; those failures are not the screen's.
    final report = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.library != 'image resource service') report?.call(d);
    };
    addTearDown(() => FlutterError.onError = report);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: overrides,
        child: AppScope(state: state, child: MaterialApp(home: Scaffold(body: screen))),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    FlutterError.onError = report;
    return state;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  List<Override> careTeam(List<CareProvider> team) => [
        careTeamProvider.overrideWith((ref) => Stream.value(team)),
        careProviderFilesProvider.overrideWith((ref, id) => Stream.value(const [])),
      ];

  for (final (name, team) in [('data', _team), ('empty', <CareProvider>[])]) {
    testWidgets('care team, $name', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const CareTeamScreen(), overrides: careTeam(team));
      await expectAccessible(tester);
      handle.dispose();
    });
  }

  for (final (name, provider) in [('edit', _team.first), ('add', null)]) {
    testWidgets('provider form, $name', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, AddCareProviderSheet(provider: provider), overrides: careTeam(_team), height: 2000);
      await expectAccessible(tester);
      handle.dispose();
    });
  }

  for (final (name, batch) in [
    (
      'data',
      <ImportedContact>[
        ImportedContact(id: '1', name: 'Test Person', phones: const ['000']),
      ]
    ),
    ('empty', <ImportedContact>[]),
  ]) {
    testWidgets('contact import, $name', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        const CareImportSheet(),
        overrides: [...careTeam(const []), contactPickerProvider.overrideWithValue(_Picker(batch))],
      );
      await expectAccessible(tester);
      handle.dispose();
    });
  }

  List<Override> map(List<CareEntity> places) => [
        careDirectoryRepositoryProvider.overrideWithValue(_Repo(places)),
        deviceLocationProvider.overrideWith((ref) async => (position: _at, issue: null)),
      ];

  for (final (name, places) in [
    ('data', const [_place]),
    ('empty', const <CareEntity>[]),
  ]) {
    testWidgets('care map and list, $name', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(tester, const MapScreen(), overrides: map(places), height: 874);
      await expectAccessible(tester);
      await tester.tap(find.text(s.strings.care.map_list));
      await settle(tester);
      await expectAccessible(tester);
      handle.dispose();
    });
  }

  testWidgets('a place card names the place as a heading and labels Close', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pump(tester, const MapScreen(), overrides: map(const [_place]), height: 874);
    tester.semantics.tap(
      find.semantics.byLabel(s.strings.care.map_a11y_pin(CareEntityType.pharmacy.spokenLabel(s.strings.care))),
    );
    await settle(tester);
    expect(tester.getSemantics(find.text('Test Pharmacy')), isSemantics(isHeader: true, label: 'Test Pharmacy'));
    expect(find.bySemanticsLabel(s.strings.common.a11y_close), findsOne);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('care team: card headings, a named edit button and the applied filter', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await pump(tester, const CareTeamScreen(), overrides: careTeam(_team));
    final c = s.strings.care;
    expect(tester.getSemantics(find.text('Test Doctor')), isSemantics(isHeader: true));
    expect(find.bySemanticsLabel('${c.care_edit} Test Doctor'), findsOne);
    expect(tester.getSemantics(find.text(c.care_all)), isSemantics(isButton: true, isSelected: true));
    handle.dispose();
  });

  for (final (name, items) in [
    (
      'data',
      const [
        MapPackListItem(
          governorateId: '1',
          name: 'Test Region',
          bounds: [0, 0, 0, 0],
          totalSizeBytes: 1,
          availability: MapPackAvailability.notDownloaded,
        ),
        MapPackListItem(
          governorateId: '2',
          name: 'Test Area',
          bounds: [0, 0, 0, 0],
          totalSizeBytes: 1,
          availability: MapPackAvailability.downloaded,
        ),
      ],
    ),
    ('empty', const <MapPackListItem>[]),
  ]) {
    testWidgets('map packs, $name', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await pump(
        tester,
        Builder(
          builder: (context) => TextButton(onPressed: () => showMapPacksSheet(context), child: const Text('open')),
        ),
        overrides: [
          mapPackDownloadControllerProvider.overrideWith(
            (ref) => _Packs(MapPackDownloadState(items: items, loading: false, offline: true)),
          ),
        ],
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      expect(tester.getSemantics(find.text(s.strings.map_packs.title)), isSemantics(isHeader: true));
      for (final item in items) {
        expect(find.bySemanticsLabel(RegExp(', ${item.name}\$')), findsOne);
      }
      await expectAccessible(tester);
      handle.dispose();
    });
  }
}
