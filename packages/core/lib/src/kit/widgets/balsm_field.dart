import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../a11y/screen_reader.dart';
import '../tokens.dart';

enum BalsmFieldVariant { text, email, numeric, date, dropdown }

/// Input field porting prototype `.field` (label above, 56pt height, error state).
class BalsmField extends StatefulWidget {
  const BalsmField({
    required this.label,
    super.key,
    this.hint,
    this.controller,
    this.errorText,
    this.helperText,
    this.variant = BalsmFieldVariant.text,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
  });

  const BalsmField.email({
    required this.label,
    super.key,
    this.hint,
    this.controller,
    this.errorText,
    this.helperText,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.autofocus = false,
  })  : variant = BalsmFieldVariant.email,
        maxLines = 1;

  const BalsmField.numeric({
    required this.label,
    super.key,
    this.hint,
    this.controller,
    this.errorText,
    this.helperText,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.autofocus = false,
  })  : variant = BalsmFieldVariant.numeric,
        maxLines = 1;

  final String label;
  final String? hint;
  final TextEditingController? controller;
  final String? errorText;
  final String? helperText;
  final BalsmFieldVariant variant;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool autofocus;
  final int maxLines;

  @override
  State<BalsmField> createState() => _BalsmFieldState();
}

class _BalsmFieldState extends State<BalsmField> {
  bool _focused = false;

  TextInputType get _keyboardType {
    switch (widget.variant) {
      case BalsmFieldVariant.email:
        return TextInputType.emailAddress;
      case BalsmFieldVariant.numeric:
        return TextInputType.number;
      case BalsmFieldVariant.date:
        return TextInputType.datetime;
      case BalsmFieldVariant.text:
      case BalsmFieldVariant.dropdown:
        return TextInputType.text;
    }
  }

  List<TextInputFormatter>? get _formatters {
    if (widget.variant == BalsmFieldVariant.numeric) {
      return [
        FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩]')), // Arabic + Latin
      ];
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null;
    final palette = ContrastPalette.of(context);
    final borderColor = hasError ? AppColors.danger : (_focused ? palette.borderFocus : palette.border);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The label is spoken as the text field's own name (below), so the
        // drawn line is not a second node read before it.
        ExcludeSemantics(
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: FontSizes.bodySm,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Focus(
          onFocusChange: (f) => setState(() => _focused = f),
          child: AnimatedContainer(
            duration: Motion.base,
            curve: Motion.easeOut,
            height: widget.maxLines == 1 ? 56 : null,
            decoration: BoxDecoration(
              color: widget.enabled ? AppColors.white : AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: borderColor, width: palette.outline(1.5, focused: _focused || hasError)),
              boxShadow: _focused
                  ? [
                      BoxShadow(
                        color: (hasError ? AppColors.danger : AppColors.hueBlue).withValues(alpha: 0.16),
                        spreadRadius: 4,
                      ),
                    ]
                  : null,
            ),
            // Merges into the text field's node: "Name, edit box", kept after
            // typing, where a hint alone would vanish.
            child: Semantics(
              label: widget.label,
              child: TextField(
                controller: widget.controller,
                keyboardType: _keyboardType,
                inputFormatters: _formatters,
                maxLines: widget.maxLines,
                enabled: widget.enabled,
                autofocus: widget.autofocus,
                style: const TextStyle(
                  fontSize: FontSizes.subhead,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  hintStyle: TextStyle(color: palette.textHint),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
              ),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          // Spoken as it appears, once, not only drawn in red.
          LiveMessage(
            message: widget.errorText!,
            child: Text(
              widget.errorText!,
              style: const TextStyle(fontSize: FontSizes.meta, color: AppColors.danger),
            ),
          ),
        ] else if (widget.helperText case final helperText?) ...[
          const SizedBox(height: 6),
          Text(
            helperText,
            style: TextStyle(fontSize: FontSizes.meta, color: palette.textTertiary),
          ),
        ],
      ],
    );
  }
}

/// For a text field whose name is its own hint (a search box, "Medication
/// name" with no label above). The caller names the field with
/// `Semantics(label: <the hint>)`, so the name survives typing, and draws the
/// hint with this instead of `hintText`, or an empty field would read it twice.
extension UnspokenHint on InputDecoration {
  /// [text] drawn as the hint (in [hintStyle], else the placeholder ink of
  /// the current [ContrastPalette]), left out of the spoken name. The
  /// decoration has no `hintText` of its own.
  InputDecoration withUnspokenHint(String text) => copyWith(
        hint: ExcludeSemantics(
          child: Builder(
            builder: (context) => Text(
              text,
              style: hintStyle ?? TextStyle(color: ContrastPalette.of(context).textHint),
              textDirection: hintTextDirection,
              maxLines: hintMaxLines,
              overflow: hintMaxLines == null ? null : TextOverflow.ellipsis,
            ),
          ),
        ),
      );
}
