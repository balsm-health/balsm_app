import 'package:app/balsm_app/auth/server_social_providers.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryKV implements GlobalKVDataSource {
  final Map<String, Object?> store = {};

  @override
  Future<T?> get<T>(String key) async => store[key] as T?;
  @override
  Future<bool> exists(String key) async => store.containsKey(key);
  @override
  Future<void> put<T>(String key, T value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
  @override
  Future<void> clear() async => store.clear();
}

/// An [AuthApi] whose GET /auth/providers fails as if offline.
class _OfflineAuthApi extends FakeAuthApi {
  @override
  Future<AuthProvidersResponse> getProviders({CancelToken? cancelToken}) async =>
      throw const ApiException(code: 'network_error', isOffline: true);
}

void main() {
  late _MemoryKV kv;

  ProviderContainer container(AuthApi api) {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        authApiProvider.overrideWithValue(api),
        globalKVDataSourceProvider.overrideWithValue(kv),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() => kv = _MemoryKV());

  test('unknown until the server has answered', () async {
    final c = container(FakeAuthApi());
    expect(c.read(serverSocialProvidersProvider), isA<ServerProvidersUnknown>());
    await pumpEventQueue();
    expect(c.read(serverSocialProvidersProvider), isA<ServerProvidersUnknown>());
  });

  test('refresh takes the server answer and keeps it on the device', () async {
    final api = FakeAuthApi()..providers = const AuthProvidersResponse(apple: true, google: false);
    final c = container(api);
    await c.read(serverSocialProvidersProvider.notifier).refresh();

    expect(c.read(serverSocialProvidersProvider), const ServerProvidersKnown(apple: true, google: false));

    // A later launch starts from the remembered answer, before any request.
    final next = container(_OfflineAuthApi());
    expect(next.read(serverSocialProvidersProvider), isA<ServerProvidersUnknown>());
    await pumpEventQueue();
    expect(next.read(serverSocialProvidersProvider), const ServerProvidersKnown(apple: true, google: false));
  });

  test('a 404 (server older than the route) means "use the flag alone"', () async {
    final c = container(FakeAuthApi()..providers = null);
    await c.read(serverSocialProvidersProvider.notifier).refresh();

    expect(c.read(serverSocialProvidersProvider), isA<ServerProvidersUnsupported>());
    final next = container(_OfflineAuthApi())..read(serverSocialProvidersProvider);
    await pumpEventQueue();
    expect(next.read(serverSocialProvidersProvider), isA<ServerProvidersUnsupported>());
  });

  test('a failed check keeps the last answer', () async {
    final api = FakeAuthApi()..providers = const AuthProvidersResponse(apple: true, google: true);
    await container(api).read(serverSocialProvidersProvider.notifier).refresh();

    final c = container(_OfflineAuthApi())..read(serverSocialProvidersProvider);
    await pumpEventQueue();
    await c.read(serverSocialProvidersProvider.notifier).refresh();
    expect(c.read(serverSocialProvidersProvider), const ServerProvidersKnown(apple: true, google: true));
  });

  test('a fresh answer is not overwritten by the remembered one', () async {
    kv.store['balsm.auth.providers'] = '{"apple":true,"google":true}';
    final c = container(FakeAuthApi()..providers = const AuthProvidersResponse(apple: false, google: false));
    await c.read(serverSocialProvidersProvider.notifier).refresh();
    await pumpEventQueue();

    expect(c.read(serverSocialProvidersProvider), const ServerProvidersKnown(apple: false, google: false));
  });

  test('no device store wired (tests, early start) is not an error', () async {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [authApiProvider.overrideWithValue(FakeAuthApi())],
    );
    addTearDown(c.dispose);
    await c.read(serverSocialProvidersProvider.notifier).refresh();
    expect(c.read(serverSocialProvidersProvider), const ServerProvidersKnown(apple: false, google: false));
  });
}
