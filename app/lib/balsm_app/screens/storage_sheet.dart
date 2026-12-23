import 'dart:async';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:profile/profile.dart';

import '../app_state.dart';
import '../flags.dart';
import '../i18n/strings.i69n.dart';
import '../kit.dart';
import '../storage_target.dart';
import '../widgets/badges.dart';
import 'go_online_sheet.dart';

/// Storage & sync (design: `storage.jsx` `StorageSyncSheet`).
///
/// The design's model: this device always holds a copy, and each data category
/// can additionally sync to any connected cloud. That model is ported whole —
/// cloud accounts, the per-category map, the per-category editor — but every
/// cloud in it is rendered unavailable, because none of them can receive a
/// byte in this build:
///
///  * `ICloudBackupAdapter` throws on every call (the `cloud_kit` plugin was
///    removed and not replaced).
///  * Balsm Cloud has no adapter at all.
///  * `BackupService` is not wired to `DriveBackupAdapter`, and backs up the
///    journal as one blob, so it has no concept of a category either.
///
/// So there is no Connect, no toggle and no "synced N minutes ago" — a screen
/// that tells a patient their health record reached a cloud it never left for
/// is the one failure this screen cannot have. [StorageTargetAvailability]
/// holds the gate; when an adapter lands, flipping it lights this screen up.
///
/// The one category that does leave the phone is the care team: it is mirrored
/// row by row to Balsm Cloud by `CareTeamSyncService`, outside the blob backup
/// above. Its editor carries a real switch (on by default) — see
/// [careSyncsToCloud]. That mirror sits behind feature flags ([cloudSyncOn]),
/// off by default, so until they are turned on the care team is device-only
/// too.
void showStorageSync(BuildContext context) {
  final s = AppScope.of(context);
  unawaited(
    showAppSheet<void>(
      context,
      name: 'profile/storage',
      textDirection: s.dir,
      builder: (_) => _StorageSyncSheet(s: s),
    ),
  );
}

/// Where a category's data actually is. Device-only today; a list rather than a
/// single target because the design's model is additive and the pill, the
/// summary line and the stacked icons all read from it.
List<StorageTarget> syncTargetsFor(DataCategory category, PatientAppState s) => [
      ...StorageTarget.picker.where((t) => !t.isLocal && t.isAvailable),
      if (category == DataCategory.care && careSyncsToCloud(s)) StorageTarget.balsmCloud,
    ];

/// Whether the care team is being mirrored to Balsm Cloud: the sync flags are
/// on, the account has a server side at all, and the patient has not switched
/// the mirror off.
bool careSyncsToCloud(PatientAppState s) =>
    cloudSyncOn(DataCategory.care, s.flags) && s.accountMode == AccountMode.online && s.careCloudSync;

/// "This device only" / "Device + iCloud" / "Device + 2 clouds".
String locSummary(StorageStrings s, List<StorageTarget> targets) => switch (targets.length) {
      0 => s.store_device_only_sum,
      1 => s.store_device_plus(targets.first.label(s)),
      _ => s.store_device_plus_n(targets.length),
    };

class _StorageSyncSheet extends ConsumerStatefulWidget {
  const _StorageSyncSheet({required this.s});
  final PatientAppState s;
  @override
  ConsumerState<_StorageSyncSheet> createState() => _StorageSyncSheetState();
}

class _StorageSyncSheetState extends ConsumerState<_StorageSyncSheet> {
  /// Null is the map; a category (or `_allData`) is its editor.
  DataCategory? _view;

  /// The design's `cat === 'all'` branch, which edits every category at once.
  bool _allView = false;

