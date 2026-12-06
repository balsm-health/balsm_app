import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Press-to-scale feedback wrapper. Matches `.btn:active { transform:
/// scale(0.98) }` with `transform var(--dur-fast) var(--ease-out)`.
/// Pass a smaller [scale] for FABs (0.93) / keypad (0.97).
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    super.key,
    this.onTap,
    this.onLongPress,
    this.scale = 0.98,
    this.behavior = HitTestBehavior.opaque,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final HitTestBehavior behavior;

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
    return GestureDetector(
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
  }
}
