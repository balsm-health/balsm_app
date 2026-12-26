import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Changed extends AppEvent {
  _Changed(this.eventName);
  @override
  final String eventName;
  @override
  Map<String, dynamic> toJson() => {};
}

void main() {
  late EventBus bus;
  late List<AppEvent> requests;

  BackupDebouncer start() {
    bus = EventBus();
    requests = [];
    bus.events.where((e) => e.eventName == 'backup_flush_requested').listen(requests.add);
    return BackupDebouncer(bus);
  }

  testWidgets('one request 15 minutes after the first of several changes, and none after it', (tester) async {
    final debouncer = start();
    bus.publish(_Changed('dose_taken'));
    await tester.pump(const Duration(minutes: 10));
    bus.publish(_Changed('vital_logged'));
    await tester.pump(const Duration(minutes: 4));
    expect(requests, isEmpty);
    await tester.pump(const Duration(minutes: 1));
    expect(requests, hasLength(1));
    // Its own request must not re-arm the timer.
    await tester.pump(const Duration(hours: 3));
    expect(requests, hasLength(1));
    debouncer.dispose();
  });

  testWidgets('a deletion requests at once', (tester) async {
    final debouncer = start();
    bus.publish(_Changed('deletion_requested'));
    await tester.pump();
    expect(requests, hasLength(1));
    debouncer.dispose();
  });

  testWidgets('going to the background requests only when a change is pending', (tester) async {
    final debouncer = start()..didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump();
    expect(requests, isEmpty);
    bus.publish(_Changed('vital_logged'));
    await tester.pump();
    debouncer.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump();
    expect(requests, hasLength(1));
    debouncer.dispose();
  });
}