  PatientAppState get s => widget.s;
  bool get ar => s.rtl;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    return Material(
      color: AppColors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 0),
              child: Column(
                children: [
                  const Padding(padding: EdgeInsets.only(bottom: 12), child: SheetGrab()),
                  Container(
                    padding: const EdgeInsets.only(bottom: 12),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.ink100))),
                    child: Row(
                      children: [
                        Icon(LucideIcons.hardDrive, size: 20, color: ContrastPalette.of(context).textTertiary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(st.storage, style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700)),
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
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, sheetBottomInset(context, base: 36)),
                child: (_view != null || _allView)
                    ? CategorySyncBody(
                        s: s,
                        category: _view,
                        onBack: () => setState(() {
                          _view = null;
                          _allView = false;
                        }),
                      )
                    : _map(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The map: cloud accounts, then every data category and where it lives.
  Widget _map() {
    final st = s.strings.storage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(0, 12, 0, 14),
          child: Text(st.store_intro, style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5)),
        ),
        _Eyebrow(st.store_accounts, ar: ar),
        const SizedBox(height: 10),
        _Grouped(
          children: [
            ...StorageTarget.picker.where((t) => !t.isLocal).map((t) => _CloudAccountRow(s: s, target: t)),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: _Eyebrow(st.store_your_data, ar: ar)),
            // `storage.jsx` puts "Sync all" here. It opens the every-category
            // editor, which is the honest half of it — there is nothing to sync.
            PButton(
              st.store_all_data,
              icon: LucideIcons.layers,
              variant: BtnVariant.ghost,
              accent: s.accent,
              ar: ar,
              color: s.accent.main,
              onTap: () => setState(() => _allView = true),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _Grouped(
          children: [
            ...DataCategory.values.map(
              (cat) => _CategoryRow(s: s, category: cat, onTap: () => setState(() => _view = cat)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(st.store_whole_journal, style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5)),
      ],
    );
  }
}

/// Where one category — or every category, when [category] is null — is kept.
///
/// The design lets the patient tick clouds here and hit "Save & sync". Nothing
/// is tickable while no cloud is available, so what remains is the honest part:
/// the device row, the clouds greyed with why, and what will happen when they
/// do arrive.
class CategorySyncBody extends ConsumerWidget {
  const CategorySyncBody({required this.s, required this.category, super.key, this.onBack});
  final PatientAppState s;

  /// Null means the design's `cat === 'all'` branch.
  final DataCategory? category;
  final VoidCallback? onBack;

  /// Stores the choice, then — when it was switched on — syncs straight away
  /// so everything held back while it was off goes up without waiting for the
  /// next foreground.
  Future<void> _setCareCloudSync(WidgetRef ref, bool on) async {
    await s.setCareCloudSync(on);
    if (!on) return;
    final profileId = ref.read(currentProfileIdProvider);
    if (profileId == null) return;
    await ref.read(careTeamSyncServiceProvider).sync(profileId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ListenableBuilder(listenable: s, builder: (context, _) => _body(ref, context));

  Widget _body(WidgetRef ref, BuildContext context) {
    final st = s.strings.storage;
    final ar = s.rtl;
    final all = category == null;
    final targets = all ? const <StorageTarget>[] : syncTargetsFor(category!, s);
    // The care team is the one category with a working cloud, and only for an
    // account that has a server side.
    final careSwitch =
        category == DataCategory.care && cloudSyncOn(DataCategory.care, s.flags) && s.accountMode == AccountMode.online;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onBack != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: PButton(
                st.store_all_data_back,
                icon: backArrow(context),
                variant: BtnVariant.ghost,
                accent: s.accent,
                ar: ar,
                color: s.accent.main,
                onTap: onBack,
              ),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.ink50, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: Icon(
                all ? LucideIcons.layers : categoryIcon(category!),
                size: 20,
                color: ContrastPalette.of(context).textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    all ? st.store_all_data : category!.label(st),
                    style: Typo.body(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child:
                        Text(all ? st.store_all_applies : locSummary(st, targets), style: Typo.metaOf(context, ar: ar)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _Eyebrow(st.store_stored_in, ar: ar),
        const SizedBox(height: 10),
        _Grouped(
          children: [
            _StoredInRow(s: s, target: StorageTarget.local, on: true),
            ...StorageTarget.picker.where((t) => !t.isLocal).expand(
                  (t) => [
                    if (careSwitch && t == StorageTarget.balsmCloud)
                      _StoredInRow(
                        s: s,
                        target: t,
                        on: s.careCloudSync,
                        onChanged: (on) => _setCareCloudSync(ref, on),
                      )
                    else
                      _StoredInRow(s: s, target: t, on: targets.contains(t)),
                  ],
                ),
          ],
        ),
        const SizedBox(height: 14),
        if (careSwitch)
          // Not the blob-backup notes below: the care team syncs as rows, on
          // its own switch, and is not encrypted on the phone first.
          Text(st.store_care_cloud_note, style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5))
        else ...[
          Text(st.store_whole_journal, style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5)),
          const SizedBox(height: 10),
          Text(
            st.store_encrypted_note,
            textAlign: TextAlign.center,
            style: Typo.metaOf(context, ar: ar).copyWith(height: 1.5),
          ),
        ],
      ],
    );
  }
}

/// Glyph per data category, matching `DATA_CATS`.
IconData categoryIcon(DataCategory c) => switch (c) {
      DataCategory.records => LucideIcons.folder,
      DataCategory.rx => LucideIcons.fileText,
      DataCategory.meds => LucideIcons.pill,
      DataCategory.checkins => LucideIcons.clipboardCheck,
      DataCategory.symptoms => LucideIcons.activity,
      DataCategory.vitals => LucideIcons.heartPulse,
      DataCategory.medical => LucideIcons.clipboardList,
      DataCategory.care => LucideIcons.users,
      DataCategory.appts => LucideIcons.calendar,
    };

/// Uppercase section label (`eyebrow` in `storage.jsx`).
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text, {required this.ar});
  final String text;
  final bool ar;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: Typo.meta(ar: ar).copyWith(
          fontSize: FontSizes.meta,
          fontWeight: FontWeight.w700,
          letterSpacing: ar ? 0 : 1.4,
          color: ContrastPalette.of(context).textTertiary,
        ),
      );
}

/// Hairline-separated rows inside one rounded outline.
class _Grouped extends StatelessWidget {
  const _Grouped({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: ContrastPalette.of(context).boxBorder,
          color: AppColors.white,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...Iterable<int>.generate(children.length).expand(
              (i) => [
                if (i > 0) const Divider(height: 1, color: AppColors.ink100),
                children[i],
              ],
            ),
          ],
        ),
      );
}

