import 'analytics_logger.dart';

/// Fan-out [AnalyticsLogger]: forwards every call to each backend in
/// [providers], in order. Lets the app run several telemetry providers at once
/// — e.g. Sentry always, plus a console sink added only in debug builds.
class MultiAnalyticsLogger implements AnalyticsLogger {
  const MultiAnalyticsLogger(this.providers);

  final List<AnalyticsLogger> providers;

  @override
  void logEvent(String name, {Map<String, Object?>? props, bool key = false}) {
    void send(AnalyticsLogger p) => p.logEvent(name, props: props, key: key);
    providers.forEach(send);
  }

  @override
  void log(String message, {LogLevel level = LogLevel.info, Map<String, Object?>? props}) {
    void send(AnalyticsLogger p) => p.log(message, level: level, props: props);
    providers.forEach(send);
  }

  @override
  void logError(
    Object error, {
    StackTrace? stackTrace,
    String? message,
    Map<String, Object?>? context,
    bool fatal = false,
  }) {
    void send(AnalyticsLogger p) =>
        p.logError(error, stackTrace: stackTrace, message: message, context: context, fatal: fatal);
    providers.forEach(send);
  }

  @override
  void setUser(String? id) {
    void send(AnalyticsLogger p) => p.setUser(id);
    providers.forEach(send);
  }

  @override
  Future<void> flush() async {
    await Future.forEach(providers, (p) => p.flush());
  }
}
