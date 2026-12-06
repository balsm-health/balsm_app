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

  testWidgets('one request an hour after the last change, and none after it', (tester) async {
    final debouncer = start();
    bus.publish(_Changed('vital_logged'));
    await tester.pump(const Duration(minutes: 30));
    bus.publish(_Changed('vital_logged'));
    await tester.pump(const Duration(minutes: 59));
    expect(requests, isEmpty);
    await tester.pump(const Duration(minutes: 1));
    expect(requests, hasLength(1));
    // Its own request must not re-arm the timer.
    await tester.pump(const Duration(hours: 3));
    expect(requests, hasLength(1));
    debouncer.dispose();
  });

  testWidgets('critical events request at once', (tester) async {
    final debouncer = start();
    bus.publish(_Changed('dose_taken'));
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
