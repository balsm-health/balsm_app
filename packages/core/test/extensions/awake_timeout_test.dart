import 'dart:async';
import 'dart:io';

import 'package:core/src/extensions/awake_timeout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const limit = Duration(minutes: 1);

  test('gives the answer that came in time', () async {
    expect(await Future.value(7).awakeTimeout(limit), 7);
  });

  test('gives the error that came in time', () {
    expect(Future<int>.error(const FormatException()).awakeTimeout(limit), throwsFormatException);
  });

  testWidgets('ends when no answer comes for that long', (tester) async {
    final ends = expectLater(Completer<int>().future.awakeTimeout(limit), throwsA(isA<TimeoutException>()));
    await tester.pump(limit);
    await ends;
  });

  test('goes on when the phone slept through most of it', () async {
    final answer = Completer<int>();
    final waiting = answer.future.awakeTimeout(
      const Duration(milliseconds: 400),
      step: const Duration(milliseconds: 100),
    );
    // Nothing runs meanwhile.
    sleep(const Duration(milliseconds: 600));
    await Future<void>.delayed(Duration.zero);
    answer.complete(7);
    expect(await waiting, 7);
  });
}
