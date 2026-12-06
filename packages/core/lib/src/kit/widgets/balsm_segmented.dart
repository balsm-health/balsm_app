import 'package:material_ui/material_ui.dart';
import '../tokens.dart';

/// Segmented control porting prototype `.segmented`.
/// Generic over T option type.
/// Active slot: white bg + shadow-xs; inactive: transparent.
class BalsmSegmented<T> extends StatelessWidget {
  const BalsmSegmented({
    required this.options,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<T> options;
  final String Function(T) labelOf;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    return Container(
      // 2 + 3: the 3 belongs to each option's hit area, so the 42-tall slot
      // stays as drawn while its target reaches 48 (CODING_STANDARDS §15).
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: ContrastPalette.of(context).boxBorder,
      ),
      child: Row(
        children: options.map((opt) {
          final isActive = opt == selected;
          return Expanded(
            child: Semantics(
              container: true,
              button: true,
              selected: isActive,
              inMutuallyExclusiveGroup: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(opt),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: AnimatedContainer(
                    duration: Motion.base,
                    curve: Motion.easeOut,
                    height: 42,
                    decoration: BoxDecoration(
                      color: isActive ? AppColors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadii.segment),
                      boxShadow: isActive ? AppShadows.xs : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      labelOf(opt),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: FontSizes.bodySm,
                        color: isActive ? AppColors.textPrimary : palette.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
