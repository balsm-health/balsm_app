import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/events/app_event.dart';
import '../event_bus/event_bus.dart';

final backupDebouncerProvider = Provider<BackupDebouncer>((ref) {
  final bus = ref.watch(eventBusProvider);
  final debouncer = BackupDebouncer(bus);
  ref.onDispose(debouncer.dispose);
  return debouncer;
});

/// Publishes `backup_flush_requested` (consumed by `BackupService`) about an
/// hour after the last data change, at once for critical events, and when the
/// app goes to the background with a change not yet flushed.
class BackupDebouncer with WidgetsBindingObserver {
  BackupDebouncer(this._bus) {
    WidgetsBinding.instance.addObserver(this);
    _sub = _bus.events.listen(_onEvent);
  }

  final EventBus _bus;
  StreamSubscription<AppEvent>? _sub;
  Timer? _debounce;

  /// A change happened since the last flush request.
  bool _pending = false;

  static const _window = Duration(hours: 1);
  static const _flushEvent = 'backup_flush_requested';
  static const _criticalEvents = {'dose_taken', 'medication_added', 'deletion_requested'};

  void _onEvent(AppEvent event) {
    // Our own request is not a data change; counting it re-armed the timer
    // and requested a backup every hour forever.
    if (event.eventName == _flushEvent) return;
    _pending = true;
    if (_criticalEvents.contains(event.eventName)) {
      _flush();
    } else {
      _debounce?.cancel();
      _debounce = Timer(_window, _flush);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _pending) _flush();
  }

  void _flush() {
    _debounce?.cancel();
    _pending = false;
    _bus.publish(_BackupFlushRequested());
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    unawaited(_sub?.cancel());
  }
}

class _BackupFlushRequested extends AppEvent {
  @override
  String get eventName => BackupDebouncer._flushEvent;
  @override
  Map<String, dynamic> toJson() => {};
}
