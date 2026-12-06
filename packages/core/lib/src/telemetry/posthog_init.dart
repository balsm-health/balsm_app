import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

import '../config/flavor.dart';
import 'campaign_attribution.dart';
import 'posthog_analytics_logger.dart';
import 'session_replay.dart';

/// Initialises the PostHog SDK for product analytics. No-op when no project
/// token is configured (`POSTHOG_API_KEY`), so dev builds and tests emit nothing.
///
/// Manual setup, not the SDK's automatic init: the native side is told
/// `AUTO_INIT: false` (AndroidManifest + Info.plist) so the config below — and
/// in particular [PostHogConfig.optOut] and the PHI scrub — is the ONLY way the
/// SDK ever starts. Automatic init would begin collecting before the patient's
/// consent had been read off disk.
///
/// [analyticsEnabled] is the patient's persisted consent; passing it here means
/// a patient who opted out never emits a single event on this launch, not even
/// the native `$application_opened`.
///
/// Flutter web: `Posthog().setup()` is a no-op there (the web SDK expects a
/// `posthog-js` snippet in `index.html`). The snippet is deliberately absent
/// from `app/web/index.html` — the web build of a PHI app must not carry
/// `posthog-js` autocapture, which reads on-screen text. Product analytics is
/// mobile-only by design.
/// [campaign] is the first-touch campaign attribution from
/// `CampaignAttribution.resolve`, registered as super properties so every event
/// carries which ad produced the install. Empty for an organic launch.
///
/// [captureEvents] is [postHogCaptureAllowed]: false on a test build or device,
/// where the SDK still starts so feature flags work for testers, but captures
/// nothing (see [buildPostHogConfig]).
Future<void> initPostHog({
  required bool analyticsEnabled,
  bool captureEvents = true,
  bool supportReplay = false,
  Map<String, Object> supportRecording = const {},
  Map<String, String> campaign = const {},
}) async {
  final token = FlavorConfig.current.posthogApiKey;
  if (token == null || token.isEmpty) return;

  final config = buildPostHogConfig(
    token: token,
    host: FlavorConfig.current.posthogHost,
    analyticsEnabled: analyticsEnabled,
    captureEvents: captureEvents,
    supportReplay: supportReplay,
  );

  await Posthog().setup(config);

  // Register AFTER setup — super properties need an initialised SDK.
  final superProperties = <String, Object>{
    ...postHogBuildProperties(FlavorConfig.current),
    // `initial_utm_*`, not `utm_*` — see initialCampaignSuperProperties.
    ...initialCampaignSuperProperties(campaign),
    // supportRecordingSuperProperties, only on a launch that records, so
    // support can filter recordings by them.
    if (supportReplay) ...supportRecording,
  };
  for (final entry in superProperties.entries) {
    await Posthog().register(entry.key, entry.value);
  }
  // Super properties persist natively across launches: drop a previous
  // recording launch's labels so this launch's events do not carry them.
  if (!supportReplay) {
    for (final key in kSupportRecordingKeys) {
      await Posthog().unregister(key);
    }
  }
  // Opted-out launches stay untouched: reloading flags is a network call to
  // PostHog, which a patient who declined analytics must not trigger.
  // Set without a fetch: the app's flag sync makes the launch's one fetch
  // right after. With replay on, fetch now so the linked flag answers with
  // the consent property before the recorder decides.
  if (analyticsEnabled) {
    await applyFlagTargetingProperties(
      replaySupportConsent: config.sessionReplay,
      reloadFeatureFlags: config.sessionReplay,
    );
  }
}

/// The PostHog SDK configuration. Pure (no platform calls) so a test can pin
/// the privacy-relevant switches — above all when session replay is on.
///
/// [supportReplay] is `supportReplayActive(...)`: analytics consent AND an
/// unexpired "Share screen recordings" yes. Replay is never on without
/// [analyticsEnabled], whatever [supportReplay] says.
///
/// [captureEvents] false is a test build or device ([postHogCaptureAllowed]).
/// The SDK must stay opted in for flags to load (an opted-out SDK skips the
/// flag request), so every path that captures is switched off instead: the
/// native lifecycle events, rage clicks, surveys, replay, and — for anything
/// sent from Dart — `beforeSend`, which drops the event.
@visibleForTesting
PostHogConfig buildPostHogConfig({
  required String token,
  required String host,
  required bool analyticsEnabled,
  bool captureEvents = true,
  bool supportReplay = false,
}) {
  final replay = captureEvents && analyticsEnabled && supportReplay;
  return PostHogConfig(token)
    ..host = host
    ..optOut = !analyticsEnabled
    // Sessions / DAU / retention come from these; non-PHI and captured
    // natively, which is why the consent flag has to reach the SDK itself.
    ..captureApplicationLifecycleEvents = captureEvents
    ..rageClickConfig.enabled = captureEvents
    // Session replay is for support only (see session_replay.dart). The
    // native recorder starts AT setup when this is true, before any Dart code
    // can stop it, so this flag is the gate: false means no recorder exists
    // and no `$snapshot` is ever captured. It is true only for a patient who
    // turned on "Share screen recordings" in the last 7 days. Even then the
    // project's linked flag must also be on for them (see
    // docs/feature-flags.md). Everything is masked, and touches are not
    // captured: on a known keypad they spell out what was typed.
    ..sessionReplay = replay
    ..sessionReplayConfig = (PostHogSessionReplayConfig()
      ..maskAllTexts = true
      ..maskAllImages = true
      ..maskCustomPaint = true
      ..maskAllPlatformViews = true
      ..captureNativeScreens = false
      ..captureTouches = false)
    // Choice-only surveys (thumbs, ratings, fixed answers) for "how did this
    // feel" feedback. ChoiceOnlySurveyPlatform refuses any survey with typed
    // answers and any survey while analytics consent is off; PosthogObserver
    // is installed with screen capture switched off, so screen views still
    // go only through the scrubbed AnalyticsRouteObserver.
    ..surveys = captureEvents
    // Balsm has no PostHog-delivered push; leaving these on would register the
    // device's notification subscription with PostHog for nothing.
    ..capturePushNotificationSubscriptions = false
    ..capturePushNotificationOpened = false
    // Off keeps a network round-trip out of every cold start: the app's own
    // flag sync (PostHogFlagSource.refresh) is the one fetch. With replay on
    // flags are preloaded, so the native SDK waits for the linked flag before
    // deciding whether the opening seconds are kept.
    ..preloadFeatureFlags = replay
    ..sendFeatureFlagEvents = false
    ..debug = kDebugMode
    // Defence-in-depth, mirroring `sentry_init`'s `beforeSend`: a second scrub
    // of every Dart-captured event, so a call site that reaches the SDK without
    // going through PostHogAnalyticsLogger still cannot carry PHI. Natively
    // captured events (lifecycle, `$rageclick`) do not run these callbacks —
    // they carry SDK-generated `$` properties only and no app data at all.
    // Super properties (registered below) are merged natively after this runs.
    ..beforeSend = [
      (event) {
        if (!captureEvents) return null;
        event.properties = scrubPostHogProperties(event.properties);
        // Person properties are never set from the app. They are attached to
        // the identified patient and outlive the event, so they are dropped
        // whole rather than scrubbed key by key.
        event
          ..userProperties = null
          ..userPropertiesSetOnce = null;
        return event;
      },
    ];
}

