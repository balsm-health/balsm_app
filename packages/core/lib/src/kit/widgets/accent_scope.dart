import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Ambient accent — the Flutter analogue of the CSS custom property
/// `--app-accent`.
///
/// The kit is deliberately decoupled from `PatientAppState` (it takes `ar`
/// explicitly rather than reading a scope), but accent behaves like an
/// inherited cascade value in the design: `.row-head a`, spinners, progress
/// fills and the default button tint all resolve `var(--app-accent)` rather
/// than naming a hue. An [InheritedWidget] is the direct equivalent, so those
/// widgets follow the app accent without every call site threading it through.
///
/// Falls back to [Accent.blue] when no scope is present (bare kit usage/tests).
class AccentScope extends InheritedWidget {
  const AccentScope({required this.accent, required super.child, super.key});

  final Accent accent;

  static Accent of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccentScope>()?.accent ?? Accent.blue;

  @override
  bool updateShouldNotify(AccentScope oldWidget) => oldWidget.accent != accent;
}
