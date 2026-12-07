import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../screens/family/family_kit.dart' show showFamilyConfirmSheet;

/// Asks before the system back button leaves the app.
///
/// On Android, back on the last screen (nothing left to pop) closes the app
/// at once, which is easy to do by accident. Wrap the root screen in this and
/// that back opens "Exit Balsm?" first; **Exit** closes the app, **Cancel**
/// stays. Screens and sheets pushed above the root still pop normally, because
/// the guard only speaks for the route it sits on.
///
/// [stepBack] lets a screen of the root that sits "above" another one (records
/// above Home) take the back itself: return true when it handled it, and no
/// question is asked. Other platforms have no system back to guard.
class ExitConfirmScope extends StatelessWidget {
  const ExitConfirmScope({required this.child, super.key, this.stepBack});

  final Widget child;
  final bool Function()? stepBack;

  /// Android is the only platform whose back button leaves the app.
  static bool get _guarding => defaultTargetPlatform == TargetPlatform.android;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_guarding,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || OpenMenus.closeLast() || (stepBack?.call() ?? false)) return;
          unawaited(_confirmExit(context));
        },
        child: child,
      );

  Future<void> _confirmExit(BuildContext context) async {
    final c = AppScope.of(context).strings.common;
    final leave = await showFamilyConfirmSheet(
      context,
      name: 'exit_confirm',
      title: c.exit_t,
      body: c.exit_b,
      confirmLabel: c.exit_cta,
    );
    if (leave) await SystemNavigator.pop();
  }
}

/// Drop-down menus open on the root screen ([MenuAnchor]s). A menu is an
/// overlay, not a route, so Back did not close it: it reached
/// [ExitConfirmScope] and asked "Exit Balsm?" with the menu still open. A menu
/// [track]ed when it opens is closed by Back first, as a sheet would be.
abstract final class OpenMenus {
  static final _open = <MenuController>[];

  /// Call when [menu] opens.
  static void track(MenuController menu) => _open
    ..remove(menu)
    ..add(menu);

  /// Closes the menu opened last that is still open; whether there was one.
  static bool closeLast() {
    _open.removeWhere((m) => !m.isOpen);
    if (_open.isEmpty) return false;
    _open.removeLast().close();
    return true;
  }
}
