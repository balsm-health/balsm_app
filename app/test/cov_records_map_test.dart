import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_download_controller.dart';
import 'package:app/balsm_app/care/map_packs/map_pack_list_item.dart';
import 'package:app/balsm_app/care/ports/care_directory_repository.dart';
import 'package:app/balsm_app/kit.dart';
import 'package:app/balsm_app/screens/map_screen.dart';
import 'package:app/balsm_app/screens/map_view.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Nearby care map, its list and the offline map packs sheet. Every place here
/// is invented by the test.
const _cairo = LatLng(30.0444, 31.2357);

const _full = CareEntity(
  id: 'full',
  type: CareEntityType.pharmacy,
  name: (en: 'Test Pharmacy', ar: 'صيدلية تجريبية'),
  addr: (en: 'Test Street', ar: 'شارع تجريبي'),
  distance: '0.3 km',
  hours: '24 h',
  rating: '4.5',
  phone: '000 1',
  position: _cairo,
);
const _bare = CareEntity(
  id: 'bare',
  type: CareEntityType.lab,
  name: (en: 'Test Lab', ar: 'معمل تجريبي'),
  addr: (en: '', ar: ''),
  distance: '',
  hours: '',
  rating: '',
  phone: '',
  position: LatLng(30.0600, 31.2500),
);

class _Repo implements CareDirectoryRepository {
  _Repo(this.entities, {this.stale = false, List<CarePin>? pins})
      : pinList = pins ?? [for (final e in entities) CarePin.of(e)];
  final List<CareEntity> entities;
  final List<CarePin> pinList;
  final bool stale;
  int pinCalls = 0;

  /// Set to hold or fail the card's lookup.
  Future<CareEntity?> Function(String id)? lookup;

  @override
  Future<CarePinResults> pins(
    LatLng center,
    CareSearch search, {
    bool noFloor = false,
    CancelToken? cancelToken,
  }) async {
    pinCalls++;
    return CarePinResults(pins: pinList, stale: stale);
  }

  @override
  Future<CareResults> nearby(LatLng center, CareSearch search, {CancelToken? cancelToken}) async =>
      CareResults.fresh(entities);

  @override
  Future<CareEntity?> byId(String id, LatLng center, {CancelToken? cancelToken}) =>
      lookup?.call(id) ?? Future.value(entities.where((e) => e.id == id).firstOrNull);
}

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  bool throws = false;
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    if (throws) throw PlatformException(code: 'none');
    launched.add(url);
    return true;
  }
}

class _Packs extends StateNotifier<MapPackDownloadState> implements MapPackDownloadController {
  _Packs(super._state);
  final calls = <String>[];

  @override
  Future<void> load(String lang) async => calls.add('load $lang');

  @override
  Future<void> download(String governorateId) async => calls.add('download $governorateId');

  @override
  void cancel(String governorateId) => calls.add('cancel $governorateId');

  @override
  Future<void> delete(String governorateId) async => calls.add('delete $governorateId');
}

MapPackListItem _pack(String id, MapPackAvailability a) => MapPackListItem(
      governorateId: id,
      bounds: const [31, 30, 32, 31],
      name: 'Region $id',
      availability: a,
      totalSizeBytes: 2 * 1024 * 1024,
      progress: 0.4,
    );

