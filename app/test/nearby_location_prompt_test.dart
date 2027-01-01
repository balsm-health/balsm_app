import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/care/ports/care_directory_repository.dart';
import 'package:app/balsm_app/screens/map_screen.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart' show noProviderRetry;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// A phone that has not been asked for its location yet; the patient answers
/// [answer].
class _Geo extends GeolocatorPlatform with MockPlatformInterfaceMixin {
  _Geo({required this.answer});
  final LocationPermission answer;
  LocationPermission _permission = LocationPermission.denied;
  int asked = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => _permission;
  @override
  Future<LocationPermission> requestPermission() async {
    asked++;
    return _permission = answer;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async => Position(
        latitude: 31.2,
        longitude: 29.9,
        timestamp: DateTime.utc(2026),
        accuracy: 5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
}

class _EmptyDirectory implements CareDirectoryRepository {
  @override
  Future<CarePinResults> pins(
    LatLng center,
    CareSearch search, {
    bool noFloor = false,
    CancelToken? cancelToken,
  }) async =>
      const CarePinResults.fresh([]);

  @override
  Future<CareResults> nearby(LatLng center, CareSearch search, {CancelToken? cancelToken}) async =>
      const CareResults.fresh([]);

  @override
  Future<CareEntity?> byId(String id, LatLng center, {CancelToken? cancelToken}) async => null;
}

/// Only Nearby asks for the location. Home counts the places around without
/// asking, so its answer must not stop Nearby from asking later.
void main() {
  // Tests have no network, so every map tile fails to load; those failures are
  // not what is under test.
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

  /// Home's count of nearby places has loaded.
  Future<ProviderContainer> afterHome(_Geo geo) async {
    GeolocatorPlatform.instance = geo;
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [careDirectoryRepositoryProvider.overrideWithValue(_EmptyDirectory())],
    );
    addTearDown(container.dispose);
    container.listen(careDirectoryProvider, (_, __) {});
    await container.read(careDirectoryProvider.future);
    return container;
  }

  Future<void> open(WidgetTester tester, ProviderContainer container, Widget screen) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(state: PatientAppState(), child: MaterialApp(home: screen)),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  mapTest("Home's count of nearby places asks nothing", (tester) async {
    final geo = _Geo(answer: LocationPermission.denied);
    await afterHome(geo);
    expect(geo.asked, 0);
  });

  mapTest('opening Nearby asks, also after Home looked first', (tester) async {
    final geo = _Geo(answer: LocationPermission.denied);
    await open(tester, await afterHome(geo), const MapScreen());
    expect(geo.asked, 1);
  });

  mapTest('coming back to Nearby after a refusal does not ask again', (tester) async {
    final geo = _Geo(answer: LocationPermission.denied);
    final container = await afterHome(geo);
    await open(tester, container, const MapScreen());
    await open(tester, container, const SizedBox());
    await open(tester, container, const MapScreen());
    expect(geo.asked, 1);
  });

  mapTest('the position allowed in Nearby is used from then on', (tester) async {
    final geo = _Geo(answer: LocationPermission.whileInUse);
    final container = await afterHome(geo);
    await open(tester, container, const MapScreen());
    expect(container.read(userLatLngProvider).value, const LatLng(31.2, 29.9));
  });
}
