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

  /// Accessible name for the field (e.g. "Layer"), read with the value as one
  /// button. Pass it even where a visible label sits above (and exclude that
  /// label from semantics): on its own the button reads only its value.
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
          // The open menu says which option is the current one; the closed
          // field shows the plain label (no "selected" on the field itself).
          // Each label keeps a menu item's 48px minimum, so the closed field
          // stays a full tap target with [itemHeight] null.
          selectedItemBuilder: (_) => [
            ...items.map(
              (e) => ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
                child: Align(alignment: AlignmentDirectional.centerStart, child: Text(e.$2)),
              ),
            ),
          ],
          items: [
            ...items.map((e) {
              final (v, label) = e;
              return DropdownMenuItem(
                value: v,
                child: Semantics(selected: v == value, child: Text(label)),
              );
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
    // One node: the field's name, its value and (when greyed) its disabled
    // state, read as one button ("Frequency, One time"). Read apart, the
    // button said only its value.
    return Semantics(
      container: true,
      child: MergeSemantics(
        child: Semantics(label: semanticsLabel, enabled: enabled ? null : false, child: field),
      ),
    );
  }
}
