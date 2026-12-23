import 'dart:async';

/// [read] now, and again after every event on [changes] — what a watch query is.
///
/// Listens BEFORE the first read: a read is often several queries, so a write
/// can land in the middle of it and must still trigger another one.
Stream<T> liveRead<T>(Stream<void> changes, Future<T> Function() read) => Stream<T>.multi((emitter) {
      final triggers = StreamController<void>()..add(null);
      emitter.onCancel = changes.listen(triggers.add).cancel;
      unawaited(emitter.addStream(triggers.stream.asyncMap((_) => read())));
    });
