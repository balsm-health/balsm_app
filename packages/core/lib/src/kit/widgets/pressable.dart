import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Press-to-scale feedback wrapper. Matches `.btn:active { transform:
/// scale(0.98) }` with `transform var(--dur-fast) var(--ease-out)`.
/// Pass a smaller [scale] for FABs (0.93) / keypad (0.97).
///
/// The `GestureDetector` underneath gives a screen reader the tap but no role.
/// Set [button] to announce one; the text inside is read as its label. Pass
/// [semanticLabel] when the child has none (an icon) or says less than the
/// action, and [selected] / [toggled] / [checked] / [enabled] for state that
/// is otherwise only drawn. [excludeSemantics] stops the child being read on
/// top of [semanticLabel].
///
/// All of it is opt-in, and nothing is added when none is set: a caller that
/// already wraps this in its own `Semantics(button: true, …)` must leave these
/// unset, because two nodes that both claim the same flag (button, selected…)
/// do not merge — the label lands on one and the tap on the other.
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    super.key,
    this.onTap,
    this.onLongPress,
    this.scale = 0.98,
    this.behavior = HitTestBehavior.opaque,
    this.semanticLabel,
    this.button = false,
    this.enabled,
    this.selected,
    this.toggled,
    this.checked,
    this.excludeSemantics = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final HitTestBehavior behavior;

  /// What a screen reader says for the control, in place of (with
  /// [excludeSemantics]) or ahead of the child's own text.
  final String? semanticLabel;

  /// Whether a tappable `Pressable` reads as a button.
  final bool button;

  /// Announces enabled / dimmed. Null leaves the state unspoken.
  final bool? enabled;

  /// Selected state of a choice, tab or chip.
  final bool? selected;

  /// On/off state of a switch-like control.
  final bool? toggled;

  /// Checked state of a checkbox or radio.
  final bool? checked;
  final bool excludeSemantics;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  void _set(bool v) {
    if ((widget.onTap ?? widget.onLongPress) != null && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final target = (_down && !reduce) ? widget.scale : 1.0;
    final tappable = (widget.onTap ?? widget.onLongPress) != null;
    final gesture = GestureDetector(
      behavior: widget.behavior,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      child: AnimatedScale(
        scale: target,
        duration: Motion.fast,
        curve: Motion.easeOut,
        child: widget.child,
      ),
    );
    final annotated = widget.button ||
        widget.semanticLabel != null ||
        widget.enabled != null ||
        widget.selected != null ||
        widget.toggled != null ||
        widget.checked != null ||
        widget.excludeSemantics;
    if (!annotated) return gesture;
    return Semantics(
      button: tappable && widget.button,
      enabled: widget.enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      checked: widget.checked,
      label: widget.semanticLabel,
      excludeSemantics: widget.excludeSemantics,
      // Excluding the child also drops the GestureDetector's own actions, so
      // the node carries them itself.
      onTap: widget.excludeSemantics ? widget.onTap : null,
      onLongPress: widget.excludeSemantics ? widget.onLongPress : null,
      child: gesture,
    );
  }
}
