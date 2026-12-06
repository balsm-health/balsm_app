import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../i18n/strings.i69n.dart';

/// "12.4 MB": KB under a megabyte, MB under a gigabyte, else GB, one decimal
/// (1024-based). Arabic gets Arabic-Indic digits and the Arabic decimal mark.
/// The strings are passed in, so it never reads the process locale.
String formatBytes(StorageStrings st, int bytes, {required bool ar}) {
  const kb = 1024;
  const mb = 1024 * kb;
  const gb = 1024 * mb;
  // Rounds first, so 1023.99 KB reads "1.0 MB", never "1024.0 KB".
  String one(num v) => localizeDigits(v.toStringAsFixed(1), ar: ar);
  bool under(int unit, int next) => double.parse((bytes / unit).toStringAsFixed(1)) < next / unit;
  if (under(kb, mb)) return st.usage_kb(one(bytes / kb));
  if (under(mb, gb)) return st.usage_mb(one(bytes / mb));
  return st.usage_gb(one(bytes / gb));
}

/// Western digits and '.' to Arabic-Indic digits and '٫' when [ar].
String localizeDigits(String s, {required bool ar}) {
  if (!ar) return s;
  const digits = '٠١٢٣٤٥٦٧٨٩';
  return s.split('').map((c) => c == '.' ? '٫' : (int.tryParse(c) == null ? c : digits[int.parse(c)])).join();
}

/// The last backup's size and the cloud account's quota; each null when it
/// has none or cannot be read.
class BackupFootprint {
  const BackupFootprint({this.bytes, this.quota});
  final int? bytes;
  final CloudQuota? quota;
}

/// The last backup's size and the cloud account's quota, read when the sheet
/// opens. Nothing is shown for a part that cannot be read.
final FutureProvider<BackupFootprint> backupFootprintProvider = FutureProvider.autoDispose((ref) async {
  final service = ref.read(backupServiceProvider);
  Future<T?> safe<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } on Object {
      return null;
    }
  }

  final bytes = await safe(service.lastBackupBytes);
  final quota = await safe(service.quota);
  return BackupFootprint(bytes: bytes, quota: quota);
});

/// What each kind of data takes up on this phone (design: `storage.jsx`
/// Breakdown), then the phone total and, when backup is on, the backup's size
/// and the cloud account's quota. Rows with nothing in them are left out,
/// largest first; each bar is relative to the phone total. Everything here is
/// measured, never a sample or a fixed allowance.
class StorageBreakdown extends ConsumerWidget {
  const StorageBreakdown({required this.s, super.key});
  final PatientAppState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(storageUsageProvider).asData?.value;
    if (usage == null || usage.total == 0) return const SizedBox.shrink();
    final st = s.strings.storage;
    final ar = s.rtl;
    final rows = usage.bytes.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final footprint = s.backup.active ? ref.watch(backupFootprintProvider).asData?.value : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(bottom: 12),
          child: Text(
            st.store_breakdown,
            style: Typo.bodySm(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.textSecondary),
          ),
        ),
        ...rows.map(
          (e) => Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 12),
            child: _Row(
              icon: _icon(e.key),
              color: _color(e.key),
              name: _name(st, e.key),
              size: formatBytes(st, e.value, ar: ar),
              fraction: e.value / usage.total,
              ar: ar,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsetsDirectional.only(top: 10),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.ink100))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                st.usage_on_phone(formatBytes(st, usage.total, ar: ar)),
                style: Typo.bodySm(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              if (footprint?.bytes != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 4),
                  child: Text(_backupLine(st, footprint!.bytes!, footprint.quota, ar), style: Typo.meta(ar: ar)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// "Backup: 12.4 MB", and for Drive " · 3.1 GB of 15.0 GB used" (or just
  /// "3.1 GB used" when the account has no limit). iCloud reports no quota.
  static String _backupLine(StorageStrings st, int bytes, CloudQuota? quota, bool ar) {
    final backup = st.usage_backup(formatBytes(st, bytes, ar: ar));
    if (quota == null) return backup;
    final used = formatBytes(st, quota.usedBytes, ar: ar);
    final limit = quota.limitBytes;
    final account = limit == null ? st.usage_quota_used(used) : st.usage_quota_of(used, formatBytes(st, limit, ar: ar));
    return '$backup · $account';
  }

  static String _name(StorageStrings st, UsageCategory c) => switch (c) {
        UsageCategory.labTests => st.usage_lab,
        UsageCategory.scans => st.usage_scans,
        UsageCategory.reports => st.usage_reports,
        UsageCategory.prescriptions => st.usage_rx,
        UsageCategory.careFiles => st.usage_care,
        UsageCategory.checkInPhotos => st.usage_checkin,
        UsageCategory.healthData => st.usage_health,
        UsageCategory.other => st.usage_other,
      };

  static IconData _icon(UsageCategory c) => switch (c) {
        UsageCategory.labTests => LucideIcons.flaskConical,
        UsageCategory.scans => LucideIcons.scan,
        UsageCategory.reports => LucideIcons.fileText,
        UsageCategory.prescriptions => LucideIcons.pill,
        UsageCategory.careFiles => LucideIcons.users,
        UsageCategory.checkInPhotos => LucideIcons.camera,
        UsageCategory.healthData => LucideIcons.database,
        UsageCategory.other => LucideIcons.folder,
      };

  static Color _color(UsageCategory c) => switch (c) {
        UsageCategory.labTests => AppColors.hueAqua,
        UsageCategory.scans => AppColors.hueBlue,
        UsageCategory.reports => AppColors.hueViolet,
        UsageCategory.prescriptions => AppColors.hueMint600,
        UsageCategory.careFiles => AppColors.hueBlue600,
        UsageCategory.checkInPhotos => AppColors.hueAqua600,
        UsageCategory.healthData => AppColors.hueViolet600,
        UsageCategory.other => AppColors.ink500,
      };
}

/// Icon + name + size, over a [_UsageBar] (design: Breakdown row).
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.color,
    required this.name,
    required this.size,
    required this.fraction,
    required this.ar,
  });

  final IconData icon;
  final Color color;
  final String name;
  final String size;
  final double fraction;
  final bool ar;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 5),
            child: Row(
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    style: Typo.bodySm(ar: ar).copyWith(fontWeight: FontWeight.w500, color: AppColors.textSecondary),
                  ),
                ),
                Text(size, style: Typo.bodySm(ar: ar).copyWith(color: AppColors.textTertiary)),
              ],
            ),
          ),
          _UsageBar(fraction: fraction, color: color),
        ],
      );
}

/// A 5px pill, [fraction] of it filled from the reading start (design:
/// `UsageBar`).
class _UsageBar extends StatelessWidget {
  const _UsageBar({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        height: 5,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: AppColors.ink100, borderRadius: BorderRadius.circular(999)),
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: fraction.clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
            child: const SizedBox.expand(),
          ),
        ),
      );
}
