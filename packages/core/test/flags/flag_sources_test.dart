// Constructed without const, so that the constructors run.
// ignore_for_file: prefer_const_constructors
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StaticFlagSource', () {
    test('parses on/off pairs, a bare key as on, and ignores junk', () {
      expect(
        StaticFlagSource.parse(' a ; b=OFF, c=1,d=maybe, =on,, e=true'),
        {'a': true, 'b': false, 'c': true, 'e': true},
      );
    });

    test('serves what it holds and nothing else', () async {
      final source = StaticFlagSource({'a': true});
      await source.refresh();
      expect(source.name, 'build');
      expect(await source.read('a'), isTrue);
      expect(await source.read('b'), isNull);
      expect(await StaticFlagSource.fromEnvironment().read('a'), isNull);
    });
  });

  group('PostHogFlagSource', () {
    const channel = MethodChannel('posthog_flutter');
    late List<String> calls;
    Object? answer;

    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'getFeatureFlag' ? answer : null;
      });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });

    test('asks PostHog nothing without consent', () async {
      final source = PostHogFlagSource(allowed: () => false);
      await source.refresh();
      expect(await source.read('a'), isNull);
      expect(source.name, 'posthog');
      expect(calls, isEmpty);
    });

    test('maps a boolean or a variant name to on/off, anything else to unknown', () async {
      var allowed = true;
      final source = PostHogFlagSource(allowed: () => allowed);
      expect(await source.read('a'), isNull, reason: 'nothing fetched yet');
      await source.refresh();
      for (final (given, expected) in [(true, true), (false, false), ('variant', true), ('', false), (3, null)]) {
        answer = given;
        expect(await source.read('a'), expected, reason: '$given');
      }
      allowed = false;
      expect(await source.read('a'), isNull, reason: 'consent withdrawn');
      expect(calls.first, 'reloadFeatureFlags');
    });
  });

  test('the default provider has no flags, and labels survive on a flag', () {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    expect(container.read(featureFlagsProvider).flags, isEmpty);
    final flag = FeatureFlag('k'.substring(0), fallback: true, label: 'l', description: 'd');
    final flags = FeatureFlags(flags: [flag]);
    expect(flags.isOn(flag), isTrue);
    expect(flags.sourceOf(flag), isNull);
    expect(flags.overrideOf(flag), isNull);
  });

  test('stored flags that are not a JSON object are ignored', () async {
    const flag = FeatureFlag('a', fallback: true, label: 'A');
    for (final raw in ['[1]', '{', '']) {
      final flags = FeatureFlags(flags: [flag], store: _Store(raw));
      await flags.load();
      expect(flags.isOn(flag), isTrue, reason: raw);
    }
  });
}

class _Store implements KeyValueDataSource {
  _Store(this.raw);
  final String raw;

  @override
  Future<T?> get<T>(String key) async => raw as T;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
