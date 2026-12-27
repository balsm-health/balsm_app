import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../tokens.dart';

/// Tap keypad (.keypad) used by the vitals quick-log flows.
///
/// Every key is a labelled button ("3", "Delete digit", "Decimal point"). The value
/// being typed lives in the screen's own display, which should announce it
/// (`Semantics(liveRegion: true, label: …, value: …)`).
class NumPad extends StatelessWidget {
  const NumPad({required this.onKey, required this.onBack, super.key, this.decimal = false, this.onDot});
  final ValueChanged<String> onKey;
  final VoidCallback onBack;
  final bool decimal;
  final VoidCallback? onDot;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).strings.common;
    // `.numpad { direction: ltr }` — 1-2-3 never mirrors, even in Arabic.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GridView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        // See home_screen's metric grid: a nested BoxScrollView with a null
        // `padding` inherits MediaQuery's vertical padding (the notch/home
        // indicator insets), which would push the keypad off-centre.
        padding: EdgeInsets.zero,
        // `.numpad-key { height: 52px }`, whatever the column width: a height
        // worked out from the screen width fell under 48 inside a card.
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisExtent: 52,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        children: [
          ...Iterable.generate(9, (i) => i + 1).map((d) => _Key(label: '$d', onTap: () => onKey('$d'))),
          if (decimal)
            _Key(label: '.', semanticLabel: c.a11y_decimal, onTap: onDot ?? () {})
          else
            const SizedBox.shrink(),
          _Key(label: '0', onTap: () => onKey('0')),
          _Key(icon: LucideIcons.delete, semanticLabel: c.a11y_delete_digit, del: true, onTap: onBack),
        ],
      ),
    );
  }
}

/// `.numpad-key` — borderless `ink50` tile that darkens to `ink100` and
/// scales to 0.97 while held, over `--dur-fast` ease-out. Honors reduced motion.
class _Key extends StatefulWidget {
  const _Key({required this.onTap, this.label, this.icon, this.semanticLabel, this.del = false});
  final String? label;
  final IconData? icon;

  /// Spoken in place of [label] / [icon]: "." and the delete glyph read as
  /// nothing useful on their own.
  final String? semanticLabel;
  final VoidCallback onTap;

  /// `.numpad-key.is-del` — the delete key sits back at `fg3`.
  final bool del;
  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final pressed = _down && !reduce;
    return Semantics(
      button: true,
      label: widget.semanticLabel ?? widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        child: AnimatedScale(
          scale: pressed ? 0.97 : 1.0,
          duration: Motion.fast,
          curve: Motion.easeOut,
          child: AnimatedContainer(
            duration: Motion.fast,
            curve: Motion.easeOut,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _down ? AppColors.ink100 : AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: widget.icon != null
                ? Icon(widget.icon, size: 22, color: widget.del ? palette.textTertiary : AppColors.textPrimary)
                : Text(
                    widget.label!,
                    style: Typo.num(
                      size: 22,
                      weight: FontWeight.w500,
                      color: widget.del ? palette.textTertiary : AppColors.textPrimary,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