/// Whether this build, on this device, may send product-analytics events.
///
/// Only a production build installed from a store does. Dev and staging
/// builds, the simulator or emulator, and test distributions — TestFlight and
/// App Store review on iOS, Firebase Test Lab (Play's pre-launch report) on
/// Android — would otherwise fill the project with testers and reviewers.
/// [testDistribution] comes from the app's native side; Play's internal and
/// closed testing tracks install like the store and cannot be told apart.
bool postHogCaptureAllowed({required Flavor flavor, required bool physicalDevice, required bool testDistribution}) =>
    flavor == Flavor.prod && physicalDevice && !testDistribution;

bool _replaySupportConsent = false;

/// The person properties PostHog evaluates feature flags on: build metadata
/// (`brand`, `flavor`) and whether support recording is on
/// ([kReplaySupportConsentProperty]). Nothing about the patient's health.
Map<String, Object> flagTargetingProperties(FlavorConfig config, {required bool replaySupportConsent}) => {
      ...postHogBuildProperties(config),
      kReplaySupportConsentProperty: replaySupportConsent,
    };

/// Tells PostHog which build is evaluating feature flags and whether support
/// recording is on, so flags (and the session-replay linked flag)
/// can be targeted on them (see `docs/feature-flags.md`, "Targeting a build").
///
/// With [reloadFeatureFlags] (the SDK default) flags are fetched again so the
/// properties apply now; pass false when a flag fetch follows anyway (start-up
/// without replay, opting back in), so there is one fetch, not two.
///
/// Flag evaluation reads *person* properties, which these are — sent with the
/// flags request only, never as `$set` (beforeSend drops those anyway).
/// [replaySupportConsent] is remembered, so a call without it (after
/// `Posthog().reset()`, which clears them natively) sends the last value.
Future<void> applyFlagTargetingProperties({bool? replaySupportConsent, bool reloadFeatureFlags = true}) {
  if (replaySupportConsent != null) _replaySupportConsent = replaySupportConsent;
  return Posthog().setPersonPropertiesForFlags(
    flagTargetingProperties(FlavorConfig.current, replaySupportConsent: _replaySupportConsent),
    reloadFeatureFlags: reloadFeatureFlags,
  );
}

/// The build a session came from: which brand (`balsm` / `balsm_pro`) and which
/// environment (`dev` / `staging` / `prod`).
///
/// Registered as PostHog **super properties**, not passed per call, for two
/// reasons. They then ride on *every* event including the natively captured ones
/// (`$application_opened`, `$rageclick`) that never pass through
/// `AnalyticsLogger` — so a dashboard filtered to `flavor = prod` does not
/// silently lose the lifecycle events every retention chart is built on. And the
/// native SDK merges them after `beforeSend`, so they cannot be scrubbed away by
/// mistake.
///
/// Both are build metadata resolved from `--dart-define`s. Neither can carry PHI.
/// The names are the codebase's own (`FlavorConfig.brand` / `.flavor`), not
/// invented dashboard synonyms.
///
/// Web and mobile are already told apart by PostHog's own `$lib`
/// (`posthog-flutter` vs `posthog-js`), so nothing here needs to repeat it.
Map<String, Object> postHogBuildProperties(FlavorConfig config) => {
      'brand': config.brand.name,
      'flavor': config.flavor.name,
    };

/// [ReplayRecorder] over PostHog's session recording; driven by
/// [SupportReplayStopper].
class PostHogReplayRecorder implements ReplayRecorder {
  const PostHogReplayRecorder();

  @override
  Future<void> stop() async {
    await Posthog().stopSessionRecording();
    for (final key in kSupportRecordingKeys) {
      await Posthog().unregister(key);
    }
  }
}

/// The root PostHog takes replay screenshots from. Mounted only on a launch
/// that set the SDK up with replay on; the widget captures nothing otherwise.
Widget sessionReplayRoot(Widget child) => PostHogWidget(child: child);
