import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/western_digits.dart';
import '../localization/core_messages.dart';
import 'a11y/screen_reader.dart';
import 'tokens.dart';
import 'widgets/balsm_field.dart';

class BalsmButton extends StatelessWidget {
  const BalsmButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.variant = BalsmButtonVariant.primary,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final BalsmButtonVariant variant;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isPrimary = variant == BalsmButtonVariant.primary;
    final isDanger = variant == BalsmButtonVariant.danger;

    // hueBlue600, not hueBlue: neither white (3.7:1) nor ink900 (4.497:1)
    // clears 4.5:1 on hueBlue; white on hueBlue600 is 5.3:1.
    final bg = isPrimary
        ? AppColors.hueBlue600
        : isDanger
            ? AppColors.danger
            : Colors.transparent;
    // Measured against the fill, as PButton does, rather than assumed.
    final fg = (isPrimary || isDanger) ? ColorContrast.onFill(bg) : AppColors.hueBlue600;

    // 56 is a floor, not a fixed height: with large system text a long label
    // wraps onto a second line instead of overflowing (CODING_STANDARDS §15).
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 56),
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.lg)),
          side: isPrimary || isDanger ? BorderSide.none : const BorderSide(color: AppColors.hueBlue),
        ),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: FontSizes.body, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

enum BalsmButtonVariant { primary, secondary, danger }

class BalsmTextField extends StatelessWidget {
  const BalsmTextField({
    required this.label,
    super.key,
    this.controller,
    this.hint,
    this.errorText,
    this.keyboardType,
    this.onChanged,
    this.obscureText = false,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? errorText;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final bool obscureText;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Spoken as the text field's own name (below), not as a second node.
        ExcludeSemantics(
          child: Text(
            label,
            style: const TextStyle(fontSize: FontSizes.bodySm, fontWeight: FontWeight.w600, color: AppColors.ink700),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: TextFormField(
            controller: controller,
            keyboardType: keyboardType,
            onChanged: switch (onChanged) { final onChanged? => (v) => onChanged(toWesternDigits(v)), _ => null },
            obscureText: obscureText,
            inputFormatters: inputFormatters,
            decoration: InputDecoration(
              hintText: hint,
              errorText: errorText,
            ),
          ),
        ),
      ],
    );
  }
}

class BalsmCountryPicker extends StatelessWidget {
  const BalsmCountryPicker({
    required this.countries,
    required this.selected,
    required this.onSelected,
    super.key,
    this.searchHint = 'Search countries',
  });

  final List<({String code, String name})> countries;
  final String? selected;
  final ValueChanged<String> onSelected;
  final String searchHint;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final selectedCountry = selected != null
        ? countries.firstWhere((c) => c.code == selected, orElse: () => (code: '', name: 'Select country'))
        : null;

    // One button that speaks the chosen country (or the prompt).
    return Semantics(
      button: true,
      container: true,
      child: InkWell(
        onTap: () => _showPicker(context),
        borderRadius: BorderRadius.circular(AppRadii.control),
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: palette.boxBorder,
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selectedCountry?.name ?? 'Select country',
                  style: TextStyle(
                    color: selected == null ? palette.textHint : AppColors.ink900,
                    fontSize: FontSizes.bodyLg,
                  ),
                ),
              ),
              Icon(Icons.keyboard_arrow_down, color: palette.textTertiary),
            ],
          ),
        ),
      ),
    );
  }

  void _showPicker(BuildContext context) {
    showModalBottomSheet<void>(
      routeSettings: const RouteSettings(name: 'country_picker'),
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (ctx) => _CountryPickerSheet(
        countries: countries,
        searchHint: searchHint,
        onSelected: (code) {
          Navigator.pop(ctx);
          onSelected(code);
        },
      ),
    );
  }
}

class _CountryPickerSheet extends StatefulWidget {
  const _CountryPickerSheet({
    required this.countries,
    required this.searchHint,
    required this.onSelected,
  });

  final List<({String code, String name})> countries;
  final String searchHint;
  final ValueChanged<String> onSelected;

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.countries.where((c) => c.name.toLowerCase().contains(_query.toLowerCase())).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, ctrl) => Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
            child: Semantics(
              label: widget.searchHint,
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search, size: 20),
                ).withUnspokenHint(widget.searchHint),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: ctrl,
              itemCount: filtered.length,
              itemBuilder: (_, i) => ListTile(
                title: Text(filtered[i].name),
                onTap: () => widget.onSelected(filtered[i].code),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BalsmLoadingIndicator extends StatelessWidget {
  const BalsmLoadingIndicator({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: SizedBox(
          width: size,
          height: size,
          // A spinner is silent to a screen reader without a label.
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.hueBlue,
            semanticsLabel: coreMessagesOf(context).common.loading,
          ),
        ),
      );
}

class BalsmErrorBanner extends StatelessWidget {
  const BalsmErrorBanner({required this.message, super.key, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  // Announced as it appears (a live region on Android, an announcement on
  // iOS), read as one node; the red and the icon are not the only signal —
  // the message is the content.
  Widget build(BuildContext context) => LiveMessage(
        message: message,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.danger.withAlpha(20),
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: AppColors.danger.withAlpha(60)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(message, style: const TextStyle(color: AppColors.danger, fontSize: FontSizes.description)),
              ),
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  child: Text(coreMessagesOf(context).common.retry, style: const TextStyle(color: AppColors.danger)),
                ),
            ],
          ),
        ),
      );
}
