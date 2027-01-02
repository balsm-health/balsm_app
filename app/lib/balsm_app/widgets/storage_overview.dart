import 'package:account/account.dart' show BackupNote, BackupSectionHeader;
import 'package:core/core.dart';
import 'package:core/own_sync.dart' show SyncPolicy;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show NotifierProviderFamily;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../i18n/strings.i69n.dart';
import '../own_sync/ui/own_sync_people.dart';
import 'backup_step.dart' show backupCloudName, backupWhen;
import 'profiles_data.dart';
import 'storage_sheet_parts.dart';

/// "12.4 MB": KB under a megabyte, MB under a gigabyte, else GB, one decimal
/// (1024-based), in Western digits in both languages (as the design and the
/// rest of the app). The strings are passed in, so it never reads the
/// process locale.
String formatBytes(StorageStrings st, int bytes) {
  const kb = 1024;
  const mb = 1024 * kb;
  const gb = 1024 * mb;
  const tb = 1024 * gb;
  // Rounds first, so 1023.99 KB reads "1.0 MB", never "1024.0 KB".
  String one(num v) => v.toStringAsFixed(1);
  bool under(int unit, int next) => double.parse((bytes / unit).toStringAsFixed(1)) < next / unit;
  if (under(kb, mb)) return st.usage_kb(one(bytes / kb));
  if (under(mb, gb)) return st.usage_mb(one(bytes / mb));
  if (under(gb, tb)) return st.usage_gb(one(bytes / gb));
  return st.usage_tb(one(bytes / tb));
}

/// "6.2 of 15 GB": [used] in [limit]'s unit, so the quota reads with one unit
/// (`BkStorageOverview`'s quota title). The limit drops a trailing ".0".
({String used, String limit}) formatQuota(StorageStrings st, int used, int limit) {
  const units = [1024, 1024 * 1024, 1024 * 1024 * 1024, 1024 * 1024 * 1024 * 1024];
  final unit = units.lastWhere((u) => limit >= u * 0.95, orElse: () => units.first);
  String n(num v, {bool trim = false}) {
    final t = v.toStringAsFixed(1);
    return trim && t.endsWith('.0') ? t.substring(0, t.length - 2) : t;
  }

  final total = n(limit / unit, trim: true);
  final label = switch (units.indexOf(unit)) {
    0 => st.usage_kb(total),
    1 => st.usage_mb(total),
    2 => st.usage_gb(total),
    _ => st.usage_tb(total),
  };
  // A sliver of a large quota reads in its own unit ("120 MB of 15 GB"), never "0.0".
  return (used: used / unit < 0.05 ? formatBytes(st, used) : n(used / unit), limit: label);
}

/// The last backup's size and the cloud account's quota; each null when it
/// has none or cannot be read.
class BackupFootprint {
  const BackupFootprint({this.bytes, this.quota});
  final int? bytes;
  final CloudQuota? quota;
}

/// Whose part is shown on the phone and in the cloud; null: everyone's.
final NotifierProviderFamily<_Whose, OwnSyncPerson?, String> _whoseProvider =
    NotifierProvider.autoDispose.family<_Whose, OwnSyncPerson?, String>((_) => _Whose());

class _Whose extends Notifier<OwnSyncPerson?> {
  @override
  OwnSyncPerson? build() => null;

  // ignore: use_setters_to_change_properties, handed over as a callback
  void pick(OwnSyncPerson? person) => state = person;
}

/// [backupFootprintProvider] of the second backup.
final FutureProvider<BackupFootprint> _secondFootprint = FutureProvider.autoDispose((ref) async {
  ref.watch(secondBackupStatusProvider.select((v) => v.lastSyncedAt));
  final second = ref.watch(backupPrefsProvider.select((p) => p.second));
  final service = ref.read(backupServiceProvider);
  return BackupFootprint(bytes: await service.secondBackupBytes(), quota: await service.quota(target: second));
});

/// The last backup's size and the cloud account's quota, read when the view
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

/// The storage part of Profile › Storage & sync, filled into the account
/// module's slot (`backupStorageSectionProvider`): what is backed up
/// ([ProfilesDataSection]), then space on this phone (`backup.jsx`
/// BkStorageOverview part="phone").
///
/// The cloud's own part ("In `<cloud>`") is on that cloud's screen
/// ([StorageCloudSpace]), and the clouds themselves are the screen's "Your
/// clouds" rows, so neither is repeated here.
class StorageSyncSection extends StatelessWidget {
  const StorageSyncSection({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ProfilesDataSection(),
        StorageOverview(s: s, part: StoragePart.phone),
      ],
    );
  }
}

