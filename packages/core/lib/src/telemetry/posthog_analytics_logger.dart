import 'dart:async';

import 'package:balsm_api/balsm_api.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

import '../data_source/key_value_data_source.dart';
import 'allowlist.dart';
import 'analytics_consent.dart';
import 'analytics_logger.dart';
import 'analytics_route_observer.dart';
import 'posthog_init.dart';
import 'telemetry_scrubber.dart';

/// Event name for a `log` at `warning`/`error` level. PostHog is a product
/// analytics store, not a log sink — one countable event carrying the level and
/// the (constant) message keeps funnels clean while still surfacing that
/// something went wrong to a cohort.
const kPostHogLogEvent = 'app_log';

/// Event name for a handled/uncaught error. Deliberately carries no exception
/// text (see [PostHogAnalyticsLogger.logError]) — Sentry owns the detail.
const kPostHogErrorEvent = 'app_error';

/// The PostHog surface this package uses, behind an interface.
///
/// `Posthog()` is a platform-channel singleton, so a logger calling it directly
/// is untestable — and this is a PHI egress path in a health app, which is
/// exactly the code that must be covered. [LivePostHogClient] is the one
/// implementation that talks to the SDK; tests substitute a fake.
abstract class PostHogClient {
  Future<void> capture(String eventName, Map<String, Object>? properties);
  Future<void> identify(String userId);
  Future<void> reset();
  Future<void> enable();
  Future<void> disable();
  Future<void> flush();

  /// Sets the person properties flags are targeted on, without fetching.
  Future<void> applyFlagTargeting();

  /// Records [screen] as the screen on show, so every later event — the
  /// natively captured `$app_backgrounded` included — carries it.
  Future<void> setScreen(String screen);
}

/// [PostHogClient] backed by the real SDK. Requires `initPostHog()` to have run.
class LivePostHogClient implements PostHogClient {
  const LivePostHogClient();

  @override
  Future<void> capture(String eventName, Map<String, Object>? properties) =>
      Posthog().capture(eventName: eventName, properties: properties);

  @override
  Future<void> identify(String userId) => Posthog().identify(userId: userId);

  @override
  Future<void> reset() async {
    await Posthog().reset();
    // The native reset may drop the person properties flags are targeted on.
    // Reloaded here: nothing else fetches flags after a sign-out, and the new
    // anonymous id needs its own answers.
    await applyFlagTargetingProperties();
  }

  @override
  Future<void> enable() => Posthog().enable();

  @override
  Future<void> disable() => Posthog().disable();

  @override
  Future<void> flush() => Posthog().flush();

  @override
  Future<void> applyFlagTargeting() => applyFlagTargetingProperties(reloadFeatureFlags: false);

  // A super property, not `Posthog().screen()`: that would add a second event
  // per screen next to `screen_view`. Super properties are merged natively, so
  // they also reach the lifecycle events that never pass through Dart.
  @override
  Future<void> setScreen(String screen) => Posthog().register(kPostHogScreenProperty, screen);
}

/// The super property naming the screen on show (see [PostHogClient.setScreen]).
const kPostHogScreenProperty = 'screen';

/// Where [PostHogAnalyticsLogger] remembers which account PostHog last
/// identified, across launches. Holds an opaque user id, nothing else.
const kPostHogIdentifiedUserKey = 'analytics.posthog_identified_user';

