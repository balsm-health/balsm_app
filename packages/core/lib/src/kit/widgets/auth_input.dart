import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// A text field in the sign-in style (white fill, 1.5 px border, accent focus).
class AuthInput extends StatelessWidget {
  const AuthInput({
    required this.controller,
    required this.hint,
    required this.accent,
    super.key,
    this.id,
    this.semanticsLabel,
    this.keyboard,
    this.mono = false,
    this.forceLtr = false,
    this.obscure = false,
    this.prefix,
    this.prefixIcon,
    this.suffixIcon,
    this.onChanged,
    this.autofillHints,
    this.inputFormatters,
    this.borderColor = AppColors.border,
  });
  final TextEditingController controller;
  final String hint;

  /// Stable test selector. Set it and the field becomes addressable by both
  /// drivers: Patrol matches the Flutter [Key], Maestro matches the platform
  /// accessibility identifier the semantics node exposes. Label text is not a
  /// usable selector — it is translated, so an Arabic run would miss it.
  final String? id;

  /// The visible label drawn above the field ("Email address"), given to the
  /// text field's own semantics node so a screen reader says "Email address,
  /// edit box" — and still names the field once the hint is gone. The caller
  /// excludes its visible label from semantics so it is not read twice.
  /// Null only for a field with no visible label, where [hint] is its name.
  final String? semanticsLabel;
  final TextInputType? keyboard;
  final bool mono;
  final bool forceLtr;
  final bool obscure;
  final String? prefix;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final Accent accent;
  final ValueChanged<String>? onChanged;

  /// Tells the OS what this field holds, so the platform password manager can
  /// fill it and offer to save it. Null for fields that are not credentials —
  /// an OTP code or a display name must never be offered to a keychain.
  final List<String>? autofillHints;

  /// Input restrictions, such as digits only for a six-digit code.
  final List<TextInputFormatter>? inputFormatters;

  /// The resting border. The sign-in fields use the light [AppColors.border];
  /// a `.b-input` (the backup and restore forms) uses the control border,
  /// [AppColors.ink500].
  final Color borderColor;
  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final style = mono
        ? Typo.num(size: FontSizes.subhead)
        : Typo.body().copyWith(fontSize: FontSizes.subhead, color: AppColors.textPrimary);
    // Under enlarged system text a hint of several words wraps; one without a
    // space (an example e-mail) would break in the middle of the word, so it
    // shrinks to the line instead.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1;
    final shrink = large && !hint.contains(' ');
    final hintStyle = mono
        ? Typo.num(size: FontSizes.subhead, color: palette.textHint)
        : Typo.body().copyWith(fontSize: FontSizes.subhead, color: palette.textHint);
    final field = TextField(
      key: switch (id) { final id? => Key(id), _ => null },
      controller: controller,
      keyboardType: keyboard,
      onChanged: onChanged,
      obscureText: obscure,
      autofillHints: autofillHints,
      inputFormatters: inputFormatters,
      textDirection: forceLtr ? TextDirection.ltr : null,
      style: style,
      decoration: InputDecoration(
        isDense: true,
        prefixText: prefix,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        prefixStyle: Typo.num(size: FontSizes.bodySm, weight: FontWeight.w700, color: palette.textTertiary),
        hintText: shrink ? null : hint,
        hint: shrink
            ? FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(hint, maxLines: 1, style: hintStyle),
              )
            : null,
        hintMaxLines: large ? 4 : null,
        hintStyle: hintStyle,
        filled: true,
        fillColor: AppColors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          // Increase Contrast: the light border takes the palette's darker
          // step, a control border its darker ink, both at the heavier width.
          borderSide: BorderSide(
            color: borderColor == AppColors.border ? palette.border : palette.ink(borderColor),
            width: palette.outline(1.5),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: palette.accent(accent).main, width: palette.outline(1.5, focused: true)),
        ),
      ),
    );
    // Both merge into the text field's own node (the TextField is not a
    // boundary of its own): Maestro selects on the platform accessibility
    // identifier, Patrol on the Key above, and the label names the field.
    if (id == null && semanticsLabel == null) return field;
    return Semantics(identifier: id, label: semanticsLabel, child: field);
  }
}