/// "In `<cloud>`" on the backup cloud's own screen (`BkStorageOverview
/// part="cloud"`), filled into the account module's `BackupCloudSlots.space`.
class StorageCloudSpace extends StatelessWidget {
  const StorageCloudSpace({super.key, this.cloud});

  /// The page's cloud; null: the main backup's.
  final BackupTarget? cloud;

  @override
  Widget build(BuildContext context) => StorageOverview(s: AppScope.of(context), part: StoragePart.cloud, cloud: cloud);
}

/// Which part of [StorageOverview] to draw.
enum StoragePart {
  /// This phone and, with backup on, the cloud (the storage sheet).
  all,

  /// Space on this phone only (Storage & sync).
  phone,

  /// The backup in the cloud only (that cloud's screen).
  cloud,
}

/// How much Balsm takes on this phone and, with backup on, in the cloud
/// (`backup.jsx` BkStorageOverview).
///
/// Everything is measured, never a sample or a fixed allowance: the phone by
/// category ([storageUsageProvider]); the backup's own size; Google Drive's
/// real quota, as Google reports it. iCloud shares no quota, so it gets a note
/// and no number. A part that cannot be read is left out. [inSheet] swaps the
/// settings section headers for the sheet's eyebrows; [part] picks the phone,
/// the cloud or both.
class StorageOverview extends ConsumerStatefulWidget {
  const StorageOverview({required this.s, super.key, this.inSheet = false, this.part = StoragePart.all, this.cloud});

  /// The cloud shown; null: the main backup's.
  final BackupTarget? cloud;

  final PatientAppState s;
  final bool inSheet;
  final StoragePart part;

  @override
  ConsumerState<StorageOverview> createState() => _StorageOverviewState();
}

class _StorageOverviewState extends ConsumerState<StorageOverview> {
  @override
  Widget build(BuildContext context) {
    final onPhone = ref.watch(_whoseProvider('phone'));
    final inCloud = ref.watch(_whoseProvider('cloud'));
    final StorageOverview(:s, :part, :inSheet) = widget;
    final st = s.strings.storage;
    final phone = part != StoragePart.cloud;
    final backup = s.backup;
    final cloudPart = part != StoragePart.phone && backup.active;
    final usage = phone ? ref.watch(storageUsageProvider).asData?.value : null;
    final target = widget.cloud ?? backup.target;
    final isSecond = target == backup.second;
    final footprint = cloudPart ? ref.watch(isSecond ? _secondFootprint : backupFootprintProvider).asData?.value : null;
    final lastAt = cloudPart
        ? ref.watch((isSecond ? secondBackupStatusProvider : syncStatusProvider).select((v) => v.lastSyncedAt))
        : null;
    final stored = cloudPart ? ref.watch(backupUsageProvider(target)).asData?.value : null;
    final cloud = backupCloudName(s, target);
    final quota = footprint?.quota;
    final backupBytes = footprint?.bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (usage != null && usage.total > 0) ...[
          _Head(s: s, inSheet: inSheet, icon: LucideIcons.smartphone, title: st.ov_phone),
          _WhoseChips(s: s, id: 'phone', picked: onPhone, onChanged: ref.read(_whoseProvider('phone').notifier).pick),
          _usageCard(usage, onPhone, st.ov_used_by_balsm),
        ],
        if (cloudPart) ...[
          _Head(
            s: s,
            inSheet: inSheet,
            icon: target == BackupTarget.icloud ? LucideIcons.cloud : LucideIcons.hardDrive,
            title: st.ov_in(cloud),
          ),
          if (backupBytes != null && backupBytes > 0) ...[
            if (stored != null)
              _WhoseChips(
                s: s,
                id: 'cloud',
                picked: inCloud,
                onChanged: ref.read(_whoseProvider('cloud').notifier).pick,
              ),
            _usageCard(
              stored,
              inCloud,
              st.ov_backup_caption,
              total: backupBytes,
              note: lastAt == null ? st.ov_backup_note_nodate : st.ov_backup_note(backupWhen(s, lastAt)),
            ),
            const SizedBox(height: 12),
          ],
          if (target == BackupTarget.icloud)
            BackupNote(body: st.ov_icloud_note)
          else if (quota != null)
            _DriveQuotaCard(s: s, cloud: cloud, quota: quota, backupBytes: backupBytes),
        ],
      ],
    );
  }

  /// [usage] whole, or [who]'s files alone: the health data is one file for
  /// all profiles, so a profile's part is without it, and says so.
  Widget _usageCard(StorageUsage? usage, OwnSyncPerson? who, String caption, {int? total, String? note}) {
    final s = widget.s;
    final st = s.strings.storage;
    final shown = who == null ? usage : usage?.of(who.profile, isSelf: who.cloudId == SyncPolicy.selfProfile);
    final rows = (shown?.bytes.entries.where((e) => e.value > 0).toList() ?? [])
      ..sort((a, b) => b.value.compareTo(a.value));
    return _UsageCard(
      s: s,
      total: formatBytes(st, who == null ? total ?? shown?.total ?? 0 : shown?.total ?? 0),
      caption: who == null ? caption : '$caption · ${who.called(s)}',
      rows: rows.map((e) => _UsageRow(e.key, e.value)).toList(),
      note: [if (note != null) note, if (who != null) st.ov_profile_note].join(' '),
    );
  }
}