/// PostHog-backed [AnalyticsLogger] — the product-analytics backend (which
/// screens are used, which flows complete, campaign attribution).
///
/// Differences from the Sentry backend, both deliberate:
///
/// - **`key` is ignored.** Sentry needs the breadcrumb/event split because
///   breadcrumbs are free and events cost quota. In PostHog every action *is* a
///   countable event — dropping the non-key ones would leave every funnel with
///   holes at exactly the steps that matter.
/// - **`debug`/`info` logs are dropped.** They are diagnostics, not behaviour;
///   Sentry keeps them as breadcrumbs.
///
/// Consent: the patient can switch product analytics off (Privacy & data). This
/// logger is an [AnalyticsConsentSink] — while disabled every call is a no-op
/// *and* the SDK is opted out, so nothing the facade does not see (lifecycle
/// events, rage clicks) escapes either.
///
/// `captureEvents` false (a test build or device, see
/// `postHogCaptureAllowed`): nothing is ever captured, identified or reset;
/// only the SDK's consent state is kept in step, which flags need.
///
/// Identity: [setUser] with an id identifies that account; with null (an
/// explicit sign-out only) it resets. The native SDK ignores `identify` while
/// another account is identified, so the last identified id is kept in
/// `identityStore`: a different account signing in resets first, the same one
/// does not, and an anonymous device is identified without a reset, which
/// keeps its sign-up journey on the person.
class PostHogAnalyticsLogger implements AnalyticsLogger, AnalyticsConsentSink {
  PostHogAnalyticsLogger({
    PostHogClient client = const LivePostHogClient(),
    bool enabled = kAnalyticsConsentDefault,
    bool captureEvents = true,
    KeyValueDataSource? identityStore,
  })  : _client = client,
        _enabled = enabled,
        _capture = captureEvents,
        _store = identityStore;

  final PostHogClient _client;
  final bool _capture;
  final KeyValueDataSource? _store;
  bool _enabled;

  /// The signed-in account, as last given to [setUser]; kept while consent is
  /// off so turning it back on identifies the right person.
  String? _userId;

  /// Without a store: the account identified in this process.
  String? _identifiedInMemory;

  /// Identity changes run one after another, each reading what the last wrote.
  Future<void> _identity = Future.value();

  /// Whether product analytics is currently collecting.
  bool get enabled => _enabled && _capture;

  @override
  void setAnalyticsEnabled(bool enabled) {
    if (enabled == _enabled) return;
    _enabled = enabled;
    // Belt and braces: the facade gate above stops everything routed through
    // this class, and the SDK opt-out stops what is not — `$application_opened`
    // and friends are captured natively.
    _fire(enabled ? _client.enable() : _client.disable());
    // An opted-out launch never set the flag targeting properties. Set, not
    // fetched: the consent change triggers the app's flag refresh, which
    // makes the one fetch.
    if (enabled) _fire(_client.applyFlagTargeting());
    final id = _userId;
    if (enabled && id != null) {
      _changeIdentity(id);
    }
  }

  @override
  void logEvent(String name, {Map<String, Object?>? props, bool key = false}) {
    if (!enabled) return;
    final scrubbed = scrubPostHogProperties(props);
    final screen = scrubbed['route'];
    if (name == kScreenViewEvent && screen is String) {
      _fire(_client.setScreen(screen));
    }
    _fire(_client.capture(name, scrubbed));
  }

