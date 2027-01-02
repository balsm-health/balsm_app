import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _private = 'fake-person@example.com/fake-file.pdf';

class _Logger extends NoopAnalyticsLogger {
  final errors = <({Object error, StackTrace? stackTrace, String? message, Map<String, Object?>? context})>[];

  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) =>
      errors.add((error: error, stackTrace: stackTrace, message: message, context: context));
}

class _BrokenLogger extends NoopAnalyticsLogger {
  @override
  void logEvent(String name, {Map<String, Object?>? props, bool key = false}) => throw StateError('broken');

  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) =>
      throw StateError('broken');
}

void main() {
  late _Logger logger;
  late BackupTelemetry telemetry;

  setUp(() {
    BackupTelemetry.resetForTest();
    logger = _Logger();
    telemetry = BackupTelemetry(logger);
  });

  test('an unexpected failure is reported with its stack trace', () {
    final trace = StackTrace.current;
    telemetry.unexpected(BackupStage.backup, StateError(_private), trace);
    expect(logger.errors.single.stackTrace, trace);
  });

  test('only our own exception is sent', () {
    telemetry.unexpected(BackupStage.erase, StateError(_private), StackTrace.current);
    expect(logger.errors.single.error, isA<BackupFailure>());
  });

  test('the private text of the exception is never sent', () {
    telemetry.unexpected(BackupStage.restore, StateError(_private), StackTrace.current);
    final e = logger.errors.single;
    expect('${e.error} ${e.message} ${e.context}', isNot(contains('fake-')));
  });

  test('stage, error class and type are sent', () {
    telemetry.unexpected(BackupStage.switchCloud, PlatformException(code: _private), StackTrace.current);
    expect(logger.errors.single.context, {
      'step': 'switch',
      'error_class': 'platform',
      'type': 'PlatformException',
    });
  });

  test('every context key is allowlisted', () {
    telemetry.unexpected(BackupStage.backup, StateError(_private), StackTrace.current);
    expect(kTelemetryAllowlist, containsAll(logger.errors.single.context!.keys));
  });

  test('the same failure is reported once per app run', () {
    telemetry
      ..unexpected(BackupStage.backup, StateError('one'), StackTrace.current)
      ..unexpected(BackupStage.backup, StateError('two'), StackTrace.current);
    BackupTelemetry(logger).unexpected(BackupStage.backup, StateError('three'), StackTrace.current);
    expect(logger.errors, hasLength(1));
  });

  test('another stage is reported apart', () {
    telemetry
      ..unexpected(BackupStage.backup, StateError('one'), StackTrace.current)
      ..unexpected(BackupStage.restore, StateError('two'), StackTrace.current);
    expect(logger.errors, hasLength(2));
  });

  for (final e in <Object>[
    const SocketException(_private),
    TimeoutException(_private),
    const HttpException(_private),
    const BackupUnavailableException(_private),
    const BackupNotAnsweringException(),
    const BackupStoreQuotaException(),
    const BackupBusyException(),
    const BackupLeftToOtherDeviceException(),
    const RestoreWrongPasswordException(),
    const RestoreWrongRecoveryKeyException(),
    const RestoreVersionGoneException(),
    const RestoreNewerVersionException(),
    const RestoreInsufficientSpaceException(1),
    const FileSystemException(_private, _private, OSError(_private, 28)),
  ]) {
    test('expected, not an error: ${e.runtimeType}', () {
      telemetry.unexpected(BackupStage.backup, e, StackTrace.current);
      expect(logger.errors, isEmpty);
    });
  }

  test('a broken logger never breaks an event', () {
    expect(() => BackupTelemetry(_BrokenLogger()).event(ProductEvent.backupCompleted), returnsNormally);
  });

  test('a broken logger never breaks an error report', () {
    expect(
      () => BackupTelemetry(_BrokenLogger()).unexpected(BackupStage.backup, StateError('x'), StackTrace.current),
      returnsNormally,
    );
  });

  group('background', () {
    test('flush waits for the error to be sent', () async {
      final sent = <Object>[];
      final background = BackgroundErrorLogger(
        send: (error, _, __) => Future<void>.delayed(const Duration(milliseconds: 5), () => sent.add(error)),
      )..logError('x');
      await background.flush();
      expect(sent, ['x']);
    });

    test('flush gives up after its limit', () async {
      final background = BackgroundErrorLogger(
        limit: const Duration(milliseconds: 5),
        send: (_, __, ___) => Completer<void>().future,
      )..logError('x');
      await expectLater(background.flush(), completes);
    });

    test('a failed send is swallowed', () async {
      final background = BackgroundErrorLogger(send: (_, __, ___) async => throw StateError('down'))..logError('x');
      await expectLater(background.flush(), completes);
    });

    test('events are not sent', () async {
      final sent = <Object>[];
      final background = BackgroundErrorLogger(send: (error, _, __) async => sent.add(error))
        ..logEvent('backup_completed', key: true);
      await background.flush();
      expect(sent, isEmpty);
    });
  });
}