/// Whose files to show (`BkProfileFilter`): everyone's, or one profile's.
/// Nothing to choose with a single profile.
class _WhoseChips extends ConsumerWidget {
  const _WhoseChips({required this.s, required this.id, required this.picked, required this.onChanged});

  final PatientAppState s;
  final String id;
  final OwnSyncPerson? picked;
  final ValueChanged<OwnSyncPerson?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(ownSyncPeopleProvider);
    if (people.length < 2) return const SizedBox.shrink();
    Widget chip(OwnSyncPerson? p) {
      final isPicked = picked?.profile == p?.profile;
      final label = p?.called(s) ?? s.strings.own_sync.all_profiles;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: Semantics(
          identifier: 'storage.$id.for.${p?.profile ?? 'all'}',
          container: true,
          button: true,
          selected: isPicked,
          inMutuallyExclusiveGroup: true,
          label: label,
          onTap: () => onChanged(p),
          excludeSemantics: true,
          child: MinTapTarget(
            child: Pressable(
              onTap: () => onChanged(p),
              child: Container(
                constraints: const BoxConstraints(minHeight: 32),
                alignment: AlignmentDirectional.center,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: isPicked ? s.accent.bg : AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: isPicked ? s.accent.main : ContrastPalette.of(context).ink(AppColors.border),
                    width: 1.5,
                  ),
                ),
                child: Text(
                  label,
                  style: Typo.meta(ar: s.rtl).copyWith(
                    fontWeight: FontWeight.w700,
                    color: isPicked ? s.accent.d : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: s.strings.storage.ov_by_profile,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [chip(null), ...people.map(chip)]),
      ),
    );
  }
}

/// A section's header: the settings screen's icon + title, or the sheet's
/// eyebrow.
class _Head extends StatelessWidget {
  const _Head({required this.s, required this.inSheet, required this.icon, required this.title});

  final PatientAppState s;
  final bool inSheet;
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (!inSheet) return BackupSectionHeader(icon: icon, title: title);
    return StorageEyebrow(s: s, text: title);
  }
}

/// One category's share of the phone.
class _UsageRow {
  const _UsageRow(this.category, this.bytes);
  final UsageCategory category;
  final int bytes;

  /// "Other" has no colour of its own and is left out of the meter.
  bool get metered => category != UsageCategory.other;
}

/// `BkCatCard`: the total and its caption, a meter and one row per category
/// (largest first). Without [rows] it is the total alone.
class _UsageCard extends StatelessWidget {
  const _UsageCard({required this.s, required this.total, required this.caption, this.rows = const [], this.note});

  final PatientAppState s;
  final String total;
  final String caption;
  final List<_UsageRow> rows;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final ar = s.rtl;
    final metered = rows.where((r) => r.metered).toList();
    return _Card(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 10,
          runSpacing: 4,
          children: [
            Text(
              total,
              style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700),
            ),
            Text(caption, style: Typo.meta(ar: ar)),
          ],
        ),
        if (metered.isNotEmpty) ...[
          const SizedBox(height: 10),
          _Meter(segments: metered.map((r) => (r.bytes, _color(r.category))).toList()),
        ],
        if (rows.isNotEmpty) const SizedBox(height: 8),
        ...rows.indexed.map(
          (e) => Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: e.$1 == 0 ? null : const Border(top: BorderSide(color: AppColors.ink100)),
            ),
            child: Row(
              children: [
                _Swatch(color: e.$2.metered ? _color(e.$2.category) : null),
                const SizedBox(width: 12),
                ExcludeSemantics(child: Icon(_icon(e.$2.category), size: 17, color: AppColors.textTertiary)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _name(st, e.$2.category),
                    style: Typo.bodySm(ar: ar).copyWith(fontWeight: FontWeight.w500, color: AppColors.textPrimary),
                  ),
                ),
                Text(
                  formatBytes(st, e.$2.bytes),
                  // Sizes are set in the mono face (`--font-mono`).
                  style: Typo.mono().copyWith(
                    fontSize: FontSizes.bodySm,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (note case final note? when note.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 6),
            child: Text(note, style: Typo.meta(ar: ar)),
          ),
      ],
    );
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

  /// `BK_CATS` icons.
  static IconData _icon(UsageCategory c) => switch (c) {
        UsageCategory.labTests => LucideIcons.flaskConical,
        UsageCategory.scans => LucideIcons.scanLine,
        UsageCategory.reports => LucideIcons.fileText,
        UsageCategory.prescriptions => LucideIcons.pill,
        UsageCategory.careFiles => LucideIcons.stethoscope,
        UsageCategory.checkInPhotos => LucideIcons.camera,
        UsageCategory.healthData => LucideIcons.heartPulse,
        UsageCategory.other => LucideIcons.folder,
      };

  /// `BK_CATS` petals.
  static Color _color(UsageCategory c) => switch (c) {
        UsageCategory.labTests => AppColors.hueBlue,
        UsageCategory.scans => AppColors.hueViolet,
        UsageCategory.reports => AppColors.hueAqua,
        UsageCategory.prescriptions => AppColors.hueEmerald,
        UsageCategory.careFiles => AppColors.hueMint,
        UsageCategory.checkInPhotos => AppColors.sun500,
        UsageCategory.healthData => AppColors.ink500,
        UsageCategory.other => AppColors.ink100,
      };
}

