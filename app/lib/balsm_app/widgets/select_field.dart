import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../tokens.dart';

/// Design-system `Select` — a bordered dropdown field with a trailing chevron.
///
/// Two sizes: the default (`dense: false`), used by forms such as
/// `med_plan_form.dart`'s frequency/duration pickers, and the small DS
/// `Select size sm` (`dense: true`; 32pt tall, 1px border), used by the body
/// map's layer picker. Generic over the option value so callers keep their
/// own `enum`/`String` value types instead of stringly keys.
///
/// Type parameter is `V` (not `T`) — this file's `T` design-token class would
/// otherwise be shadowed by a same-named generic parameter.
class SelectField<V> extends StatelessWidget {
  const SelectField({
    required this.value,
    required this.items,
    required this.onChanged,
    super.key,
    this.semanticsLabel,
    this.dense = false,
    this.enabled = true,
  });

  final V value;

  /// Options as `(value, label)` — label is already localized by the caller.
  final List<(V, String)> items;
  final ValueChanged<V> onChanged;

  /// Accessible name for the field (e.g. "Layer"). Pass null where a visible
  /// field label already names it (forms with a `_FieldLabel` above).
  final String? semanticsLabel;

  /// DS `Select size sm` (32pt, 1px border) vs. the default form size.
  final bool dense;

  /// Greyed, non-interactive state — e.g. the body map's layer picker once a
  /// region is selected. `false` leaves [onChanged] disconnected from the
  /// dropdown (no menu opens on tap) and dims fill/border/text/icon to the
  /// app's placeholder-disabled ink; the enabled appearance is unchanged.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      borderSide: BorderSide(color: palette.border, width: palette.outline(dense ? 1 : 1.5)),
    );
    final field = InputDecorator(
      decoration: InputDecoration(
        isDense: dense,
        filled: true,
        fillColor: enabled ? AppColors.white : AppColors.surfaceMuted,
        contentPadding: dense
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 12),
        border: border,
        enabledBorder: border,
        disabledBorder: border,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<V>(
          value: value,
          isExpanded: true,
          // Rows as tall as their text (48 at the least), so a choice at large
          // system text wraps instead of being clipped to one 48px line.
          itemHeight: null,
          icon: Icon(LucideIcons.chevronDown, size: 15, color: enabled ? palette.textTertiary : palette.textHint),
          style: Typo.body(ar: s.rtl).copyWith(color: enabled ? AppColors.textPrimary : palette.textHint),
          items: [
            ...items.map((e) {
              final (v, label) = e;
              return DropdownMenuItem(value: v, child: Text(label));
            }),
          ],
          onChanged: enabled
              ? (v) {
                  if (v != null) onChanged(v);
                }
              : null,
        ),
      ),
    );
    final label = semanticsLabel;
    // `explicitChildNodes` keeps the dropdown's own button/value semantics as
    // a separate descendant node instead of merging its text into [label] —
    // without it, a screen reader hears "Layer\nSkin" as one run-on label.
    // Disabled is always wrapped (even with no [label]) so the semantics
    // tree carries the disabled flag the dropdown's own node would otherwise
    // report on its own.
    if (!enabled) {
      return Semantics(label: label, enabled: false, container: true, explicitChildNodes: true, child: field);
    }
    return label == null ? field : Semantics(label: label, container: true, explicitChildNodes: true, child: field);
  }
}
