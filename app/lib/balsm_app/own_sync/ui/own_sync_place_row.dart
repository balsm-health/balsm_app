import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/badges.dart';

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
    this.tick = OwnSyncTick.none,
    this.isAvailable = true,
    this.onTick,
    this.onConnect,
  });

  final PatientAppState s;
  final StorageTarget place;
  final String status;
  final OwnSyncTick tick;

  /// False: grey, and spoken as unavailable.
  final bool isAvailable;
  final VoidCallback? onTick;
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final st = s.strings.storage;
    final look = storageCfg(place);
    final title = place.isLocal ? st.store_this_device : place.label(st);
    final isOn = tick == OwnSyncTick.on;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 10),
      color: switch (isAvailable) {
        false => AppColors.ink50,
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
              checked: tick == OwnSyncTick.none || tick == OwnSyncTick.some ? null : isOn,
              mixed: tick == OwnSyncTick.some ? true : null,
              onTap: onTick,
              excludeSemantics: true,
              child: Row(
                children: [
                  _Tile(place, isAvailable: isAvailable && (isOn || place.isLocal)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Typo.bodySm(ar: s.rtl).copyWith(
                            fontWeight: FontWeight.w600,
                            color: isAvailable ? AppColors.textPrimary : AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          status,
                          style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (place.isLocal) const Icon(LucideIcons.lock, size: 16, color: AppColors.textSecondary),
                  if (tick != OwnSyncTick.none) _TickBox(tick: tick, color: look.color),
                ],
              ),
            ),
          ),
          if (onConnect case final onConnect?) ...[
            const SizedBox(width: 10),
            Semantics(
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
            ),
          ],
        ],
      ),
    );
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: place.isLocal ? null : const BorderDirectional(top: BorderSide(color: AppColors.ink100)),
      ),
      child: onTick == null ? row : InkWell(onTap: onTick, excludeFromSemantics: true, child: row),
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
  const _TickBox({required this.tick, required this.color});
  final OwnSyncTick tick;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: tick == OwnSyncTick.off ? AppColors.white : color,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: tick == OwnSyncTick.off ? Border.all(color: AppColors.ink500, width: 1.5) : null,
        ),
        child: switch (tick) {
          OwnSyncTick.on => const Icon(LucideIcons.check, size: 14, color: AppColors.white),
          OwnSyncTick.some => const Icon(LucideIcons.minus, size: 14, color: AppColors.white),
          _ => null,
        },
      );
}