/// Google Drive's space as Google reports it: used of total, split into the
/// Balsm backup, other files and what is free (`BkStorageOverview`'s quota
/// card). An account with no limit shows what is used, with no meter.
class _DriveQuotaCard extends StatelessWidget {
  const _DriveQuotaCard({required this.s, required this.cloud, required this.quota, required this.backupBytes});

  final PatientAppState s;
  final String cloud;
  final CloudQuota quota;
  final int? backupBytes;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final ar = s.rtl;
    String size(int b) => formatBytes(st, b);
    final limit = quota.limitBytes;
    final mine = (backupBytes ?? 0).clamp(0, quota.usedBytes);
    final other = quota.usedBytes - mine;
    final free = limit == null ? null : (limit - quota.usedBytes).clamp(0, limit);
    final of = limit == null ? null : formatQuota(st, quota.usedBytes, limit);
    return _Card(
      children: [
        Text(
          of == null ? st.ov_quota_used(cloud, size(quota.usedBytes)) : st.ov_quota_of(cloud, of.used, of.limit),
          style: Typo.bodySm(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
        if (free != null) ...[
          const SizedBox(height: 10),
          _Meter(segments: [(mine, AppColors.hueViolet), (other, AppColors.hueBlue), (free, AppColors.ink100)]),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            if (backupBytes != null && backupBytes! > 0)
              _Legend(s: s, color: AppColors.hueViolet, text: st.ov_legend_backup(size(mine))),
            _Legend(s: s, color: AppColors.hueBlue, text: st.ov_legend_other),
            if (free != null) _Legend(s: s, text: st.ov_legend_free(size(free))),
          ],
        ),
        const SizedBox(height: 10),
        Text(st.ov_from_google, style: Typo.meta(ar: ar)),
      ],
    );
  }
}

/// The overview's plain card.
class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// `DSMeter`: one bar split into [segments] (bytes, colour), from the
/// reading start.
class _Meter extends StatelessWidget {
  const _Meter({required this.segments});
  final List<(int, Color)> segments;

  @override
  Widget build(BuildContext context) {
    final total = segments.fold<int>(0, (a, e) => a + e.$1);
    if (total <= 0) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        child: SizedBox(
          height: 8,
          child: Row(
            // Stretched: a childless ColoredBox takes the smallest size it is
            // allowed, so in a loose-height Row each segment was 0 tall and
            // the bar drew nothing but its gap.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: segments
                .where((e) => e.$1 > 0)
                // Thousandths, so a tiny share still gets a sliver.
                .map((e) => Expanded(flex: (e.$1 * 1000 / total).ceil(), child: ColoredBox(color: e.$2)))
                .toList(),
          ),
        ),
      ),
    );
  }
}

/// A category's colour square; null is "Other" (outlined, no fill).
class _Swatch extends StatelessWidget {
  const _Swatch({this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color ?? AppColors.ink100,
          borderRadius: BorderRadius.circular(AppRadii.xs),
          border: color == null ? Border.all(color: AppColors.ink300) : null,
        ),
      );
}

/// A legend entry under the quota meter; no [color] is "Free".
class _Legend extends StatelessWidget {
  const _Legend({required this.s, required this.text, this.color});
  final PatientAppState s;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Swatch(color: color),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary))),
        ],
      );
}
