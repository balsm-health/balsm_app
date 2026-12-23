import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DevLogBuffer', () {
    final buffer = DevLogBuffer.instance;
    setUp(buffer.clear);

    test('counts levels and drops the oldest past its cap', () {
      expect(buffer.lastAt, isNull);
      buffer
        ..add('error', 'e')
        ..add('warn', 'w')
        ..add('log', 'l');
      expect((buffer.total, buffer.errorCount, buffer.warnCount), (3, 1, 1));
      expect(buffer.lastAt, buffer.entries.last.ts);

      for (var i = 0; i < 600; i++) {
        buffer.add('log', '$i');
      }
      expect(buffer.total, lessThanOrEqualTo(600));
      expect(buffer.entries.first.message, isNot('e'));
      expect(buffer.entries.last.message, '599');
      expect(() => buffer.entries.clear(), throwsUnsupportedError);
    });

    test('install captures prints and errors once, still calling the handlers before it', () {
      final printed = <String?>[];
      final flutterErrors = <FlutterErrorDetails>[];
      final platformErrors = <Object>[];
      final originals = (debugPrint, FlutterError.onError, PlatformDispatcher.instance.onError);
      addTearDown(() {
        debugPrint = originals.$1;
        FlutterError.onError = originals.$2;
        PlatformDispatcher.instance.onError = originals.$3;
      });
      debugPrint = (message, {wrapWidth}) => printed.add(message);
      FlutterError.onError = flutterErrors.add;
      PlatformDispatcher.instance.onError = (error, stack) {
        platformErrors.add(error);
        return true;
      };

      buffer
        ..install()
        ..install();
      debugPrint('hello');
      debugPrint(null);
      FlutterError.onError!(FlutterErrorDetails(exception: StateError('boom')));
      final handled = PlatformDispatcher.instance.onError!('lost', StackTrace.empty);

      expect(handled, isTrue);
      expect(printed, ['hello', null]);
      expect(flutterErrors, hasLength(1));
      expect(platformErrors, ['lost']);
      expect(buffer.entries.map((e) => (e.level, e.message)), [
        ('log', 'hello'),
        ('error', 'Bad state: boom'),
        ('error', 'Uncaught: lost'),
      ]);
    });
  });

  group('DevConfigStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
    });

    test('saved environments are added, edited, deleted and survive a reload', () async {
      final store = DevConfigStore();
      final a = await store.addSavedEnv(' A ', ' http://a ');
      await Future<void>.delayed(const Duration(milliseconds: 1));
      final b = await store.addSavedEnv('B', 'http://b');
      await store.updateSavedEnv(a.id, ' A2 ', ' http://a2 ');
      await store.deleteSavedEnv(b.id);

      final reloaded = DevConfigStore();
      await reloaded.load();
      expect(reloaded.savedEnvs.map((e) => (e.name, e.url)), [('A2', 'http://a2')]);
    });

    test('a corrupt saved list reads as empty', () async {
      SharedPreferences.setMockInitialValues({'balsm_dev_saved_envs': '{not json'});
      final store = DevConfigStore();
      await store.load();
      expect(store.savedEnvs, isEmpty);
    });

    test('flags persist and the log key is kept until regenerated', () async {
      final store = DevConfigStore();
      await store.load();
      final key = store.encKey;
      expect(key, matches(RegExp(r'^[0-9a-f]{40}$')));
      await store.setFlag('offline', true);

      final reloaded = DevConfigStore();
      await reloaded.load();
      expect((reloaded.flag('offline'), reloaded.flag('unknown'), reloaded.encKey), (true, false, key));

      expect(await reloaded.regenerateEncKey(), isNot(key));
      final again = DevConfigStore();
      await again.load();
      expect(again.encKey, reloaded.encKey);
    });

    test('the flag provider follows the shared store and lets go of it', () async {
      final container = ProviderContainer(retry: noProviderRetry);
      final store = container.read(devConfigStoreProvider);
      expect(store, same(DevConfigStore.instance));
      final seen = <bool>[];
      container.listen(devFlagProvider('slow_net'), (_, v) => seen.add(v), fireImmediately: true);
      await store.setFlag('slow_net', true);
      await container.pump();
      await store.setFlag('slow_net', false);
      await container.pump();
      expect(seen, [false, true, false]);
      container.dispose();
    });
  });
}
