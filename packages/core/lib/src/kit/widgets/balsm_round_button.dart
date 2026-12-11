import 'package:material_ui/material_ui.dart';
import '../tokens.dart';
import 'min_tap_target.dart';

enum BalsmRoundButtonVariant { default_, ghost }

/// 44pt circular icon button porting prototype `.round-btn`.
/// Press animates scale → 0.97; ghost variant: transparent bg + no border.
class BalsmRoundButton extends StatefulWidget {
  const BalsmRoundButton({
    required this.icon,
    required this.onTap,
    super.key,
    this.variant = BalsmRoundButtonVariant.default_,
    this.size = 44,
    this.semanticLabel,
    this.enabled = true,
  });

  const BalsmRoundButton.ghost({
    required this.icon,
    required this.onTap,
    super.key,
    this.size = 44,
    this.semanticLabel,
    this.enabled = true,
  }) : variant = BalsmRoundButtonVariant.ghost;

  final Widget icon;
  final VoidCallback onTap;
  final BalsmRoundButtonVariant variant;
  final double size;

  /// What a screen reader announces. The control is a glyph in a circle, so
  /// pass one wherever the icon has no text beside it.
  final String? semanticLabel;

  /// False dims nothing but tells a screen reader the button does nothing
  /// right now (a calendar arrow at the end of the range). Taps are ignored.
  final bool enabled;

  @override
  State<BalsmRoundButton> createState() => _BalsmRoundButtonState();
}

class _BalsmRoundButtonState extends State<BalsmRoundButton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Motion.fast,
    );
    _scale = Tween<double>(begin: 1, end: 0.97).animate(
      CurvedAnimation(parent: _ctrl, curve: Motion.easeOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onDown(TapDownDetails _) {
    setState(() => _pressed = true);
    _ctrl.forward();
  }

  void _onUp(TapUpDetails _) {
    setState(() => _pressed = false);
    _ctrl.reverse();
    if (widget.enabled) widget.onTap();
  }

  void _onCancel() {
    setState(() => _pressed = false);
    _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final isGhost = widget.variant == BalsmRoundButtonVariant.ghost;
    // The circle keeps its drawn size inside a 48 target (CODING_STANDARDS §15).
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      onTap: widget.enabled ? widget.onTap : null,
      // With a label the glyph has nothing to add; without one, an icon that
      // carries its own `semanticLabel` still speaks.
      excludeSemantics: widget.semanticLabel != null,
      child: ScaleTransition(
        scale: _scale,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _onDown,
          onTapUp: _onUp,
          onTapCancel: _onCancel,
          child: MinTapTarget(
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: isGhost ? Colors.transparent : (_pressed ? AppColors.ink100 : AppColors.ink50),
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: isGhost ? null : ContrastPalette.of(context).boxBorder,
              ),
              child: widget.icon,
            ),
          ),
        ),
      ),
    );
  }
}
