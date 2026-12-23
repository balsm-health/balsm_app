import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/dev/dev_console_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SlowProbe extends ServerHealthProbe {
  final answer = Completer<ServerHealthResult>();
  @override
  Future<ServerHealthResult> check(String baseUrl) => answer.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an answer arriving after a reset is dropped', () async {
    final probe = _SlowProbe();
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [serverHealthProvider.overrideWith(() => ServerHealthNotifier(probe))],
    );
    addTearDown(container.dispose);
    container.listen(serverHealthProvider, (_, __) {});

    final check = container.read(serverHealthProvider.notifier).check('http://old');
    container.read(serverHealthProvider.notifier).reset();
    probe.answer.complete(const ServerHealthy(statusCode: 200, elapsed: Duration.zero));
    await check;

    expect(container.read(serverHealthProvider), ServerHealthState());
  });

  test('log and config changes count up, and listening stops on dispose', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final container = ProviderContainer(retry: noProviderRetry);
    final counts = <int>[];
    container.listen(devConsoleChangesProvider, (_, v) => counts.add(v), fireImmediately: true);
    DevLogBuffer.instance.add('log', 'x');
    await DevConfigStore.instance.setFlag('offline', false);
    await container.pump();
    expect(counts.last, 2);
    container.dispose();
    DevLogBuffer.instance.add('log', 'y');
  });

  test('equal state reads equal', () {
    ServerHealthState state() =>
        ServerHealthState(status: ServerHealthStatus.ok, message: 'm', details: const {'a': 1});
    expect(state().hashCode, state().hashCode);
    expect(state(), state());
    expect(const BugReportDraft().hashCode, const BugReportDraft().hashCode);
  });
}
