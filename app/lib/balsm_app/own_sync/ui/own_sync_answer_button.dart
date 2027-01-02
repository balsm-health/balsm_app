import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';

/// An answer that is read before it is picked, such as one of two versions of
/// an item: it looks like a secondary button and grows with its text, so
/// nothing two answers differ in is ever cut off.
class OwnSyncAnswerButton extends StatelessWidget {
  const OwnSyncAnswerButton({
    required this.s,
    required this.label,
    required this.onTap,
    super.key,
    this.isRunning = false,
  });

  final PatientAppState s;
  final String label;

  /// Null while an answer is being carried out.
  final VoidCallback? onTap;

  /// It is this one that is being carried out.
  final bool isRunning;

  static const double _minHeight = 52;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        child: Opacity(
          opacity: onTap != null || isRunning ? 1 : 0.4,
          child: Material(
            color: AppColors.white,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
              side: const BorderSide(color: AppColors.border),
            ),
            child: InkWell(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: _minHeight),
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 12),
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: Typo.bodySm(ar: s.rtl).copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                          height: 1.5,
                        ),
                      ),
                    ),
                    if (isRunning)
                      const Padding(
                        padding: EdgeInsetsDirectional.only(start: 12),
                        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
