import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../data_source/key_value_data_source.dart';
import 'analytics_consent.dart';

/// Session replay is for support only. It is OFF unless the patient turns on
/// Profile → Privacy & data → "Share screen recordings", which they do when
/// Balsm support asks them to, so support can watch a problem happen.
const bool kReplayConsentDefault = false;

/// How long a "Share screen recordings" yes lasts. It switches itself off
/// after this, so a recording a patient agreed to for one support case does
/// not keep running for months.
const Duration kSupportReplayDuration = Duration(days: 7);

/// Person property PostHog evaluates the replay linked flag on (see
/// `docs/feature-flags.md`, "Session replay (support only)").
const String kReplaySupportConsentProperty = 'replay_support_consent';

/// Super-property keys registered while a support recording runs, so support
/// can find it in PostHog. All on `kNonPhiAllowlist`; none describes the
/// patient.
const String kSupportRecordingKey = 'support_recording';
const String kSupportRecordingExpiresAtKey = 'support_recording_expires_at';
const String kSupportCodeKey = 'support_code';
const List<String> kSupportRecordingKeys = [kSupportRecordingKey, kSupportRecordingExpiresAtKey, kSupportCodeKey];

/// The super properties a support-recording launch registers: that it is one,
/// when the consent runs out, and the random support code the patient reads
/// out to support. Device, OS and app version come from the native SDK; brand
/// and flavor from `postHogBuildProperties`.
Map<String, Object> supportRecordingSuperProperties({required DateTime until, required String code}) => {
      kSupportRecordingKey: true,
      kSupportRecordingExpiresAtKey: until.toUtc().toIso8601String(),
      kSupportCodeKey: code,
    };

/// No 0/O, 1/I/L: the patient reads it out or types it.
const _supportCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/// A fresh random 8-character support code. Random, not derived from any id,
/// so it reveals nothing and stays the same for the whole 7 days.
String newSupportCode([Random? random]) {
  final r = random ?? Random.secure();
  return List.generate(8, (_) => _supportCodeAlphabet[r.nextInt(_supportCodeAlphabet.length)]).join();
}

/// The patient's support-recording consent: loaded once at bootstrap, changed
/// from Privacy & data. Device-wide, like [AnalyticsConsent], so the next
/// account to sign in cannot inherit a yes it never gave.
///
/// Stored as an expiry time, not a bool: on is "until this moment". A launch
/// after that moment finds it expired and clears it, so recording is off from
/// that launch on.
///
/// The PostHog SDK only reads it at setup: a change here takes effect on the
/// next app start ([enabledAtLaunch] is what this launch runs with). Turning
/// it off also stops a running recording at once (see [SupportReplayStopper]).
class ReplayConsent extends ChangeNotifier {
  ReplayConsent({
    required DateTime? until,
    required TelemetryPrefs prefs,
    String? supportCode,
    DateTime Function() clock = DateTime.now,
  })  : _until = until,
        _supportCode = supportCode,
        _prefs = prefs,
        _clock = clock,
        enabledAtLaunch = until != null && until.isAfter(clock());

  /// Reads the consent, clearing it if it has expired. Also drops the old
  /// `replayEnabled` bool: that was a yes to recording the sign-in screens and
  /// is not a yes to support recordings.
  static Future<ReplayConsent> load(GlobalKVDataSource kv, {DateTime Function() clock = DateTime.now}) async {
    final prefs = TelemetryPrefs(kv);
    await prefs.clearLegacyReplayEnabled();
    var until = await prefs.supportReplayUntil();
    var code = await prefs.supportCode();
    if (until != null && !until.isAfter(clock())) {
      await prefs.setSupportReplayUntil(null);
      until = null;
    }
    if (until == null && code != null) {
      await prefs.setSupportCode(null);
      code = null;
    } else if (until != null && code == null) {
      code = newSupportCode();
      await prefs.setSupportCode(code);
    }
    return ReplayConsent(until: until, prefs: prefs, supportCode: code, clock: clock);
  }

  final TelemetryPrefs _prefs;
  final DateTime Function() _clock;
  DateTime? _until;

  /// Whether the SDK was set up with this consent on at launch (before
  /// analytics consent is taken into account).
  final bool enabledAtLaunch;

  bool _recording = false;

  /// Whether this launch is recording: set at bootstrap when the SDK was set
  /// up with replay on, cleared when [SupportReplayStopper] stops it. A
  /// recording, once stopped, does not restart until the next app start.
  bool get recording => _recording;

  /// Bootstrap only: the SDK was set up with replay on for this launch.
  void markRecording() {
    _recording = true;
    notifyListeners();
  }

  void _markStopped() {
    if (!_recording) return;
    _recording = false;
    notifyListeners();
  }

  /// When the consent switches itself off; null while off.
  DateTime? get until => _until;

  String? _supportCode;

  /// The code the patient sends to support so they can find the recording
  /// (registered as the `support_code` super property). Null while off.
  String? get supportCode => enabled ? _supportCode : null;

  bool get enabled {
    final until = _until;
    return until != null && until.isAfter(_clock());
  }

  /// On: valid for [kSupportReplayDuration] from now. Off: cleared.
  Future<void> set(bool value) async {
    if (value == enabled) return;
    _until = value ? _clock().add(kSupportReplayDuration) : null;
    _supportCode = value ? newSupportCode() : null;
    notifyListeners();
    await _prefs.setSupportReplayUntil(_until);
    await _prefs.setSupportCode(_supportCode);
  }
}

/// Overridden at bootstrap with the loaded instance; the default throws so a
/// screen can never read an unloaded consent and assume either answer.
final replayConsentProvider = ChangeNotifierProvider<ReplayConsent>(
  (ref) => throw UnimplementedError('replayConsentProvider is overridden at bootstrap'),
);

/// Whether this launch sets PostHog up with session replay on: only with
/// analytics consent AND an unexpired support-recording consent.
bool supportReplayActive({required bool analyticsEnabled, required ReplayConsent replay}) =>
    analyticsEnabled && replay.enabledAtLaunch && replay.enabled;

/// Stops the vendor's screen recorder (and drops the support-recording super
/// properties). The PostHog adapter implements it; this file never imports a
/// vendor SDK.
// Port interface; PostHog implements it and tests substitute fakes.
// ignore: one_member_abstracts
abstract class ReplayRecorder {
  Future<void> stop();
}

/// Stops a running support recording as soon as the patient withdraws either
/// consent (analytics or "Share screen recordings"). It never starts one:
/// recording starts only from a launch whose SDK setup had replay on.
class SupportReplayStopper implements AnalyticsConsentSink {
  SupportReplayStopper({required ReplayRecorder recorder, required ReplayConsent replay})
      : _recorder = recorder,
        _replay = replay {
    _replay.addListener(_onReplayChanged);
  }

  final ReplayRecorder _recorder;
  final ReplayConsent _replay;
  bool _stopped = false;

  /// Whether [ReplayRecorder.stop] has been called.
  bool get stopped => _stopped;

  @override
  void setAnalyticsEnabled(bool enabled) {
    if (!enabled) _stop();
  }

  void _onReplayChanged() {
    if (!_replay.enabled) _stop();
  }

  void _stop() {
    if (_stopped) return;
    _stopped = true;
    // Fire-and-forget: a recorder error must never break the settings screen.
    _recorder.stop().ignore();
    _replay._markStopped();
  }
}
