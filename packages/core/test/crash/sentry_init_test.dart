import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// The hooks [initSentry] installs are the last thing between an event and the
/// network, so they are run here as the SDK would run them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (_) async => {'appName': 'a', 'packageName': 'p', 'version': '1.0.0', 'buildNumber': '1'},
    );
  });
  setUp(Sentry.close);
  tearDownAll(Sentry.close);

  test('without a DSN nothing is initialised', () async {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.dev);
    await initSentry();
    expect(Sentry.isEnabled, isFalse);
  });

  test('every outgoing event and breadcrumb is scrubbed', () async {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.dev, sentryDsn: 'http://key@127.0.0.1:1/1');
    await initSentry();
    expect(Sentry.isEnabled, isTrue);
    // The only way to reach the hooks initSentry installed.
    // ignore: invalid_use_of_internal_member
    final options = HubAdapter().options;
    expect(options.environment, 'dev');
    expect(options.release, endsWith('-dev'));
    Breadcrumb crumb() => Breadcrumb(message: 'm', data: {'secretField': 'SENSITIVE', 'count': 1});

    final event = SentryEvent(
      breadcrumbs: [Breadcrumb(message: 'bare'), crumb()],
      transaction: '/a?token=SENSITIVE#k=SENSITIVE',
      request: SentryRequest(url: 'https://x.test/a?token=SENSITIVE#k=SENSITIVE'),
    );
    final sent = (await options.beforeSend!(event, Hint()))!;
    expect(sent.breadcrumbs!.first.data, isNull);
    expect(sent.breadcrumbs!.last.data, {'secretField': kTelemetryRedacted, 'count': 1});
    expect('${sent.transaction} ${sent.request!.url}', isNot(contains('SENSITIVE')));
    expect(sent.request!.queryString, isNull);
    expect(sent.request!.fragment, isNull);

    expect(options.beforeBreadcrumb!(null, Hint()), isNull);
    final bare = Breadcrumb(message: 'bare');
    expect(options.beforeBreadcrumb!(bare, Hint()), same(bare));
    expect(options.beforeBreadcrumb!(crumb(), Hint())!.data, {'secretField': kTelemetryRedacted, 'count': 1});

    final feedback = await options.beforeSendFeedback!(SentryEvent(), Hint());
    expect(feedback, isNotNull);
  });
}
