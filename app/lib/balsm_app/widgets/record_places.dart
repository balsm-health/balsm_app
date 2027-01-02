import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:records/records.dart';

import '../app_state.dart';
import '../kit.dart';
import '../own_sync/ui/own_sync_deletion.dart';
import '../storage_target.dart';
import '../tokens.dart';
import 'storage_locations.dart';

/// The places [record] is in now, as icons: this device, the clouds whose
/// backup has it, then those it is synced to (`records-mc.jsx`).
class RecordPlaces extends ConsumerWidget {
  const RecordPlaces({required this.record, super.key, this.size = 20});
  final RecordDocument record;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final clouds = {...ref.backupsOfRecord(s, record), ...ref.placesOfRecord(record)};
    final st = s.strings.storage;
    return Semantics(
      label: [StorageTarget.local, ...clouds].map((c) => c.label(st)).join(s.rtl ? '، ' : ', '),
      child: LocIcons(targets: clouds.toList(), size: size),
    );
  }
}

/// Where a record is kept, in a few words and its icons. Tapped, with
/// [onTap], it opens what can be done about it (`records-mc.jsx`
/// RecordDetail).
class RecordPlaceCard extends ConsumerWidget {
  const RecordPlaceCard({required this.record, super.key, this.onTap});
  final RecordDocument record;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final t = s.strings.own_sync;
    final hasBackup = ref.backupsOfRecord(s, record).isNotEmpty;
    final isSynced = ref.placesOfRecord(record).isNotEmpty;
    final isInCloud = hasBackup || isSynced;
    final word = switch ((hasBackup, isSynced)) {
      (true, true) => t.rec_both,
      (true, false) => t.rec_backed,
      (false, true) => t.rec_synced,
      (false, false) => s.strings.storage.loc_phone,
    };
    final card = Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: ContrastPalette.of(context).boxBorder,
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              isInCloud ? LucideIcons.cloud : LucideIcons.smartphone,
              size: 18,
              color: isInCloud ? AppColors.onSuccessBackground : ContrastPalette.of(context).textTertiary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  word,
                  style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                if (onTap != null) ...[
                  const SizedBox(height: 2),
                  Text(s.strings.storage.store_manage, style: Typo.metaOf(context, ar: s.rtl)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          RecordPlaces(record: record, size: 26),
          if (onTap != null) ...[const SizedBox(width: 12), Chevron(rtl: s.rtl)],
        ],
      ),
    );
    return MergeSemantics(
      child: Semantics(
        identifier: 'record.place',
        button: onTap != null,
        child: onTap == null ? card : Pressable(onTap: onTap, scale: 0.99, child: card),
      ),
    );
  }
}
