import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/badges.dart';
import 'own_sync_steady_text.dart';

/// Whether a kind goes to a place, in the editor.
enum OwnSyncTick { none, off, on, some }

/// One place under "Stored in": this device, or a cloud with its tick box or
/// its Connect button.
class OwnSyncPlaceRow extends StatelessWidget {
  const OwnSyncPlaceRow({
    required this.s,
    required this.place,
    required this.status,
    super.key,
    this.others = const [],
    this.tick = OwnSyncTick.none,
    this.isAvailable = true,
    this.isOnlyOne = false,
    this.isHeldUp = false,
    this.isWarning = false,
    this.onTick,
    this.onConnect,
  });

  final PatientAppState s;
  final StorageTarget place;
  final String status;

  /// What [status] turns into when it is ticked, see [OwnSyncSteadyText].
  final List<String> others;
  final OwnSyncTick tick;

  /// Ticking it takes the tick off the others: it is round.
  final bool isOnlyOne;

  /// False: grey, and spoken as unavailable.
  final bool isAvailable;

  /// Chosen or not, nothing syncs there now: [status] says why.
  final bool isHeldUp;

  /// Saving deletes the copy there: [status] stands out, with a sign.
  final bool isWarning;
  final VoidCallback? onTick;
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final st = s.strings.storage;
    final look = storageCfg(place);
    final title = place.isLocal ? st.store_this_device : place.label(st);
    final isOn = tick == OwnSyncTick.on;
    final color = isHeldUp ? AppColors.textSecondary : look.color;
    // At large text there is no room beside the name.
    final isLarge = BalsmWindow.isLargeText(context);
    final connect = onConnect == null
        ? null
        : Semantics(
            identifier: 'storage.in.${place.id}.connect',
            container: true,
            button: true,
            label: t.ed_connect_a11y(title),
            onTap: onConnect,
            excludeSemantics: true,
            child: PButton(
              t.ed_connect,
              variant: BtnVariant.secondary,
              accent: s.accent,
              ar: s.rtl,
              onTap: onConnect,
            ),
          );
    final row = Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
      color: switch (isAvailable) {
        false => AppColors.ink50,
        _ when isHeldUp => AppColors.dangerBackground,
        _ => isOn ? look.bg : null,
      },
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              identifier: 'storage.in.${place.id}',
              container: true,
              label: '$title, $status',
              enabled: isAvailable ? null : false,
              inMutuallyExclusiveGroup: isOnlyOne && tick != OwnSyncTick.none ? true : null,
              checked: tick == OwnSyncTick.none || tick == OwnSyncTick.some ? null : isOn,
              mixed: tick == OwnSyncTick.some ? true : null,
              onTap: onTick,
              excludeSemantics: true,
              // Inside: as high for a screen reader as it is for a finger.
              child: Container(
                constraints: const BoxConstraints(minHeight: 60),
                padding: const EdgeInsetsDirectional.symmetric(vertical: 10),
                child: Row(
                  children: [
                    _Tile(place, isAvailable: isAvailable && (isOn || place.isLocal)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OwnSyncSteadyText(
                        status,
                        title: title,
                        titleStyle: Typo.bodySm(ar: s.rtl).copyWith(
                          fontWeight: FontWeight.w600,
                          color: isAvailable ? AppColors.textPrimary : AppColors.textSecondary,
                        ),
                        others: others,
                        isWarning: isWarning,
                        style: Typo.meta(ar: s.rtl).copyWith(
                          color: isHeldUp || isWarning ? AppColors.onDangerBackground : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (place.isLocal) const Icon(LucideIcons.lock, size: 16, color: AppColors.textSecondary),
                    if (tick != OwnSyncTick.none) const SizedBox(width: 6),
                    if (tick != OwnSyncTick.none) _TickBox(tick: tick, color: color, isRound: isOnlyOne),
                  ],
                ),
              ),
            ),
          ),
          if (connect != null && !isLarge) ...[const SizedBox(width: 10), connect],
        ],
      ),
    );
    final places = connect == null || !isLarge
        ? row
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row,
              Padding(
                // Under the name.
                padding: const EdgeInsetsDirectional.fromSTEB(62, 0, 14, 10),
                child: IntrinsicWidth(child: connect),
              ),
            ],
          );
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: place.isLocal ? null : const BorderDirectional(top: BorderSide(color: AppColors.ink100)),
      ),
      child: onTick == null ? places : InkWell(onTap: onTick, excludeFromSemantics: true, child: places),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.place, {required this.isAvailable});
  final StorageTarget place;
  final bool isAvailable;

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: switch (place.isLocal) {
            true => AppColors.textSecondary,
            false => isAvailable ? AppColors.white : AppColors.ink100,
          },
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        child: place.isLocal
            ? const Icon(LucideIcons.smartphone, size: 18, color: AppColors.white)
            : StorageIcon(place, size: 20, muted: !isAvailable),
      );
}

class _TickBox extends StatelessWidget {
  const _TickBox({required this.tick, required this.color, required this.isRound});
  final bool isRound;
  final OwnSyncTick tick;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: tick == OwnSyncTick.off ? AppColors.white : color,
          borderRadius: BorderRadius.circular(isRound ? AppRadii.pill : AppRadii.sm),
          border: tick == OwnSyncTick.off ? Border.all(color: AppColors.ink500, width: 1.5) : null,
        ),
        child: switch (tick) {
          OwnSyncTick.on => const Icon(LucideIcons.check, size: 14, color: AppColors.white),
          OwnSyncTick.some => const Icon(LucideIcons.minus, size: 14, color: AppColors.white),
          _ => null,
        },
      );
}
