// Shared by the cov_shell_bootstrap_*_test.dart files. One boot per file: a second in the
// same isolate trips a ticker assertion.
import 'dart:io';

import 'package:account/account.dart';
import 'package:app/brands/balsm/main_balsm.dart' as balsm;
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:profile/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cov_shell_harness.dart';

class BootDetails extends Mock implements AccountProfileUseCase {}

class BootSignIn extends Mock implements SignInUseCase {}

class BootProfiles extends Mock implements HealthProfilesDataSource {}

const bootUser = UserId.value('u-boot');
const bootOther = UserId.value('u-other');

/// The plugins `bootstrap` needs, over a temp directory and an in-memory
/// keychain. Returns both.
(Directory, Map<String, String>) bootDevice(WidgetTester tester) {
  final dir = Directory.systemTemp.createTempSync('cov_shell_boot');
  addTearDown(() => dir.deleteSync(recursive: true));
  final keys = <String, String>{};
  void mock(String name, Object? Function(MethodCall) answer) {
    final channel = MethodChannel(name);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async => answer(c));
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  }

  mock('plugins.flutter.io/path_provider', (_) => dir.path);
  mock('plugins.it_nomads.com/flutter_secure_storage', (call) {
    final args = (call.arguments as Map?) ?? const {};
    return switch (call.method) {
      'write' => keys[args['key'] as String] = args['value'] as String,
      'delete' => keys.remove(args['key']),
      'readAll' => keys,
      'containsKey' => keys.containsKey(args['key']),
      _ => keys[args['key']],
    };
  });
  mock('dev.fluttercommunity.plus/connectivity', (_) => ['wifi']);
  mock('dev.fluttercommunity.plus/connectivity_status', (_) => null);
  // The background-backup plugin has a real implementation on a Mac and none on
  // Linux, so without this the same test passes in CI and fails here.
  const scheduler = 'dev.flutter.pigeon.workmanager_platform_interface.WorkmanagerHostApi';
  for (final call in const ['initialize', 'cancelByUniqueName']) {
    final channel = '$scheduler.$call';
    final done = const StandardMessageCodec().encodeMessage(const <Object?>[null]);
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(channel, (_) async => done);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMessageHandler(channel, null));
  }
  mockShellPlugins(tester);
  SharedPreferences.setMockInitialValues(const {});
  return (dir, keys);
}

/// The framework error handler `bootstrap` installed. The binding's own goes
/// straight back, or a failing expect could not be reported.
late FlutterExceptionHandler bootOnError;

Future<ProviderContainer> boot(WidgetTester tester, {List<Override> overrides = const []}) async {
  late ProviderContainer container;
  final onError = FlutterError.onError;
  await tester.runAsync(
    () => balsm.bootstrap(
      extraOverrides: overrides,
      onContainerReady: (c) async {
        container = c;
        bootOnError = FlutterError.onError!;
      },
    ),
  );
  FlutterError.onError = onError;
  await tester.pump(const Duration(seconds: 3));
  expect(tester.takeException(), isNull);
  await frames(tester);
  return container;
}

Future<void> bootDown(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
  container.dispose();
  await tester.pump(const Duration(seconds: 30));
}

/// Lets real I/O started by a bus listener finish.
Future<void> bootIo(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await tester.pump();
}
