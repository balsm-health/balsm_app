import 'dart:async';
import 'dart:io';

/// Exclusive lock over backup operations, shared by every isolate and
/// process of the app (the foreground app and the OS background task).
///
/// The lock is the existence of [file], created with `O_CREAT | O_EXCL`
/// (`File.create(exclusive: true)`). POSIX record locks
/// (`RandomAccessFile.lock`) are not used: they are per process, so two
/// isolates of one process (Android's WorkManager engine runs in the app's
/// process) would both get them.
///
/// A holder refreshes the file's modification time every [heartbeat]; a file
/// older than [staleAfter] belongs to a holder that died (app killed) and is
/// taken over. Take-over renames the stale file to a unique name first, so
/// of two contenders only the one whose rename succeeds goes on.
class BackupRunLock {
  BackupRunLock(
    this.file, {
    this.staleAfter = const Duration(minutes: 5),
    this.heartbeat = const Duration(minutes: 1),
  });

  final File file;
  final Duration staleAfter;
  final Duration heartbeat;

  Timer? _beat;
  bool _held = false;

  bool get held => _held;

  /// Takes the lock if it is free (or stale); false when another holder has it.
  Future<bool> tryAcquire() async {
    if (_held) return true;
    if (await _create()) return _taken();
    if (!await _isStale()) return false;
    final aside = File('${file.path}.stale-${DateTime.now().microsecondsSinceEpoch}-${identityHashCode(this)}');
    try {
      await file.rename(aside.path);
    } on FileSystemException {
      return false; // Another contender took it over first.
    }
    await _deleteQuietly(aside);
    return await _create() && _taken();
  }

  Future<void> release() async {
    _beat?.cancel();
    _beat = null;
    if (!_held) return;
    _held = false;
    await _deleteQuietly(file);
  }

  bool _taken() {
    _held = true;
    _beat = Timer.periodic(heartbeat, (_) => unawaited(_touch()));
    return true;
  }

  Future<bool> _create() async {
    try {
      await file.parent.create(recursive: true);
      await file.create(exclusive: true);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<bool> _isStale() async {
    try {
      // Async on purpose: the sync variant would block the UI isolate.
      // ignore: avoid_slow_async_io
      return DateTime.now().difference(await file.lastModified()) > staleAfter;
    } on FileSystemException {
      return false; // Gone meanwhile: the next attempt can create it.
    }
  }

  Future<void> _touch() async {
    try {
      await file.setLastModified(DateTime.now());
    } on FileSystemException {
      // Best effort; a missed beat only risks an early take-over.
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