/// One cloud account. Unavailable, so it carries the reason rather than a
/// Connect button that would fail.
///
/// The one exception is Balsm Cloud on a device-only account: the first thing
/// it needs is a server account at all, so the row offers "Go online" (at full
/// opacity) and opens that sheet. iCloud / Google Drive stay "Coming soon".
class _CloudAccountRow extends StatelessWidget {
  const _CloudAccountRow({required this.s, required this.target});
  final PatientAppState s;
  final StorageTarget target;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: s, builder: (context, _) => _row(context));

  Widget _row(BuildContext context) {
    final st = s.strings.storage;
    final available = target.isAvailable;
    final goOnline = target == StorageTarget.balsmCloud && s.accountMode == AccountMode.deviceOnly;
    // Only the mark is dimmed for a cloud that cannot connect yet: faded text
    // ("Available soon") fell to 2.9:1 against the sheet, below the 4.5:1 floor.
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Opacity(
              opacity: available || goOnline ? 1 : 0.65,
              child: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.ink100, borderRadius: BorderRadius.circular(AppRadii.md)),
                // Not connected, so the mark is muted — `muted={!on}` in the design.
                child: StorageIcon(target, size: 20, muted: true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    target.label(st),
                    style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      goOnline
                          ? s.strings.offline.go_row_sub
                          : available
                              ? st.store_not_connected
                              : st.store_available_soon,
                      style: Typo.metaOf(context, ar: s.rtl),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // The design's Connect button. Present but inert: an enabled
            // control here would start a flow that cannot finish.
            Pill(
              goOnline
                  ? s.strings.offline.go_cloud_pill(s.gender)
                  : available
                      ? st.store_connect
                      : st.store_coming_soon,
              kind: goOnline ? PillKind.brand : PillKind.neutral,
              ar: s.rtl,
            ),
          ],
        ),
      ),
    );
    if (!goOnline) return row;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showGoOnlineSheet(context),
        child: row,
      ),
    );
  }
}

