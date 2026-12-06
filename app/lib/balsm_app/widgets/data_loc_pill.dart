import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../screens/storage_sheet.dart' show showStorageSync;
import '../storage_target.dart';
import '../tokens.dart';
import 'storage_locations.dart';

/// Header pill naming where this screen's data is kept, tapped to see or change
/// it (`DataLocPill` in `storage.jsx`).
///
/// It reports what is true rather than what is configured: [syncTargetsFor]
/// returns the active backup target only while backup is on (the same for
/// every category, since the whole journal goes together), plus Balsm Cloud
/// for the care team while its mirror is on. Otherwise the device alone.
class DataLocPill extends StatelessWidget {
  const DataLocPill({required this.category, super.key});
  final DataCategory category;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.strings.storage;
    final targets = syncTargetsFor(category, s);
    final label = switch (targets.length) {
      0 => st.store_device,
      1 => targets.first.label(st),
      _ => st.store_places('${targets.length + 1}'),
    };

    return Semantics(
      identifier: 'storage.locPill',
      container: true,
      button: true,
      label: '${st.store_loc_label}: ${locSummary(st, targets)}',
      excludeSemantics: true,
      child: MinTapTarget(
        child: Pressable(
          onTap: () => showCategoryStorage(context, s, category),
          child: Container(
            height: 34,
            padding: const EdgeInsetsDirectional.only(start: 5, end: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: AppColors.border),
              color: AppColors.white,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LocIcons(targets: targets, size: 24),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One category's storage sheet (`storage.jsx` DataLocPill's modal), from
/// the pill or a row of "What syncs, and where".
void showCategoryStorage(BuildContext context, PatientAppState s, DataCategory category) => unawaited(
      showAppSheet<void>(
        context,
        name: 'data_location',
        textDirection: s.dir,
        builder: (_) => _WhereSheet(s: s, category: category),
      ),
    );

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
                    const Icon(LucideIcons.hardDrive, size: 19, color: AppColors.textTertiary),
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

/// Where a category — or its pill — is kept, read-only: backup moves the whole
/// journal together, so there is nothing to choose per category. "Open
/// storage" goes to where it is chosen.
class CategorySyncBody extends StatelessWidget {
  const CategorySyncBody({required this.s, required this.category, super.key});
  final PatientAppState s;
  final DataCategory category;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: s, builder: (context, _) => _body(context));

  Widget _body(BuildContext context) {
    final st = s.strings.storage;
    final ar = s.rtl;
    final targets = syncTargetsFor(category, s);
    final backup = s.backup.active ? storageTargetFor(s.backup.target) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.ink50, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: Icon(categoryIcon(category), size: 20, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category.label(st),
                    style: Typo.body(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 2),
                    child: Text(locSummary(st, targets), style: Typo.meta(ar: ar)),
                  ),
                ],
              ),
            ),
            LocIcons(targets: targets),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          backup == null ? st.store_cat_local : st.store_cat_backed(backup.label(st)),
          style: Typo.bodySm(ar: ar).copyWith(color: AppColors.textSecondary, height: 1.5),
        ),
        const SizedBox(height: 16),
        PButton(
          st.store_open_storage,
          variant: BtnVariant.secondary,
          accent: s.accent,
          ar: ar,
          block: true,
          onTap: () => showStorageSync(context),
        ),
      ],
    );
  }
}
