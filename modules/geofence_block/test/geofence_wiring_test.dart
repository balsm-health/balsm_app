import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geofence_block/geofence_block.dart';

class _Api implements GeofenceApi {
  int calls = 0;

  @override
  Future<DeniedCountriesResponse> getDeniedCountries({CancelToken? cancelToken}) async {
    calls++;
    return const DeniedCountriesResponse(deniedCodes: ['zz', ' ']);
  }
}

class _BrokenKeychain extends Fake implements SecureStorageWrapper {
  int attempts = 0;

  @override
  Future<void> deleteToken(String key) async {
    attempts++;
    throw Exception('keychain unavailable');
  }
}

void main() {
  late AppDatabase db;
  late _Api api;
  late _BrokenKeychain keychain;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    api = _Api();
    keychain = _BrokenKeychain();
  });
  tearDown(() => db.close());

  ReadDeniedCountriesRepository repository() {
    final container = ProviderContainer(
      overrides: [
        geofenceApiProvider.overrideWithValue(api),
        cacheStoreProvider.overrideWithValue(DriftCacheStore(db)),
        secureStorageProvider.overrideWithValue(keychain),
      ],
    );
    addTearDown(container.dispose);
    return container.read(deniedCountriesRepositoryProvider);
  }

  test('the wired repository keeps the normalised list across instances', () async {
    expect(await repository().isDenied('zz'), isTrue);
    // A second instance reads it back from the shared cache, not the server.
    expect(await repository().watchDeniedCountryCodes().first, ['ZZ']);
    expect(api.calls, 1);
  });

  test('a keychain that cannot delete never blocks the check, and is tried once', () async {
    final repo = repository();
    expect(await repo.isDenied('ZZ'), isTrue);
    expect(await repo.isDenied('YY'), isFalse);
    expect(keychain.attempts, 1);
  });

  test('the blocked-signup event carries only the country and where', () {
    const make = BlockedSignupAttempted.new;
    final event = make(countryCode: 'ZZ', source: 'country_picker');
    expect(event.eventName, 'blocked_signup_attempted');
    expect(event.toJson(), {'country_code': 'ZZ', 'source': 'country_picker'});
  });

  test('the module adds no routes of its own', () {
    expect(geofenceRoutes, isEmpty);
  });
}
