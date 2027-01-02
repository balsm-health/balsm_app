import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// Exclusive lock over backup operations, shared by every isolate and
/// process of the app (the foreground app and the OS background task).
///
/// The lock is [file], created with `O_CREAT | O_EXCL`
/// (`File.create(exclusive: true)`) and holding the holder's random token.
/// POSIX record locks (`RandomAccessFile.lock`) are not used: they are per
/// process, so two isolates of one process (Android's WorkManager engine runs
/// in the app's process) would both get them.
///
/// Ownership is the token, not the file's existence:
/// - A holder refreshes the file's modification time every [heartbeat], only
///   while the token is still its own. A file older than [staleAfter] belongs
///   to a holder that died or was suspended, and may be taken over.
/// - Take-over renames the file to a unique name, then checks the moved
///   file's age again: if it was refreshed in between, the lock was live, so
///   it is put back and the contender backs off.
/// - [release] deletes the file only while it still carries this holder's
///   token, so a holder whose lock was taken over never deletes the new one.
/// - A long operation calls [stillHeld] before each write that must not race
///   another holder (a suspended iOS app resumes with its lock gone).
class BackupRunLock {
  BackupRunLock(
    this.file, {
    this.staleAfter = const Duration(minutes: 5),
    this.heartbeat = const Duration(minutes: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final File file;
  final Duration staleAfter;
  final Duration heartbeat;
  final DateTime Function() _now;

  /// Runs between the staleness check and the take-over rename (tests only).
  @visibleForTesting
  Future<void> Function()? beforeTakeover;

  static final _random = Random.secure();

  Timer? _beat;
  String? _token;

  /// Takes the lock if it is free (or stale); false when another holder has it.
  Future<bool> tryAcquire() async {
    if (_token != null && await stillHeld()) return true;
    // A lock lost to a take-over: stop its heartbeat before trying again.
    _beat?.cancel();
    _beat = null;
    _token = null;
    if (await _create()) return true;
    if (!await _isStale(file)) return false;
    await beforeTakeover?.call();
    final aside = File('${file.path}.stale-${_now().microsecondsSinceEpoch}-${_newToken()}');
    try {
      await file.rename(aside.path);
    } on FileSystemException {
      return false; // Another contender took it over first.
    }
    if (!await _isStale(aside)) {
      // Refreshed after our check: we moved a live lock. Put it back unless
      // someone already created a new one, then back off.
      // Async on purpose: the sync variant would block the UI isolate.
      // ignore: avoid_slow_async_io
      if (!await file.exists()) await _renameQuietly(aside, file);
      await _deleteQuietly(aside);
      return false;
    }
    await _deleteQuietly(aside);
    return _create();
  }

  /// Whether the file still carries this holder's token.
  Future<bool> stillHeld() async {
    final token = _token;
    if (token == null) return false;
    try {
      return await file.readAsString() == token;
    } on FileSystemException {
      return false;
    }
  }

  /// Waits up to [patience] for the holder to finish.
  Future<bool> acquire({
    Duration patience = const Duration(seconds: 30),
    Duration every = const Duration(milliseconds: 500),
  }) async {
    var left = patience;
    while (!await tryAcquire()) {
      if (left <= Duration.zero) return false;
      await Future<void>.delayed(every);
      left -= every;
    }
    return true;
  }

  Future<void> release() async {
    _beat?.cancel();
    _beat = null;
    if (await stillHeld()) await _deleteQuietly(file);
    _token = null;
  }

  Future<bool> _create() async {
    final token = _newToken();
    try {
      await file.parent.create(recursive: true);
      await file.create(exclusive: true);
    } on FileSystemException {
      return false;
    }
    // A contender seeing the file before the token lands sees a fresh file
    // and backs off.
    await file.writeAsString(token, flush: true);
    _token = token;
    _beat = Timer.periodic(heartbeat, (_) => unawaited(_touch()));
    return true;
  }

  Future<bool> _isStale(File f) async {
    try {
      // Async on purpose: the sync variant would block the UI isolate.
      // ignore: avoid_slow_async_io
      return _now().difference(await f.lastModified()) > staleAfter;
    } on FileSystemException {
      return false; // Gone meanwhile: the next attempt can create it.
    }
  }

  Future<void> _touch() async {
    if (!await stillHeld()) return;
    try {
      await file.setLastModified(_now());
    } on FileSystemException {
      // Best effort; a missed beat only risks an early take-over.
    }
  }

  static String _newToken() =>
      List<int>.generate(16, (_) => _random.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static Future<void> _renameQuietly(File from, File to) async {
    try {
      await from.rename(to.path);
    } on FileSystemException {
      // Lost to a concurrent create; the backed-off holder finds out via stillHeld.
    }
  }

  static Future<void> _deleteQuietly(File f) async {
    try {
      await f.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

/// Another isolate or process holds the [BackupRunLock] for too long.
class BackupBusyException implements Exception {
  const BackupBusyException();
  @override
  String toString() => 'BackupBusyException';
}
