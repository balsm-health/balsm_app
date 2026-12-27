import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real use case over a real in-memory database.
void main() {
  late AppDatabase db;
  late FakeDisclosureApi api;
  late ProviderContainer container;
  late List<AppEvent> events;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    api = FakeDisclosureApi();
    final bus = EventBus();
    events = [];
    bus.on<DisclosureAccepted>().listen(events.add);
    container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        disclosureApiProvider.overrideWithValue(api),
        eventBusProvider.overrideWithValue(bus),
      ],
    );
    addTearDown(container.dispose);
  });
  tearDown(() => db.close());

  Future<AppResult<void>> accept({String country = 'ZZ'}) => container.read(acceptDisclosureUseCaseProvider).execute(
        disclosureId: const DisclosureId.value('d-1'),
        version: '1',
        countryCode: country,
        supervisoryAuthority: 'Test authority',
        preferredLanguage: 'en',
      );

  Future<DisclosureAcceptance?> stored([String version = '1']) =>
      container.read(disclosureDaoProvider).watchAcceptance(const DisclosureId.value('d-1'), version).first;

  test('accepting stores, sends and announces', () async {
    expect((await accept()).isSuccess, isTrue);
    await pumpEventQueue();
    final row = (await stored())!;
    expect(row.countryCodeAtAccept, 'ZZ');
    expect(row.supervisoryAuthorityNameAtAccept, 'Test authority');
    expect(row.preferredLanguageAtAccept, 'en');
    expect(row.acceptedAt.isUtc, isTrue);
    expect(api.accepted, ['d-1']);
    expect(events, hasLength(1));
  });

  test('accepting the same version again refreshes the row, not duplicates it', () async {
    await accept();
    await accept(country: 'YY');
    expect((await stored())!.countryCodeAtAccept, 'YY');
    final rows = await db.customSelect('SELECT id FROM disclosure_acceptance').get();
    expect(rows, hasLength(1));
  });

  test('another version is not accepted by the first', () async {
    await accept();
    expect(await stored('2'), isNull);
  });

  test('a storage failure is reported and nothing is sent', () async {
    await db.customStatement('DROP TABLE disclosure_acceptance');
    expect((await accept()).error, isA<StorageFailure>());
    await pumpEventQueue();
    expect(api.accepted, isEmpty);
    expect(events, isEmpty);
  });

  test('an offline server does not fail the acceptance', () async {
    container.updateOverrides([
      appDatabaseProvider.overrideWithValue(db),
      disclosureApiProvider.overrideWithValue(_OfflineApi()),
      eventBusProvider.overrideWithValue(EventBus()),
    ]);
    expect((await accept()).isSuccess, isTrue);
    expect(await stored(), isNotNull);
  });
}

class _OfflineApi implements DisclosureApi {
  @override
  Future<void> accept(AcceptDisclosureRequest request, {CancelToken? cancelToken}) async =>
      throw const ApiException(code: 'network_error', isOffline: true);
}
