import 'package:account/account.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Synthetic identifiers only.
void main() {
  late AppDatabase db;
  late FakeSecureStorage storage;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    storage = FakeSecureStorage();
  });
  tearDown(() => db.close());

  ReadAccountRepository build({bool withLocale = true}) {
    final provider = Provider<BalsmAccountAdapter>(
      (ref) => buildAccountAdapter(ref, locale: withLocale ? () => (country: 'EG', language: 'ar') : null),
    );
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        secureStorageProvider.overrideWithValue(storage),
        accountApiProvider.overrideWithValue(FakeAccountApi()),
        cacheStoreProvider.overrideWithValue(DriftCacheStore(db)),
      ],
    );
    addTearDown(c.dispose);
    return c.read(provider);
  }

  Future<void> goDeviceOnly() => storage.writeToken(kAccountModeKey, AccountMode.deviceOnly.wire);

  test('a device-only account is summarised from what the device holds', () async {
    await goDeviceOnly();
    await storage.writeToken('balsm.user_id', 'local-test');
    await storage.writeToken(AccountProfileUseCase.kLocalProfileKey, '{"first_name":"Test","last_name":"Person"}');
    final summary = (await build().getAccount('self'))!;
    expect(summary.id, const UserId.value('local-test'));
    expect(summary.displayName, 'Test Person');
    expect((summary.countryCode, summary.preferredLanguage, summary.deletionState), ('EG', 'ar', 'ACTIVE'));
  });

  test('a device-only account with no id has no summary', () async {
    await goDeviceOnly();
    expect(await build().getAccount('self'), isNull);
    await storage.writeToken('balsm.user_id', '');
    expect(await build().getAccount('self'), isNull);
  });

  test('an online account reads the API and watchAccount yields it, then later reads', () async {
    final adapter = build(withLocale: false);
    final seen = <AccountSummary>[];
    final sub = adapter.watchAccount('self').listen(seen.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(seen.single.countryCode, E2eFixture.countryCode);
    await adapter.refresh('self');
    await adapter.getAccount('self');
    await pumpEventQueue();
    expect(seen, hasLength(2));
  });

  test('watchAccount yields nothing for an account that is missing', () async {
    await goDeviceOnly();
    final seen = <AccountSummary>[];
    final sub = build().watchAccount('self').listen(seen.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(seen, isEmpty);
  });
}
