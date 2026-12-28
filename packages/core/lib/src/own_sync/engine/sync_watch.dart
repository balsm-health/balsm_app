import 'package:flutter/foundation.dart';

/// What a run is busy with, in the order it happens.
enum SyncStep { looking, reading, adding, sending, sendingFiles, fetchingFiles }

/// How far a step is. Counts only; safe to show and to log.
@immutable
class SyncProgress {
  const SyncProgress({required this.step, required this.done, required this.total});

  final SyncStep step;
  final int done;
  final int total;

  @override
  bool operator ==(Object other) =>
      other is SyncProgress && other.step == step && other.done == done && other.total == total;

  @override
  int get hashCode => Object.hash(step, done, total);

  @override
  String toString() => 'SyncProgress(${step.name}, $done/$total)';
}

/// The patient, or the app being closed, stopped the work. What was done
/// stays, and the next run carries on from there.
class SyncStoppedException implements Exception {
  const SyncStoppedException();
}

/// Lets a screen follow long work and stop it. The work is cut into small
/// parts, and between two of them the app draws, answers touches and uses
/// the database.
class SyncWatch {
  const SyncWatch({this.onProgress, this.onNews, this.isStopped = _never, this.isEnded = _never});

  final ValueChanged<SyncProgress>? onProgress;

  /// The cloud's changes are on the phone, before anything is sent.
  final VoidCallback? onNews;

  /// The patient said stop, or sync was switched off.
  final ValueGetter<bool> isStopped;

  /// Signed out, or the database is being replaced: not even what is left to
  /// do on the phone itself may go on.
  final ValueGetter<bool> isEnded;

  /// For work on the phone that sends nothing and has to be finished.
  SyncWatch get untilEnded => SyncWatch(onProgress: onProgress, onNews: onNews, isEnded: isEnded);

  /// The same, stopped as well when [isOff].
  SyncWatch stoppedToo(ValueGetter<bool> isOff) => SyncWatch(
        onProgress: onProgress,
        onNews: onNews,
        isStopped: () => isStopped() || isOff(),
        isEnded: isEnded,
      );

  static bool _never() => false;

  /// How many items are handled in one part.
  static const itemsAtOnce = 100;

  /// Between two parts. Throws [SyncStoppedException] when stopped.
  Future<void> pause() async {
    if (isStopped() || isEnded()) throw const SyncStoppedException();
    // An event of its own, not a microtask: the app gets its turn.
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> report(SyncStep step, int done, int total) {
    onProgress?.call(SyncProgress(step: step, done: done, total: total));
    return pause();
  }
}
