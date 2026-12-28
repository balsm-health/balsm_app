import 'dart:async';

extension AwakeTimeout<T> on Future<T> {
  /// Like [timeout], but only for time in which the app ran. While the phone
  /// sleeps nothing can answer, and a wait that spans it would seem to be over
  /// at the moment it wakes up. However late a [step] comes, it counts once.
  Future<T> awakeTimeout(Duration limit, {Duration step = const Duration(seconds: 5)}) {
    final done = Completer<T>();
    var ticks = 0;
    final ticker = Timer.periodic(step, (ticker) {
      // [Timer.tick] would count the steps that were slept through.
      ticks++;
      if (step * ticks < limit || done.isCompleted) return;
      ticker.cancel();
      done.completeError(TimeoutException(null, limit), StackTrace.current);
    });
    final ends = then(
      (value) => done.isCompleted ? null : done.complete(value),
      onError: (Object e, StackTrace trace) => done.isCompleted ? null : done.completeError(e, trace),
    );
    unawaited(ends.whenComplete(ticker.cancel));
    return done.future;
  }
}
