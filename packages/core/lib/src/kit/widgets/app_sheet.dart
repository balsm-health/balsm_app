import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../localization/core_messages.dart';
import '../tokens.dart';
import 'accent_scope.dart';

/// Sheet width at medium and up: `.app-sheet` (Modal md, 460) or
/// `.app-sheet--lg` (Modal lg, 640) for the forms that need the room —
/// quick log, add record, add prescription.
enum SheetSize { md, lg }

/// How the enclosing app sheet is presented. A compact window gets the bottom
/// sheet; medium and up get a centred dialog, where the design hides the drag
/// pill (`.app-sheet .sheet-grab { display: none }`). Bodies never branch on
/// this themselves — [SheetGrab] reads it.
class SheetPresentation extends InheritedWidget {
  const SheetPresentation({required this.dialog, required super.child, super.key});

  final bool dialog;

  static bool isDialog(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SheetPresentation>()?.dialog ?? false;

  @override
  bool updateShouldNotify(SheetPresentation oldWidget) => oldWidget.dialog != dialog;
}

/// `.sheet-grab` — the 38×4 drag pill at the top of a bottom sheet. Draws
/// nothing when the sheet is a dialog, so no body has to know which one it is.
class SheetGrab extends StatelessWidget {
  const SheetGrab({super.key});

  @override
  Widget build(BuildContext context) {
    if (SheetPresentation.isDialog(context)) return const SizedBox.shrink();
    // Centred and sized by itself, so a parent that stretches its children
    // (`CrossAxisAlignment.stretch`) can't widen it into a full-width bar.
    return Center(
      heightFactor: 1,
      child: Container(
        width: 38,
        height: 4,
        decoration: BoxDecoration(color: AppColors.ink200, borderRadius: BorderRadius.circular(AppRadii.pill)),
      ),
    );
  }
}

/// `.app-sheet` — the design's one overlay primitive, in both placements.
///
/// Compact (< 600): a bottom sheet capped at 520 wide, as every sheet was
/// already shown. Medium and up (`@container app (min-width: 600px)`): a
/// centred dialog `min(460px, 100% − 48px)` wide — 640 for [SheetSize.lg] —
/// at most `100% − 48px` tall, radius-xl on every corner, the same scrim. The
/// window class comes from the window rather than a container because a sheet
/// always overlays the whole app body.
///
/// [builder] gets the route's own context, so `Navigator.pop` inside the body
/// closes either presentation.
Future<R?> showAppSheet<R>(
  BuildContext context, {
  required String name,
  required WidgetBuilder builder,
  SheetSize size = SheetSize.md,
  Color barrierColor = AppColors.scrim,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
  TextDirection? textDirection,
  Accent? accent,
}) {
  final dir = textDirection ?? Directionality.maybeOf(context) ?? TextDirection.ltr;
  // The route sits on the navigator, above the caller's [AccentScope]; carry
  // the caller's accent over, as its direction is, so the sheet's buttons,
  // checkboxes and icons follow `--app-accent` instead of the kit's blue.
  // [accent] is for a caller that has no scope above it.
  final sheetAccent = accent ?? context.getInheritedWidgetOfExactType<AccentScope>()?.accent;
  // What a screen reader says on the scrim, which closes the sheet: Flutter's
  // default is the untranslated word "Scrim".
  final barrierLabel = coreMessagesOf(context).sheet_scrim;
  final dialog = MediaQuery.sizeOf(context).width >= BalsmWindow.mediumMin;
  Widget present(Widget child) {
    final body = Directionality(
      textDirection: dir,
      child: SheetPresentation(dialog: dialog, child: child),
    );
    return sheetAccent == null ? body : AccentScope(accent: sheetAccent, child: body);
  }

  // The screen name product analytics logs (AnalyticsRouteObserver).
  final settings = RouteSettings(name: name);
  if (!dialog) {
    return showModalBottomSheet<R>(
      context: context,
      routeSettings: settings,
      useRootNavigator: useRootNavigator,
      isScrollControlled: true,
      // A sheet as tall as the screen (very large text) stops under the status
      // bar instead of running its title into the clock.
      useSafeArea: true,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: Colors.transparent,
      barrierColor: barrierColor,
      barrierLabel: barrierLabel,
      builder: (ctx) {
        // The app draws edge to edge under a transparent navigation bar
        // (main_balsm.dart). A sheet's own body stops above the bar — its
        // content had scrolled under the ‹ ○ ||| buttons, burying the bottom
        // button — and the strip under the buttons is filled with the sheet's
        // white so it still reads as one surface to the screen edge.
        final navBar = MediaQuery.paddingOf(ctx).bottom;
        return present(
          Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: MediaQuery.removePadding(context: ctx, removeBottom: true, child: Builder(builder: builder)),
                  ),
                  if (navBar > 0) Container(height: navBar, color: AppColors.white),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
  final maxWidth = size == SheetSize.lg ? BalsmWindow.modalMaxWLg : BalsmWindow.modalMaxWMd;
  return showDialog<R>(
    context: context,
    routeSettings: settings,
    useRootNavigator: useRootNavigator,
    barrierDismissible: isDismissible,
    barrierColor: barrierColor,
    barrierLabel: barrierLabel,
    builder: (ctx) {
      final window = MediaQuery.sizeOf(ctx);
      return present(
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.min(maxWidth, window.width - 48),
              maxHeight: window.height - 48,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.xl),
              // The bottom-sheet route supplies a Material; the dialog route
              // does not, and Text without one loses its default style.
              child: Material(color: Colors.transparent, child: Builder(builder: builder)),
            ),
          ),
        ),
      );
    },
  );
}
