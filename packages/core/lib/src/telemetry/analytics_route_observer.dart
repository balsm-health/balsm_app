import 'package:flutter/widgets.dart';

import 'analytics_logger.dart';

/// The event every screen change is logged as, with `route` (the screen's
/// name) and `action` (how it was reached).
const kScreenViewEvent = 'screen_view';

/// Logs one [kScreenViewEvent]. [screen] is a fixed, non-PHI name such as
/// `app/meds` or `family/growth`, never built from data.
void logScreenView(AnalyticsLogger analytics, String screen, {required String action}) {
  analytics.logEvent(kScreenViewEvent, props: {'route': screen, 'action': action});
}

/// Logs a [kScreenViewEvent] on every navigation. Attach to
/// `MaterialApp.navigatorObservers` (or `Navigator.observers`).
///
/// Only named routes are logged: a route's name is its `RouteSettings.name`,
/// which call sites set to a fixed screen name. The app's root route is always
/// `/`, because the shell swaps its screens inside it rather than pushing
/// them; `rootScreen` says which of them is showing, so returning to the root
/// logs that screen instead of `/`.
class AnalyticsRouteObserver extends NavigatorObserver {
  AnalyticsRouteObserver(this._analytics, {String Function()? rootScreen}) : _rootScreen = rootScreen;

  final AnalyticsLogger _analytics;
  final String Function()? _rootScreen;

  void _log(Route<dynamic>? route, String transition) {
    var name = route?.settings.name;
    final rootScreen = _rootScreen;
    if (name == Navigator.defaultRouteName && rootScreen != null) {
      name = rootScreen();
    }
    if (name == null) return;
    logScreenView(_analytics, name, action: transition);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _log(route, 'push');
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _log(previousRoute, 'pop');
    super.didPop(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _log(newRoute, 'replace');
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}
