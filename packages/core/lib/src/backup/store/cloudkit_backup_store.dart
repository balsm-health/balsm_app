import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter/services.dart';

import '../../extensions/awake_timeout.dart';
import 'backup_store.dart';

/// [BackupStore] over the user's private CloudKit database, through the iOS
/// `CloudKitBackupPlugin`. Native `quota` and `noAccount` errors surface as the
/// store's own exceptions and `network` as a [SocketException]; any other [PlatformException] propagates.
///
/// Asked too often, iCloud says how long to wait: the call waits that long and
/// tries again, up to [_maxRetries] times.
///
/// iCloud may give no answer at all: every call has limits, and past them it
/// is a [BackupNotAnsweringException], never "not there".
class CloudKitBackupStore implements BackupStore {
  CloudKitBackupStore({MethodChannel? channel, Future<void> Function(Duration)? pause})
      : _channel = channel ?? const MethodChannel('balsm/cloudkit'),
        _pause = pause ?? Future<void>.delayed;

  final MethodChannel _channel;
  final Future<void> Function(Duration) _pause;

  static const _maxRetries = 3;

  /// A longer wait is left to the next run.
  static const _maxPause = Duration(minutes: 1);

  static const _Limit _accountLimit = (quiet: Duration(seconds: 30), atMost: Duration(seconds: 30));

  /// For what carries no file. A look through many pages shows life with each.
  static const _Limit _limit = (quiet: Duration(minutes: 1), atMost: Duration(minutes: 10));

  /// A large file on a slow network goes on for as long as it moves.
  static const _Limit _transferLimit = (quiet: Duration(minutes: 2), atMost: Duration(hours: 12));

  /// The plugin keeps the limits itself. When not even it answers, this much
  /// later the call is over all the same.
  static const _grace = Duration(seconds: 15);

  @override
  Future<void> put(String path, Uint8List bytes) => _call('put', {'path': path, 'bytes': bytes}, _transferLimit);

  @override
  Future<Uint8List?> get(String path) => _call('get', {'path': path}, _transferLimit);

  @override
  Future<Set<String>> list(String prefix) async => {
        ...?(await _call<List<Object?>>('list', {'prefix': prefix}))?.cast<String>(),
      };

  @override
  Future<void> delete(String path) => _call('delete', {'path': path});

  @override
  Future<void> deletePrefix(String prefix) => _call('deletePrefix', {'prefix': prefix});

  /// The platform channel holds no connection.
  @override
  Future<void> close() async {}

  /// 'available', 'noAccount', 'restricted' or 'temporarilyUnavailable'.
  Future<String> accountStatus() async => (await _call<String>('accountStatus', const {}, _accountLimit))!;

  Future<T?> _call<T>(String method, Map<String, Object?> args, [_Limit limit = _limit, int tried = 0]) async {
    try {
      final answer = _channel.invokeMethod<T>(method, {
        ...args,
        'quiet': limit.quiet.inSeconds,
        'atMost': limit.atMost.inSeconds,
      });
      return await answer.awakeTimeout(limit.atMost + _grace);
    } on TimeoutException {
      throw const BackupNotAnsweringException();
    } on PlatformException catch (e) {
      final wait = Duration(milliseconds: (((e.details as num?) ?? 5) * 1000).ceil());
      if (e.code == 'busy' && tried < _maxRetries && wait <= _maxPause) {
        await _pause(wait);
        return _call(method, args, limit, tried + 1);
      }
      throw switch (e.code) {
        'quota' => const BackupStoreQuotaException(),
        'noAccount' => BackupUnavailableException(e.message ?? 'No iCloud account'),
        'network' => SocketException(e.message ?? 'iCloud cannot be reached'),
        'silent' => const BackupNotAnsweringException(),
        _ => e,
      };
    }
  }
}

/// Without a sign of life, and in all.
typedef _Limit = ({Duration quiet, Duration atMost});
