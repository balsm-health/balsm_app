// Constructors are called without const on purpose, so that they run.
// ignore_for_file: prefer_const_constructors
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? __) async => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(String body, int status) => ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

class _Handler extends ErrorInterceptorHandler {
  DioException? passed;

  @override
  void next(DioException err) => passed = err;
}

final _controllerProbe = Provider<BalsmApiController>(
  (ref) => balsmApiControllerFor(ref, storage: const FlutterSecureStorage()),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: [
        ServerPreset(label: 'Dev', apiBaseUrl: 'https://api-dev.example.com'),
      ],
    );
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('every API provider is built on the one overridden controller', () {
    final base = ProviderContainer(retry: noProviderRetry);
    addTearDown(base.dispose);
    expect(() => base.read(balsmApiControllerProvider), throwsA(anything));

    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [balsmApiControllerProvider.overrideWith((ref) => ref.watch(_controllerProbe))],
    );
    addTearDown(container.dispose);
    expect(container.read(apiLanguageProvider)(), 'en');
    final client = container.read(balsmApiClientProvider);
    expect(client, same(container.read(balsmApiControllerProvider).client));
    expect(container.read(networkManagerProvider), isA<NetworkManager>());
    expect(container.read(emergencyQrApiProvider), isA<DioEmergencyQrApi>());
    expect(container.read(sessionsApiProvider), isA<DioSessionsApi>());
    expect(container.read(deletionApiProvider), isA<DioDeletionApi>());
    expect(container.read(accountApiProvider), isA<DioAccountApi>());
    expect(container.read(authApiProvider), isA<DioAuthApi>());
    expect(container.read(disclosureApiProvider), isA<DioDisclosureApi>());
    expect(container.read(geofenceApiProvider), isA<DioGeofenceApi>());
    expect(container.read(careDirectoryApiProvider), isA<DioCareDirectoryApi>());
    expect(container.read(careTeamApiProvider), isA<DioCareTeamApi>());
    expect(container.read(familyLinksApiProvider), isA<DioFamilyLinksApi>());
    expect(container.read(contentApiProvider), isA<DioContentApi>());
    expect(container.read(maintenanceApiProvider), isA<DioMaintenanceApi>());
    expect(container.read(mapPackFileDownloaderProvider), isA<DioFileDownloader>());
  });

  test('the event bus closes with its container and drops late events', () async {
    final container = ProviderContainer(retry: noProviderRetry);
    final bus = container.read(eventBusProvider);
    final done = expectLater(bus.on<SessionExpired>(), emitsInOrder([isA<SessionExpired>(), emitsDone]));
    bus.publish(SessionExpired());
    container.dispose();
    bus.publish(SessionExpired());
    await done;
  });

  group('BalsmApiController', () {
    test('announces a chosen server and reports it as selected', () async {
      final bus = EventBus();
      final controller = BalsmApiController.create(storage: FlutterSecureStorage(), bus: bus);
      expect(controller.selectedBaseUrl, 'https://api-dev.example.com');
      final announced = bus.on<ServerReconfigured>().first;

      await controller.reconfigure(ServerPreset(label: 'Other', apiBaseUrl: 'https://other.example.com'));

      final event = await announced;
      expect(event.eventName, 'server_reconfigured');
      expect(event.toJson(), {'preset': 'https://other.example.com'});
      expect(controller.selectedBaseUrl, 'https://other.example.com');
    });

    test('rediscover moves the client only when the server resolves elsewhere', () async {
      final controller = BalsmApiController.create(storage: FlutterSecureStorage(), bus: EventBus());
      expect(await controller.rediscover(), isNull);
      controller.client.baseUrl = 'https://stale.example.com';
      expect(await controller.rediscover(), 'https://api-dev.example.com');
      expect(controller.client.baseUrl, 'https://api-dev.example.com');
    });

    test('rediscover does nothing where servers cannot be switched', () async {
      FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.prod);
      final controller = BalsmApiController.create(storage: FlutterSecureStorage(), bus: EventBus());
      expect(await controller.rediscover(), isNull);
    });

    test('a corrupt saved server is ignored', () async {
      FlutterSecureStorage.setMockInitialValues({'balsm.active_server_preset': '{'});
      expect(await ActiveServerStore(FlutterSecureStorage()).read(), isNull);
    });
  });

  group('AuthInterceptor', () {
    test('a refresh that answers without tokens ends the session', () async {
      FlutterSecureStorage.setMockInitialValues({'balsm.refresh_token': 'r', 'balsm.device_id': 'd'});
      final bus = EventBus();
      final controller = BalsmApiController.create(storage: FlutterSecureStorage(), bus: bus);
      controller.client.dio.httpClientAdapter = _Adapter(
        (options) => options.path == ApiRoutes.auth_refresh ? _json('{"data":{}}', 200) : _json('{}', 401),
      );
      final expired = bus.on<SessionExpired>().first;

      await expectLater(controller.client.dio.get<dynamic>(ApiRoutes.account_self), throwsA(isA<DioException>()));
      await expired;
    });

    test('passes on the failure of the replayed request after a refresh', () async {
      FlutterSecureStorage.setMockInitialValues({
        'balsm.access_token': 'old',
        'balsm.refresh_token': 'r',
        'balsm.device_id': 'd',
      });
      final controller = BalsmApiController.create(storage: FlutterSecureStorage(), bus: EventBus());
      var calls = 0;
      controller.client.dio.httpClientAdapter = _Adapter((options) {
        if (options.path == ApiRoutes.auth_refresh) {
          return _json('{"data":{"access_token":"new","refresh_token":"r2"}}', 200);
        }
        return _json('{}', ++calls == 1 ? 401 : 500);
      });

      await expectLater(
        controller.client.dio.get<dynamic>(ApiRoutes.account_self),
        throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 500)),
      );
    });
  });

  group('DevHostInterceptor', () {
    DioException refused() => DioException(
          requestOptions: RequestOptions(path: '/x', baseUrl: 'http://10.0.0.1'),
          type: DioExceptionType.connectionError,
        );

    Future<DioException?> passedOnWhenRetryThrows(Object error) async {
      final interceptor = DevHostInterceptor(
        rediscover: () async => 'http://10.0.0.2',
        retry: (_) => Future.error(error),
      );
      final handler = _Handler();
      await interceptor.onError(refused(), handler);
      return handler.passed;
    }

    test('reports what the retry failed with, or the first failure', () async {
      final second = DioException(requestOptions: RequestOptions(), type: DioExceptionType.receiveTimeout);
      expect(await passedOnWhenRetryThrows(second), same(second));
      expect((await passedOnWhenRetryThrows(StateError('x')))!.type, DioExceptionType.connectionError);
    });
  });

  test('a request that cannot connect is replayed where the server is found again', () async {
    final controller = BalsmApiController.create(storage: FlutterSecureStorage(), bus: EventBus());
    final client = controller.client..baseUrl = 'https://stale.example.com';
    client.dio.httpClientAdapter = _Adapter((options) {
      if (options.baseUrl.contains('stale')) {
        // The adapter is where dio expects a DioException from.
        throw DioException(requestOptions: options, type: DioExceptionType.connectionError);
      }
      return _json('{}', 200);
    });

    final response = await controller.client.dio.get<dynamic>(ApiRoutes.account_self);

    expect(response.requestOptions.baseUrl, 'https://api-dev.example.com');
  });

  group('connectivity', () {
    const check = MethodChannel('dev.fluttercommunity.plus/connectivity');
    const changes = EventChannel('dev.fluttercommunity.plus/connectivity_status');

    test('reports the current state, then every change', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(check, (_) async => ['none'])
        ..setMockStreamHandler(
          changes,
          MockStreamHandler.inline(
            onListen: (_, sink) => sink
              ..success(['wifi'])
              ..success(['none'])
              ..endOfStream(),
          ),
        );
      expect(await connectivityOnlineStream().take(3).toList(), [false, true, false]);

      final container = ProviderContainer(retry: noProviderRetry);
      addTearDown(container.dispose);
      container.listen(onlineProvider, (_, __) {});
      expect(await container.read(onlineProvider.future), isFalse);
    });
  });
}
