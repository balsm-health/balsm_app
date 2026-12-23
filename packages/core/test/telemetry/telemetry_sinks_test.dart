// Constructors are called without const on purpose, so that they run.
// ignore_for_file: prefer_const_constructors
import 'package:core/core.dart';
import 'package:core/src/telemetry/fire_and_forget.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialPageRoute;
import 'package:mocktail/mocktail.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:posthog_flutter/src/posthog_flutter_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Logger extends Mock implements AnalyticsLogger {}

class _Kv extends Mock implements GlobalKVDataSource {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('posthog_flutter');
  final calls = <MethodCall>[];
  Object? Function(MethodCall call) reply = (_) => null;

  setUpAll(() => FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.dev));
  setUp(() {
    calls.clear();
    reply = (_) => null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  });

  test('providers default to silent backends and unloaded consent throws', () async {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    expect(container.read(analyticsLoggerProvider), isA<NoopAnalyticsLogger>());
    expect(await container.read(feedbackReporterProvider).send(UserFeedback(rating: 1)), isFalse);
    expect(() => container.read(analyticsConsentProvider), throwsA(anything));
    expect(() => container.read(replayConsentProvider), throwsA(anything));
  });

  test('the noop logger accepts every call', () async {
    final logger = NoopAnalyticsLogger()
      ..logEvent('e')
      ..log('m')
      ..logError('e')
      ..setUser('u');
    await logger.flush();
  });

  test('the multi logger forwards every call to every provider', () async {
    final first = _Logger();
    final second = _Logger();
    for (final logger in [first, second]) {
      when(logger.flush).thenAnswer((_) async {});
    }
    final stack = StackTrace.current;
    final multi = MultiAnalyticsLogger([first, second])
      ..logEvent('e', props: {'count': 1}, key: true)
      ..log('m', level: LogLevel.error)
      ..logError('boom', stackTrace: stack, message: 'x', fatal: true)
      ..setUser('u');
    await multi.flush();
    for (final logger in [first, second]) {
      verify(() => logger.logEvent('e', props: {'count': 1}, key: true)).called(1);
      verify(() => logger.log('m', level: LogLevel.error)).called(1);
      verify(() => logger.logError('boom', stackTrace: stack, message: 'x', fatal: true)).called(1);
      verify(() => logger.setUser('u')).called(1);
      verify(logger.flush).called(1);
    }
  });

  // The console sink writes to the VM service, which a test cannot read back.
  test('the console logger takes every call and level', () async {
    final logger = ConsoleAnalyticsLogger()
      ..logEvent('e', props: {'secretField': 'x'}, key: true)
      ..logEvent('e')
      ..logError(StateError('s'), message: 'm', context: {'count': 1})
      ..logError(StateError('s'), fatal: true)
      ..setUser('u');
    for (final level in LogLevel.values) {
      logger.log('m', level: level);
    }
    await logger.flush();
  });

  test('the dev log sink ignores identity and keeps scrubbed error context', () async {
    final buffer = DevLogBuffer.instance..clear();
    final logger = DevLogAnalyticsLogger(buffer: buffer)
      ..setUser('u')
      ..logError(StateError('s'), context: {'secretField': 'SENSITIVE'}, fatal: true);
    await logger.flush();
    expect(buffer.entries.single.message, startsWith('FATAL StateError'));
    expect(buffer.entries.single.message, isNot(contains('SENSITIVE')));
  });

  test('fireAndForget accepts both a future and a plain value', () async {
    var ran = false;
    fireAndForget(Future(() => ran = true));
    fireAndForget(null);
    await pumpEventQueue();
    expect(ran, isTrue);
  });

  test('the route observer logs where a pop or replace lands', () {
    final logger = _Logger();
    final observer = AnalyticsRouteObserver(logger);
    Route<void> route(String name) =>
        MaterialPageRoute(builder: (_) => SizedBox(), settings: RouteSettings(name: name));
    observer
      ..didPop(route('b'), route('a'))
      ..didReplace(newRoute: route('c'), oldRoute: route('a'))
      ..didReplace();
    verify(() => logger.logEvent(kScreenViewEvent, props: {'route': 'a', 'action': 'pop'})).called(1);
    verify(() => logger.logEvent(kScreenViewEvent, props: {'route': 'c', 'action': 'replace'})).called(1);
    verifyNoMoreInteractions(logger);
  });

  test('campaign attribution never fails a launch', () async {
    final kv = _Kv();
    when(() => kv.get<Map<String, dynamic>>(any())).thenThrow(StateError('broken store'));
    expect(await CampaignAttribution.resolve(kv), isEmpty);
  });

  test('a stored consent with no support code gets one', () async {
    SharedPreferences.setMockInitialValues({});
    final kv = await SharedPrefsKVDataSource.create();
    final consent = await ReplayConsent.load(kv);
    await consent.set(true);
    await TelemetryPrefs(kv).setSupportCode(null);
    final reloaded = await ReplayConsent.load(kv);
    expect(reloaded.supportCode, hasLength(8));
    expect(await TelemetryPrefs(kv).supportCode(), reloaded.supportCode);
  });

  group('LivePostHogClient', () {
    test('every call reaches the SDK', () async {
      final client = LivePostHogClient();
      await client.capture('e', {'count': 1});
      await client.identify('u');
      await client.reset();
      await client.enable();
      await client.disable();
      await client.flush();
      await client.applyFlagTargeting();
      await client.setScreen('app/home');
      expect(
        calls.map((c) => c.method),
        containsAllInOrder(
          ['capture', 'identify', 'reset', 'setPersonPropertiesForFlags', 'enable', 'disable', 'flush', 'register'],
        ),
      );
    });

    test('a failing flush stays inside telemetry', () async {
      reply = (call) => call.method == 'flush' ? throw PlatformException(code: 'gone') : null;
      await expectLater(PostHogAnalyticsLogger().flush(), completes);
      expect(calls.map((c) => c.method), contains('flush'));
      calls.clear();
      await PostHogAnalyticsLogger(enabled: false).flush();
      expect(calls, isEmpty);
    });

    test('stopping a recording drops its super properties', () async {
      await PostHogReplayRecorder().stop();
      expect(calls.map((c) => c.method), ['stopSessionRecording', 'unregister', 'unregister', 'unregister']);
      expect(sessionReplayRoot(SizedBox()), isA<PostHogWidget>());
    });
  });

  group('survey guard', () {
    Map<String, dynamic> refused(String type) => {
          'presentationId': 'p',
          'questions': [
            {'type': type},
          ],
        };

    test('a platform failure while closing a refused survey is swallowed', () async {
      reply = (_) => throw PlatformException(code: 'gone');
      final guard = ChoiceOnlySurveyPlatform()..setAnalyticsEnabled(true);
      await guard.showSurvey(refused('open'));
      expect(calls.single.method, 'surveyAction');
    });

    test('a refused survey without a presentation id is only reported', () async {
      final reasons = <String>[];
      await ChoiceOnlySurveyPlatform(onRefused: reasons.add).showSurvey({'questions': 'x'});
      expect(reasons, ['free_text']);
      expect(calls, isEmpty);
    });

    test('install puts the guard in front of the SDK', () {
      final original = PosthogFlutterPlatformInterface.instance;
      addTearDown(() => PosthogFlutterPlatformInterface.instance = original);
      final guard = ChoiceOnlySurveyPlatform.install();
      expect(PosthogFlutterPlatformInterface.instance, same(guard));
    });

    test('the survey observer records no screen of its own', () async {
      (surveyContextObserver() as PosthogObserver)
          .didPush(MaterialPageRoute(builder: (_) => SizedBox(), settings: RouteSettings(name: 'x')), null);
      await pumpEventQueue();
      expect(calls.where((c) => c.method == 'screen'), isEmpty);
    });
  });
}
