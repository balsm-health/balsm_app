import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads once, again after each change, and also for a change that lands during the first read', () async {
    final changes = StreamController<void>.broadcast();
    addTearDown(changes.close);
    var stored = 0;
    Completer<void>? hold = Completer<void>();
    final release = hold;
    final seen = <int>[];
    final sub = liveRead(changes.stream, () async {
      final value = stored;
      final gate = hold;
      hold = null;
      await gate?.future;
      return value;
    }).listen(seen.add);
    await pumpEventQueue();

    stored = 1;
    changes.add(null);
    release.complete();
    await pumpEventQueue();
    expect(seen, [0, 1]);

    await sub.cancel();
    expect(changes.hasListener, isFalse);
  });

  test('a failed read reaches the listener as an error', () async {
    await expectLater(
      liveRead<int>(const Stream<void>.empty(), () async => throw StateError('x')),
      emitsError(isA<StateError>()),
    );
  });
}
