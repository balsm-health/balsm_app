import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../tokens.dart';

/// The storage sheets' own chrome, because [showAppSheet] supplies only the
/// route: the grab handle, a glyph, the title and a close button
/// over a rule, then [children] scrolling. A [footer] stays in view under
/// them, so a long list never hides the way on.
class StorageSheetChrome extends StatelessWidget {
  const StorageSheetChrome({
    required this.s,
    required this.title,
    required this.children,
    super.key,
    this.icon = LucideIcons.hardDrive,
    this.footer,
    this.closeResult,
    this.isSteady = false,
  });
  final PatientAppState s;
  final String title;
  final IconData icon;
  final List<Widget> children;
  final Widget? footer;

  /// What the close button closes the sheet with. A sheet that must not be
  /// left just now (`PopScope`) is told of it.
  final Object? closeResult;

  /// As high as it may be, whatever is in it: what comes and goes further down
  /// then never moves what is above it.
  final bool isSteady;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
          child: Column(
            mainAxisSize: isSteady ? MainAxisSize.max : MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              const SheetGrab(),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 16, 12),
                child: Row(
                  children: [
                    Icon(icon, size: 19, color: ContrastPalette.of(context).textTertiary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RouteTitle(
                        child: Text(
                          title,
                          style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    RoundBtn(
                      icon: LucideIcons.x,
                      semanticLabel: s.strings.common.a11y_close,
                      ghost: true,
                      iconSize: 17,
                      onTap: () => Navigator.maybePop(context, closeResult),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.ink100),
              Flexible(
                fit: isSteady ? FlexFit.tight : FlexFit.loose,
                child: SingleChildScrollView(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    20,
                    0,
                    20,
                    footer == null ? sheetBottomInset(context, base: 32) : 16,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
              if (footer case final footer?) ...[
                const Divider(height: 1, color: AppColors.ink100),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(20, 12, 20, sheetBottomInset(context, base: 16)),
                  child: footer,
                ),
              ],
            ],
          ),
        ),
      );
}

/// A storage sheet's section eyebrow ("CLOUD ACCOUNTS").
class StorageEyebrow extends StatelessWidget {
  const StorageEyebrow({required this.s, required this.text, super.key});
  final PatientAppState s;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 18, 0, 10),
        child: Semantics(
          header: true,
          child: Text(
            s.rtl ? text : text.toUpperCase(),
            style: Typo.eyebrow(ContrastPalette.of(context).textTertiary, ar: s.rtl),
          ),
        ),
      );
}