/// One data category on the map: glyph, name, where it lives, chevron.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.s, required this.category, required this.onTap});
  final PatientAppState s;
  final DataCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: s, builder: (context, _) => _row(context));

  Widget _row(BuildContext context) {
    final st = s.strings.storage;
    final targets = syncTargetsFor(category, s);
    return Semantics(
      button: true,
      label: '${category.label(st)}, ${locSummary(st, targets)}',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: [
                Icon(categoryIcon(category), size: 18, color: ContrastPalette.of(context).textTertiary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.label(st),
                        style:
                            Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(locSummary(st, targets), style: Typo.metaOf(context, ar: s.rtl)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                LocIcons(targets: targets),
                const SizedBox(width: 6),
                Chevron(rtl: s.rtl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A destination inside the editor: on, off, or not available at all.
///
/// With [onChanged] it is a live switch — the patient's own choice for a
/// destination that really receives data.
class _StoredInRow extends StatelessWidget {
  const _StoredInRow({required this.s, required this.target, required this.on, this.onChanged});
  final PatientAppState s;
  final StorageTarget target;
  final bool on;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.storage;
    final cfg = storageCfg(target);
    final switchable = onChanged != null;
    final brand = StorageIcon.isBrand(target);
    final available = target.isAvailable || switchable;
    // As on the cloud rows, only the mark dims; the text keeps its contrast.
    final row = ColoredBox(
      color: on && !target.isLocal ? cfg.bg : AppColors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Opacity(
                opacity: available ? 1 : 0.65,
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  // A brand mark keeps its own colours, so when on it sits on
                  // white with a hairline; the device glyph fills with its hue.
                  decoration: BoxDecoration(
                    color: !on
                        ? AppColors.ink100
                        : brand
                            ? AppColors.white
                            : cfg.color,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: brand && on ? Border.all(color: AppColors.ink200) : null,
                  ),
                  child: StorageIcon(
                    target,
                    size: brand ? 20 : 18,
                    color: on ? AppColors.white : ContrastPalette.of(context).textTertiary,
                    muted: !on,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      target.label(st),
                      style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(
                        target.isLocal
                            ? st.store_local_always
                            : switchable
                                ? (on ? st.store_care_cloud_on : st.store_care_cloud_off)
                                : available
                                    ? st.store_not_connected
                                    : st.store_available_soon,
                        style: Typo.metaOf(context, ar: s.rtl),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (switchable)
                PSwitch(on: on, accent: s.accent.main, onTap: () => onChanged!(!on))
              else
                // The device row is locked in the design too — it is the one
                // copy that always exists.
                Icon(
                  target.isLocal ? LucideIcons.lock : LucideIcons.minus,
                  size: 16,
                  color: ContrastPalette.of(context).textTertiary,
                ),
            ],
          ),
        ),
      ),
    );
    if (!switchable) return row;
    // Merged, so the switch's own tap is not left as a second, unnamed control.
    return MergeSemantics(
      child: Semantics(
        toggled: on,
        label: target.label(st),
        child: row,
      ),
    );
  }
}

/// Overlapping location glyphs: the device, then each cloud the category syncs
/// to (`LocIcons` in `storage.jsx`).
class LocIcons extends StatelessWidget {
  const LocIcons({required this.targets, super.key, this.size = 22});
  final List<StorageTarget> targets;
  final double size;

  @override
  Widget build(BuildContext context) {
    final all = [StorageTarget.local, ...targets];
    return SizedBox(
      width: size + (all.length - 1) * (size - 6),
      height: size,
      child: Stack(
        children: [
          ...List.generate(
            all.length,
            (i) => PositionedDirectional(
              // Stacked start-to-end, so the order survives in Arabic.
              start: i * (size - 6),
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: storageCfg(all[i]).bg,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.white, width: 1.5),
                ),
                child: StorageIcon(all[i], size: size * 0.55, color: storageCfg(all[i]).color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
