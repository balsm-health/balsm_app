import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../screens/storage_sheet.dart';
import '../storage_target.dart';
import '../tokens.dart';

/// Header pill naming where this screen's data is kept, tapped to see or change
/// it (`DataLocPill` in `storage.jsx`).
///
/// It reports what is true rather than what is configured: [syncTargetsFor]
/// returns only destinations that can actually hold a copy. Today that is the
/// device alone, except for the care team while its Balsm Cloud mirror is on.
/// See `storage_sheet.dart` for the gate.
class DataLocPill extends StatelessWidget {
  const DataLocPill({required this.category, super.key});
  final DataCategory category;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final st = s.strings.storage;
    final targets = syncTargetsFor(category, s);
    final label = switch (targets.length) {
      0 => st.store_device,
      1 => targets.first.label(st),
      _ => st.store_places('${targets.length + 1}'),
    };

    // `container:` keeps it a node of its own, the pill's size: without it the
    // button merged into the header row and covered the title and Back,
    // read before both.
    return Semantics(
      container: true,
      button: true,
      label: '${st.store_loc_label}: ${locSummary(st, targets)}',
      // The excluded Pressable's tap goes with it; the node carries its own.
      onTap: () => showAppSheet<void>(
        context,
        name: 'data_location',
        textDirection: s.dir,
        builder: (_) => _WhereSheet(s: s, category: category),
      ),
      excludeSemantics: true,
      child: MinTapTarget(
        child: Pressable(
          onTap: () => showAppSheet<void>(
            context,
            name: 'data_location',
            textDirection: s.dir,
            builder: (_) => _WhereSheet(s: s, category: category),
          ),
          child: Container(
            // 34 tall as designed; taller when large system text needs it.
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsetsDirectional.fromSTEB(5, 3, 10, 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: ContrastPalette.of(context).boxBorder,
              color: AppColors.white,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LocIcons(targets: targets, size: 24),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: palette.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The pill's sheet: one category's storage, with its own chrome because
/// [showAppSheet] supplies only the route.
class _WhereSheet extends StatelessWidget {
  const _WhereSheet({required this.s, required this.category});
  final PatientAppState s;
  final DataCategory category;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              const SheetGrab(),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 16, 12),
                child: Row(
                  children: [
                    Icon(LucideIcons.hardDrive, size: 19, color: ContrastPalette.of(context).textTertiary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        s.strings.storage.store_where,
                        style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    RoundBtn(
                      icon: LucideIcons.x,
                      semanticLabel: s.strings.common.a11y_close,
                      ghost: true,
                      iconSize: 17,
                      onTap: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.ink100),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, sheetBottomInset(context, base: 32)),
                  child: CategorySyncBody(s: s, category: category),
                ),
              ),
            ],
          ),
        ),
      );
}
