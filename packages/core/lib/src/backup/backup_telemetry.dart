import 'dart:async';
import 'dart:io' show FileSystemException, HttpException, SocketException, TlsException;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:googleapis/drive/v3.dart' show DetailedApiRequestError;
import 'package:http/http.dart' as http;

import '../telemetry/analytics_logger.dart';
import '../telemetry/product_events.dart';
import 'backup_exceptions.dart';
import 'engine/backup_run_lock.dart';
import 'engine/restore_engine.dart';
import 'store/backup_store.dart';

/// What the backup was doing when it failed. [id] is what is sent.
enum BackupStage {
  backup('backup'),
  erase('erase'),
  switchCloud('switch'),
  check('check'),
  restore('restore'),

  /// Undoing, at launch, a restore that was cut short.
  recovery('recovery'),

  /// The background task itself, outside the run it starts.
  background('background');

  const BackupStage(this.id);
  final String id;
}

/// What is sent in place of the exception that was caught, whose text may name
/// files or accounts or quote database values. Constants only.
class BackupFailure implements Exception {
  const BackupFailure({required this.stage, required this.errorClass, required this.type});

  final BackupStage stage;
  final String errorClass;

  /// The caught exception's type name.
  final String type;

  @override
  String toString() => 'BackupFailure(${stage.id}, $errorClass, $type)';
}

/// The constant that stands for [e] in events and in the sync status.
String backupErrorClass(Object e) => switch (e) {
      BackupUnavailableException() => 'unavailable',
      BackupNotAnsweringException() => 'not_answering',
      SocketException() || TimeoutException() || http.ClientException() => 'network',
      FileSystemException() => 'filesystem',
      PlatformException() => 'platform',
      _ => 'other',
    };

const _kNoSpaceErrno = 28;

/// Whether [e] is a condition the feature is made to meet (no connection, a
/// full cloud, a wrong password…), not a fault of the app.
bool isExpectedBackupError(Object e) => switch (e) {
      SocketException() || TimeoutException() || http.ClientException() => true,
      HttpException() || TlsException() => true,
      BackupUnavailableException() || BackupNotAnsweringException() || BackupStoreQuotaException() => true,
      BackupBusyException() || BackupLeftToOtherDeviceException() => true,
      RestoreWrongPasswordException() || RestoreWrongRecoveryKeyException() => true,
      RestoreVersionGoneException() || RestoreNewerVersionException() || RestoreInsufficientSpaceException() => true,
      // iCloud asks to slow down.
      PlatformException(code: 'busy') => true,
      FileSystemException(:final osError) => osError?.errorCode == _kNoSpaceErrno,
      // Drive: the session ended, too many requests, or its servers fail.
      DetailedApiRequestError(:final status) => status == 401 || status == 429 || (status ?? 0) >= 500,
      _ => false,
    };

/// Events and error reports of the encrypted backup, through the app's
/// [AnalyticsLogger]. Never throws: telemetry must not stop a backup.
class BackupTelemetry {
  const BackupTelemetry(this._logger);

  final AnalyticsLogger _logger;

  /// Failures already reported in this app run, so retries do not repeat them.
  static final _reported = <String>{};

  @visibleForTesting
  static void resetForTest() => _reported.clear();

  void event(String name, {Map<String, Object?>? props, bool key = false}) {
    try {
      _logger.logEvent(name, props: props, key: key);
    } on Object {
      // See the class comment.
    }
  }

  /// Reports [e] as an error unless it is expected or was already reported in
  /// this run. Only a [BackupFailure] and [stackTrace] are sent, never [e].
  void unexpected(BackupStage stage, Object e, StackTrace? stackTrace, {String? errorClass}) {
    if (isExpectedBackupError(e)) return;
    final failure = BackupFailure(
      stage: stage,
      errorClass: errorClass ?? backupErrorClass(e),
      type: '${e.runtimeType}',
    );
    if (!_reported.add('$failure')) return;
    try {
      _logger.logError(
        failure,
        stackTrace: stackTrace,
        context: {'step': stage.id, 'error_class': failure.errorClass, 'type': failure.type},
      );
    } on Object {
      // See the class comment.
    }
  }

  /// Looking for backups in [target] failed.
  void searchFailed(String target, Object e, StackTrace stackTrace) {
    unexpected(BackupStage.restore, e, stackTrace);
    event(ProductEvent.restoreSearchFailed, props: {'target': target, 'error_class': backupErrorClass(e)});
  }
}