  @override
  void log(String message, {LogLevel level = LogLevel.info, Map<String, Object?>? props}) {
    if (!enabled) return;
    if (level == LogLevel.debug || level == LogLevel.info) return;
    _fire(
      _client.capture(kPostHogLogEvent, {
        ...scrubPostHogProperties(props),
        // `message` is a compile-time constant by the facade contract. NOT under
        // a 'name' key — see kNonPhiAllowlist for why that one is banned.
        'log_message': message,
        'level': level.name,
      }),
    );
  }

  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) {
    if (!enabled) return;
    _fire(
      _client.capture(kPostHogErrorEvent, {
        ...scrubPostHogProperties(context),
        // The exception's type, never its `toString()`: a message can quote the
        // row, field or query that produced it, and that is PHI. Sentry receives
        // the full exception (scrubbed there); PostHog only needs to know that a
        // cohort hit an error of this class.
        'type': error.runtimeType.toString(),
        'level': fatal ? 'fatal' : 'error',
        // [message] is NOT sent. Unlike `log`, callers pass runtime text here —
        // `FlutterError.onError` hands over `details.context`, which describes
        // the failing widget and its key, and keys can be built from patient
        // data. Sentry receives it; PostHog does not need it to count a cohort.
      }),
    );
  }

  /// Opaque id ONLY — never email/handle/DOB. Null means the patient signed
  /// out: the next account on this device must not inherit this person. A
  /// session that merely expired, or a launch with no session, does not call
  /// this with null — the person is still the same until someone else signs in.
  @override
  void setUser(String? id) {
    _userId = id;
    if (!enabled) return;
    _changeIdentity(id);
  }

  void _changeIdentity(String? id) {
    _identity = _identity.then((_) => _applyIdentity(id)).catchError((_) {});
  }

  Future<void> _applyIdentity(String? id) async {
    final store = _store;
    final last = store == null ? _identifiedInMemory : await store.get<String>(kPostHogIdentifiedUserKey);
    if (id == last) return;
    if (last != null) await _client.reset();
    if (id != null) await _client.identify(id);
    _identifiedInMemory = id;
    if (store == null) return;
    if (id == null) {
      await store.delete(kPostHogIdentifiedUserKey);
    } else {
      await store.put<String>(kPostHogIdentifiedUserKey, id);
    }
  }

  @override
  Future<void> flush() async {
    if (!enabled) return;
    await _identity;
    await _client.flush().catchError((_) {});
  }

  /// Telemetry must never break the app, and an unawaited platform-channel
  /// failure would otherwise reach `platformDispatcher.onError` — which reports
  /// through this very logger.
  void _fire(Future<void> call) => unawaited(call.catchError((_) {}));
}

/// The only `$` property [scrubPostHogProperties] keeps: the screen name the
/// SDK's own `screen()` call adds on the Dart side, before `beforeSend`. It is a
/// route, so it is reduced like any other URL — an id in the path is masked.
const Set<String> kPostHogPassThroughKeys = {r'$screen_name'};

/// Deny-by-default scrub for PostHog event properties, plus the two rules the
/// Sentry path does not need:
///
/// 1. **`$`-prefixed keys are dropped, except [kPostHogPassThroughKeys].** The
///    SDK adds its own `$` properties (`$app_version`, `$lib`, `$device_type`,
///    …) natively, *after* this scrub runs, so none of them is ever in this map.
///    A `$` key here was put there by app code — and `$set` / `$set_once` are
///    lifted by the SDK into **person properties**, which outlive the event and
///    are attached to the identified patient. Passing them through would have
///    let any call site write arbitrary data onto the person.
/// 2. **Null values are dropped.** `Posthog().capture` takes
///    `Map<String, Object>`, so a null would not survive the platform channel
///    anyway; dropping it here keeps a redacted-to-null key from looking like
///    data.
///
/// Everything else goes through [kTelemetryAllowlist] exactly as
/// [scrubTelemetry] does: an unknown key's value becomes `'[redacted]'`.
Map<String, Object> scrubPostHogProperties(Map<dynamic, dynamic>? props) {
  if (props == null || props.isEmpty) return const {};
  // Null drops the entry.
  MapEntry<String, Object>? scrub(MapEntry<dynamic, dynamic> entry) {
    final key = entry.key.toString();
    if (key.startsWith(r'$')) {
      final value = entry.value;
      return kPostHogPassThroughKeys.contains(key) && value is String ? MapEntry(key, redactUrl(value)) : null;
    }
    if (!kTelemetryAllowlist.contains(key)) return MapEntry(key, kTelemetryRedacted);
    // Allowlisted by name is not enough for a URL — the emergency-QR AES key is
    // a fragment and the magic sign-in token is a query param.
    final value = redactIfUrlValued(key, entry.value);
    return value == null ? null : MapEntry(key, value);
  }

  return Map.fromEntries(props.entries.map(scrub).nonNulls);
}
