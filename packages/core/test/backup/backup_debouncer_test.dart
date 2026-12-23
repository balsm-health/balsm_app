import 'dart:ui';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Named extends AppEvent {
  _Named(this.eventName);
  @override
  final String eventName;
  @override
  Map<String, dynamic> toJson() => {};
}

void main() {
  late FakeEventBus bus;
  late ProviderContainer container;

  Iterable<AppEvent> flushes() => bus.published.where((e) => e.eventName == 'backup_flush_requested');

  Future<void> start(WidgetTester tester) async {
    bus = FakeEventBus();
    container = ProviderContainer(retry: noProviderRetry, overrides: [eventBusProvider.overrideWithValue(bus)]);
    addTearDown(container.dispose);
    container.read(backupDebouncerProvider);
  }

  Future<void> send(WidgetTester tester, String name) async {
    bus.publish(_Named(name));
    await tester.pump();
  }

  testWidgets('a critical event asks for a backup at once, and only once', (tester) async {
    await start(tester);
    await send(tester, 'dose_taken');
    expect(flushes(), hasLength(1));
    expect(flushes().single.toJson(), isEmpty);
    await tester.pump(const Duration(hours: 5));
    expect(flushes(), hasLength(1), reason: 'its own request must not schedule another');
  });

  testWidgets('other events are gathered into one request an hour after the last', (tester) async {
    await start(tester);
    await send(tester, 'profile_saved');
    await tester.pump(const Duration(minutes: 30));
    await send(tester, 'profile_saved');
    await tester.pump(const Duration(minutes: 59));
    expect(flushes(), isEmpty);
    await tester.pump(const Duration(minutes: 1));
    expect(flushes(), hasLength(1));
    await tester.pump(const Duration(hours: 5));
    expect(flushes(), hasLength(1));
  });

  testWidgets('pausing the app flushes; other lifecycle states do not', (tester) async {
    await start(tester);
    final debouncer = container.read(backupDebouncerProvider)..didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(flushes(), isEmpty);
    debouncer.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(flushes(), hasLength(1));
    await tester.pump();
  });

  testWidgets('after dispose nothing is scheduled', (tester) async {
    await start(tester);
    await send(tester, 'profile_saved');
    container.dispose();
    await tester.pump(const Duration(hours: 2));
    expect(flushes(), isEmpty);
  });
}