void main() {
  late _Launcher launcher;
  late PatientAppState state;
  late ProviderContainer container;
  final events = <(String, Object?)>[];

  setUp(() {
    launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    events.clear();
  });

  // Tests have no network, so every map tile fails to load; those failures are
  // the tile images, not the screen under test.
  void mapTest(String name, Future<void> Function(WidgetTester tester) body) {
    testWidgets(name, (tester) async {
      final report = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.library != 'image resource service') report?.call(d);
      };
      try {
        await body(tester);
      } finally {
        FlutterError.onError = report;
      }
    });
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    _Repo? repo,
    Widget? home,
    Future<DeviceLocation> Function()? location,
    List<Override> extra = const [],
    bool ar = false,
    bool noFloor = false,
    MapView? saved,
  }) async {
    state = PatientAppState();
    if (ar) state.setLang(LanguageCode.ar);
    container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        careDirectoryRepositoryProvider.overrideWithValue(repo ?? _Repo(const [_full, _bare])),
        deviceLocationProvider.overrideWith(
          (ref) => location?.call() ?? Future.value((position: null, issue: DeviceLocationIssue.denied)),
        ),
        devFlagProvider(kFlagMapNoZoomFloor).overrideWithValue(noFloor),
        ...extra,
      ],
    );
    addTearDown(container.dispose);
    final open = saved;
    container.read(mapViewProvider.notifier).remember(
          open?.center ?? _cairo,
          open?.zoom ?? 14,
          placed: open?.placed ?? true,
        );
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(
          state: state,
          child: MaterialApp(
            builder: (_, child) => Directionality(textDirection: state.dir, child: child!),
            // Not const: the constructor itself is under test coverage.
            // ignore: prefer_const_constructors
            home: home ?? MapScreen(),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await settle(tester);
  }

  Finder pin(CareEntityType t) =>
      find.bySemanticsLabel(state.strings.care.map_a11y_pin(t.spokenLabel(state.strings.care)));
  void pinTap(WidgetTester tester, CareEntityType t) =>
      tester.widget<GestureDetector>(find.descendant(of: pin(t), matching: find.byType(GestureDetector))).onTap!();

  Finder found(int n) => find.text(state.strings.care.map_found_count(n));
  Future<void> toList(WidgetTester tester) => tap(tester, find.text(state.strings.care.map_list));

  group('pins and cards', () {
    mapTest('a pin opens its card, which calls and gives directions, and closes', (tester) async {
      await pump(tester);
      final c = state.strings.care;
      await tap(tester, pin(CareEntityType.pharmacy));
      expect(find.text('Test Pharmacy'), findsOne);
      expect(find.text('4.5 / 5'), findsOne);
      expect(find.text('24 h'), findsOne);
      await tap(tester, find.text(c.map_call));
      await tap(tester, find.text(c.map_directions));
      expect(launcher.launched, ['tel:0001', careDirectionsUrl(_full)]);
      launcher.throws = true;
      await tap(tester, find.text(c.map_call));
      expect(tester.takeException(), isNull);
      await tap(tester, find.byIcon(LucideIcons.x).last);
      expect(find.text('Test Pharmacy'), findsNothing);
    });

    mapTest('tapping the pin again, or outside the card, closes it', (tester) async {
      await pump(tester);
      await tap(tester, pin(CareEntityType.pharmacy));
      // The card covers the pin now; a screen reader still activates it.
      pinTap(tester, CareEntityType.pharmacy);
      await settle(tester);
      expect(find.text('Test Pharmacy'), findsNothing);
      await tap(tester, pin(CareEntityType.pharmacy));
      // Empty map just above the card.
      await tester.tapAt(tester.getTopLeft(find.byType(RiseIn)) + const Offset(30, -12));
      await settle(tester);
      expect(find.text('Test Pharmacy'), findsNothing);
    });

    mapTest('a spinner while the place loads, then nothing if it is gone', (tester) async {
      final answer = Completer<CareEntity?>();
      final repo = _Repo(const [_full])..lookup = (_) => answer.future;
      await pump(tester, repo: repo);
      await tap(tester, pin(CareEntityType.pharmacy));
      expect(find.byType(CircularProgressIndicator), findsOne);
      answer.complete(null);
      await settle(tester);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Test Pharmacy'), findsNothing);
    });

    mapTest('a lookup that fails shows no card', (tester) async {
      final repo = _Repo(const [_full])..lookup = (_) => Future.error(StateError('offline'));
      await pump(tester, repo: repo);
      await tap(tester, pin(CareEntityType.pharmacy));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Test Pharmacy'), findsNothing);
    });

    mapTest('a screen reader hears each card as it opens', (tester) async {
      final spoken = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(SystemChannels.accessibility, (m) async {
        final message = m! as Map;
        final data = message['data'] as Map;
        if (message['type'] == 'announce') spoken.add(data['message'] as String);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(SystemChannels.accessibility, null),
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final handle = tester.ensureSemantics();
      await pump(tester);
      await tap(tester, pin(CareEntityType.pharmacy));
      expect(spoken, contains(mapPlaceSpoken(state, _full)));
      // The same place fetched again is not announced again.
      final said = spoken.length;
      container.invalidate(careEntityProvider(_full.id));
      await settle(tester);
      expect(spoken, hasLength(said));
      // The card's lab pin is tapped with the first card still up.
      pinTap(tester, CareEntityType.lab);
      await settle(tester);
      expect(spoken, contains(mapPlaceSpoken(state, _bare)));
      expect(mapPlaceSpoken(state, _bare), isNot(contains('km')));
      handle.dispose();
    });

    mapTest('pins and clusters are activated by a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      CarePin at(int i) => CarePin(id: 'c$i', type: CareEntityType.clinic, position: _cairo);
      await pump(tester, repo: _Repo(const [], pins: [at(0), at(1), CarePin.of(_bare)]));
      final before = container.read(mapViewProvider)!.zoom;
      tester.semantics.tap(find.semantics.byLabel(state.strings.care.map_a11y_cluster(2)));
      await settle(tester);
      expect(container.read(mapViewProvider)!.zoom, before + 2);
      await tester.tap(find.byType(FlutterMap));
      await settle(tester);
      handle.dispose();
    });

    mapTest('a screen reader activating a pin opens its card', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      tester.semantics.tap(
        find.semantics.byLabel(state.strings.care.map_a11y_pin(CareEntityType.lab.spokenLabel(state.strings.care))),
      );
      await settle(tester);
      expect(find.text('Test Lab'), findsOne);
      handle.dispose();
    });

    mapTest('a cluster zooms in when tapped, and big ones are abbreviated', (tester) async {
      CarePin at(int i) => CarePin(id: 'p$i', type: CareEntityType.clinic, position: _cairo);
      await pump(tester, repo: _Repo(const [], pins: [for (var i = 0; i < 1200; i++) at(i)]));
      expect(find.text('1.2k'), findsOne);
      final before = container.read(mapViewProvider)!.zoom;
      await tap(tester, find.bySemanticsLabel(state.strings.care.map_a11y_cluster(1200)));
      expect(container.read(mapViewProvider)!.zoom, before + 2);
    });

    mapTest('clusters at the zoom the map opens on, before any pan', (tester) async {
      // Two places ~100 m apart: one dot from far out, two pins close up.
      const near = [
        CarePin(id: 'a', type: CareEntityType.clinic, position: _cairo),
        CarePin(id: 'b', type: CareEntityType.lab, position: LatLng(30.0453, 31.2357)),
      ];
      await pump(tester, repo: _Repo(const [], pins: near), saved: (center: _cairo, zoom: 18, placed: true));
      expect(pin(CareEntityType.lab), findsOne);
      expect(find.bySemanticsLabel(state.strings.care.map_a11y_cluster(2)), findsNothing);
    });

    mapTest('shows the own-position dot and stale places as offline', (tester) async {
      await pump(
        tester,
        repo: _Repo(const [_full], stale: true),
        location: () => Future.value((position: _cairo, issue: null)),
      );
      expect(find.text(state.strings.common.offline_stale_places), findsOne);
      expect(find.text(state.strings.common.offline_badge), findsOne);
    });

    mapTest('the credits open and close', (tester) async {
      await pump(tester);
      await tap(tester, find.byTooltip(state.strings.care.map_credits_a11y));
      expect(find.textContaining('Overture', findRichText: true), findsOne);
      await tap(tester, find.byTooltip(state.strings.common.a11y_close));
    });
  });

  group('search and filters', () {
    mapTest('typing narrows the list, clear restores it, and both close the card', (tester) async {
      await pump(tester);
      final c = state.strings.care;
      await tap(tester, pin(CareEntityType.pharmacy));
      await tester.enterText(find.byType(TextField), 'lab');
      await settle(tester);
      expect(find.text('Test Pharmacy'), findsNothing);
      await tap(tester, find.bySemanticsLabel(c.map_clear));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      await tap(tester, pin(CareEntityType.pharmacy));
      await tester.enterText(find.byType(TextField), '');
      await settle(tester);
      await tap(tester, pin(CareEntityType.pharmacy));
      await tap(tester, pin(CareEntityType.pharmacy));
      await tester.enterText(find.byType(TextField), 'pharm');
      await settle(tester);
      await toList(tester);
      expect(find.text('Test Pharmacy'), findsOne);
      expect(find.text('Test Lab'), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await settle(tester);
      expect(find.text(c.map_no_results), findsOne);
      await tap(tester, find.bySemanticsLabel(c.map_clear));
      expect(find.text('Test Lab'), findsOne);
    });

    mapTest('clearing the text closes an open card', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'Test');
      await settle(tester);
      await tap(tester, pin(CareEntityType.pharmacy));
      await tap(tester, find.bySemanticsLabel(state.strings.care.map_clear));
      expect(find.text('4.5 / 5'), findsNothing);
    });

    mapTest('the type menu ticks several types and All clears them', (tester) async {
      await pump(tester);
      final c = state.strings.care;
      final trigger = find.bySemanticsLabel(RegExp(c.map_type_a11y));
      await tap(tester, pin(CareEntityType.pharmacy));
      await tap(tester, find.byIcon(LucideIcons.chevronDown));
      await tap(tester, find.widgetWithText(MenuItemButton, CareEntityType.pharmacy.label(c)));
      expect(found(1), findsOne);
      expect(find.text('4.5 / 5'), findsNothing);
      await tap(tester, find.widgetWithText(MenuItemButton, CareEntityType.lab.label(c)));
      expect(find.text(c.map_n_types('2')), findsOne);
      expect(found(2), findsOne);
      await tap(tester, find.widgetWithText(MenuItemButton, c.map_all));
      expect(container.read(careSearchProvider).types, isEmpty);
      await tap(tester, find.byIcon(LucideIcons.chevronDown));
      expect(find.byType(MenuItemButton), findsNothing);
      expect(trigger, findsWidgets);
    });

    mapTest('a deep-link filter is applied on mount and again on a new request', (tester) async {
      await pump(
        tester,
        home: const MapScreen(filterRequest: MapFilterRequest(types: {CareEntityType.lab}, serial: 1)),
      );
      expect(container.read(careSearchProvider).types, {CareEntityType.lab});
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: AppScope(
            state: state,
            child: const MaterialApp(
              home: MapScreen(filterRequest: MapFilterRequest(types: {CareEntityType.pharmacy}, serial: 2)),
            ),
          ),
        ),
      );
      await settle(tester);
      expect(container.read(careSearchProvider).types, {CareEntityType.pharmacy});
    });

    mapTest('no results can be cleared from the map', (tester) async {
      await pump(tester, repo: _Repo(const []));
      final c = state.strings.care;
      await tester.enterText(find.byType(TextField), 'zzz');
      await settle(tester);
      expect(find.text(c.map_no_results), findsOne);
      await tap(tester, find.text(c.map_clear));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    });

    mapTest('zoomed out past the floor says to zoom in', (tester) async {
      await pump(tester, repo: _Repo(const []), saved: (center: _cairo, zoom: 5, placed: true));
      expect(find.text(state.strings.care.map_zoomed_out), findsOne);
      expect(find.text(state.strings.care.map_clear), findsNothing);
    });

    mapTest('with the no-floor flag a zoomed-out map just says no results', (tester) async {
      await pump(tester, repo: _Repo(const []), noFloor: true, saved: (center: _cairo, zoom: 5, placed: true));
      expect(find.text(state.strings.care.map_no_results), findsOne);
    });

    mapTest('panning offers to search the area, and searching takes the offer', (tester) async {
      final repo = _Repo(const [_full]);
      await pump(tester, repo: repo);
      final c = state.strings.care;
      await tester.drag(find.byType(FlutterMap), const Offset(-250, -100));
      await settle(tester);
      expect(container.read(mapPanProvider).area, isNotNull);
      final calls = repo.pinCalls;
      await tap(tester, find.text(c.map_search_area));
      expect(find.text(c.map_search_area), findsNothing);
      expect(repo.pinCalls, greaterThan(calls));
    });
  });

  group('the list', () {
    mapTest('a row opens the map on that place', (tester) async {
      await pump(tester);
      await toList(tester);
      expect(find.text('24 h'), findsOne);
      await tap(tester, find.text('Test Lab'));
      expect(find.byType(FlutterMap), findsOne);
      expect(find.text('Test Lab'), findsOne);
      expect(container.read(mapViewProvider)!.center, _bare.position);
    });
  });

  group('recenter', () {
    mapTest('a position already known opens the map there', (tester) async {
      const me = LatLng(31.2001, 29.9187);
      await pump(
        tester,
        home: const SizedBox(),
        location: () => Future.value((position: me, issue: null)),
        saved: (center: _cairo, zoom: 11, placed: false),
      );
      container.listen(deviceLocationProvider, (_, __) {});
      await settle(tester);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: AppScope(state: state, child: const MaterialApp(home: MapScreen())),
        ),
      );
      await settle(tester);
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      expect(map.options.initialCenter, me);
    });

    for (final (issue, pick) in <(DeviceLocationIssue?, String Function(PatientAppState))>[
      (DeviceLocationIssue.serviceOff, (s) => s.strings.care.loc_off),
      (DeviceLocationIssue.denied, (s) => s.strings.care.loc_denied),
      (DeviceLocationIssue.deniedForever, (s) => s.strings.care.loc_denied),
      (DeviceLocationIssue.unavailable, (s) => s.strings.care.loc_unavailable(s.gender)),
    ]) {
      mapTest('says why there is no position: ${issue?.name}', (tester) async {
        await pump(tester, location: () => Future.value((position: null, issue: issue)));
        await tap(tester, find.byIcon(LucideIcons.locateFixed));
        expect(find.text(pick(state)), findsOne);
      });
    }

    mapTest('moves to the position and searches around it', (tester) async {
      const me = LatLng(31.2001, 29.9187);
      var fix = Future<DeviceLocation>.value((position: null, issue: DeviceLocationIssue.denied));
      await pump(tester, location: () => fix);
      fix = Future.value((position: me, issue: null));
      await tap(tester, find.byIcon(LucideIcons.locateFixed));
      expect(container.read(mapViewProvider)!.center.latitude, closeTo(me.latitude, 1e-4));
      expect(container.read(careSearchProvider).focus, me);
    });

    mapTest('an unplaced view opens on the fallback until the position arrives', (tester) async {
      final fix = Completer<DeviceLocation>();
      await pump(tester, location: () => fix.future, saved: (center: _cairo, zoom: 11, placed: false));
      fix.complete((position: const LatLng(31.2001, 29.9187), issue: null));
      await settle(tester);
      expect(container.read(mapViewProvider)!.placed, isTrue);
    });
  });

  test('pan offers compare by value', () {
    const area = CareArea(center: _cairo, radiusKm: 2, tooZoomedOut: false);
    // Not const: a second instance is what is being compared.
    // ignore: prefer_const_constructors
    final same = CareArea(center: _cairo, radiusKm: 2, tooZoomedOut: false);
    expect(same, area);
    expect(same.hashCode, area.hashCode);
    // ignore: prefer_const_constructors, a second instance on purpose
    final pan = MapPan(area: area, offered: true);
    expect(pan, MapPan(area: same, offered: true));
    expect(pan.hashCode, MapPan(area: same, offered: true).hashCode);
    expect(pan, isNot(const MapPan()));
  });

  group('map packs', () {
    Future<_Packs> openPacks(WidgetTester tester, MapPackDownloadState initial) async {
      final packs = _Packs(initial);
      await pump(tester, extra: [mapPackDownloadControllerProvider.overrideWith((ref) => packs)]);
      await tap(tester, find.byIcon(LucideIcons.download).last);
      return packs;
    }

    mapTest('each pack state offers its own action', (tester) async {
      tester.view.physicalSize = const Size(402, 1600);
      final packs = await openPacks(
        tester,
        MapPackDownloadState(
          offline: true,
          items: [
            _pack('1', MapPackAvailability.notDownloaded),
            _pack('2', MapPackAvailability.updateAvailable),
            _pack('3', MapPackAvailability.failed),
            _pack('4', MapPackAvailability.downloading),
            _pack('5', MapPackAvailability.downloaded),
          ],
        ),
      );
      final m = state.strings.map_packs;
      expect(find.text(m.offline_notice), findsOne);
      expect(find.text('2.0 MB · 40%'), findsOne);
      expect(find.text('2.0 MB · ${m.failed(state.gender)}'), findsOne);
      for (final label in [m.download, m.update, m.retry, m.cancel, m.delete]) {
        await tester.ensureVisible(find.text(label));
        await tap(tester, find.text(label));
      }
      expect(packs.calls, ['load en', 'download 1', 'download 2', 'download 3', 'cancel 4', 'delete 5']);
      await tap(tester, find.byIcon(LucideIcons.x).last);
      expect(find.text(m.title), findsNothing);
    });

    mapTest('a spinner while the list first loads', (tester) async {
      await openPacks(tester, const MapPackDownloadState());
      expect(find.byType(CircularProgressIndicator), findsOne);
    });
  });
}
