import 'package:balsm_api/balsm_api.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import '../backup/backup_telemetry.dart';
import '../config/flavor.dart';
import '../telemetry/telemetry_scrubber.dart';

Future<void> initSentry() async {
  final dsn = FlavorConfig.current.sentryDsn;
  if (dsn == null || dsn.isEmpty) return;

  await SentryFlutter.init((options) => _configure(options, dsn));
  await _tagBuild();
}

/// The same crash reporting for a background isolate, through the Dart SDK
/// only: the native one belongs to the app, which may be running in the same
/// process. Only errors passed to [sendBackgroundError] leave it; what the SDK
/// catches by itself there is dropped, as its text was not chosen by us.
Future<void> _initBackgroundSentry() async {
  final dsn = FlavorConfig.current.sentryDsn;
  if (dsn == null || dsn.isEmpty) return;

  await Sentry.init((options) {
    _configure(options, dsn);
    options.beforeSend = (event, hint) => event.throwable is BackupFailure ? _scrub(event) : null;
  });
  await _tagBuild();
}

Future<void>? _background;

/// Sends [error] from a background isolate, starting crash reporting there
/// first. Completes once it is sent (the Dart SDK keeps no queue on disk).
Future<void> sendBackgroundError(Object error, StackTrace? stackTrace, Map<String, Object?>? context) async {
  await (_background ??= _initBackgroundSentry());
  await Sentry.captureException(
    error,
    stackTrace: stackTrace,
    withScope: (scope) => scope.setContexts('error_context', scrubTelemetry(context)),
  );
}

void _configure(SentryOptions options, String dsn) {
  const version = String.fromEnvironment('APP_VERSION', defaultValue: '0.0.1');
  const build = String.fromEnvironment('BUILD_NUMBER', defaultValue: '1');
  final flavor = FlavorConfig.current.flavor.name;

  options
    ..dsn = dsn
    ..environment = flavor
    ..release = 'balsm@$version+$build-$flavor'
    // Defence-in-depth: scrub every outbound payload against the canonical
    // non-PHI allowlist. The telemetry logger already scrubs at the source;
    // this catches anything Sentry auto-instrumentation adds.
    ..beforeSend = ((event, hint) => _scrub(event))
    ..beforeBreadcrumb = ((breadcrumb, hint) => _scrubBreadcrumb(breadcrumb))
    // In-app feedback is its own event type and skips beforeSend. Its message
    // is the patient's note and is sent as typed; the breadcrumbs and route it
    // carries get the same scrub as everything else.
    ..beforeSendFeedback = (event, hint) => _scrub(event);
}

Future<void> _tagBuild() async {
  // `brand` and `flavor` as tags, the names product analytics uses for the
  // same build fields, so both portals filter builds alike. `environment`
  // above already carries the flavor, but says nothing about the brand.
  final config = FlavorConfig.current;
  await Sentry.configureScope((scope) async {
    await scope.setTag('brand', config.brand.name);
    await scope.setTag('flavor', config.flavor.name);
  });
}

/// Scrub an outbound event's breadcrumb `data` maps, plus the two URL-bearing
/// fields the SDK fills in by itself. (Contexts set by the telemetry logger are
/// already scrubbed at the source; `extra` is deprecated and unused by our code,
/// so nothing else needs scrubbing here.)
SentryEvent _scrub(SentryEvent event) {
  final crumbs = event.breadcrumbs;
  if (crumbs != null) {
    event.breadcrumbs = crumbs.map((b) => b.data == null ? b : _scrubbedCrumb(b)).toList();
  }
  // `transaction` and `request.url` are set by Sentry's own routing/HTTP
  // instrumentation, so they never pass through the telemetry logger's scrub.
  // Both are concrete hrefs, and two secrets live in the parts of a href that a
  // field-name allowlist cannot see: the emergency-QR AES key (`#k=`) and the
  // magic sign-in token (`?t=`). Reduce them to route templates.
  final transaction = event.transaction;
  if (transaction != null) event.transaction = redactUrl(transaction);
  final request = event.request;
  final requestUrl = request?.url;
  if (request != null && requestUrl != null) {
    request
      ..url = redactUrl(requestUrl)
      // Dropped outright rather than reduced: neither is ever diagnostic here,
      // and both are where a token or key would be.
      ..queryString = null
      ..fragment = null;
  }
  return event;
}

Breadcrumb? _scrubBreadcrumb(Breadcrumb? breadcrumb) {
  if (breadcrumb == null || breadcrumb.data == null) return breadcrumb;
  return _scrubbedCrumb(breadcrumb);
}

Breadcrumb _scrubbedCrumb(Breadcrumb b) => Breadcrumb(
      message: b.message,
      category: b.category,
      type: b.type,
      level: b.level,
      timestamp: b.timestamp,
      data: scrubTelemetry(b.data),
    );
