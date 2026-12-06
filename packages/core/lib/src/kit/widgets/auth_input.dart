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
    final style = mono
        ? Typo.num(size: FontSizes.subhead)
        : Typo.body().copyWith(fontSize: FontSizes.subhead, color: AppColors.textPrimary);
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
        prefixStyle: Typo.num(size: FontSizes.bodySm, weight: FontWeight.w700, color: AppColors.textTertiary),
        hintText: hint,
        hintStyle: (mono
            ? Typo.num(size: FontSizes.subhead, color: AppColors.textHint)
            : Typo.body().copyWith(fontSize: FontSizes.subhead, color: AppColors.textHint)),
        filled: true,
        fillColor: AppColors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: borderColor, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: accent.main, width: 1.5),
        ),
      ),
    );
    // Maestro selects on the platform accessibility identifier, which only
    // exists if a semantics node carries one; Patrol selects on the Key above.
    return id == null ? field : Semantics(identifier: id, child: field);
  }
}
