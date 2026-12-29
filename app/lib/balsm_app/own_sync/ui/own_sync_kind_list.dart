import 'package:core/core.dart';
import 'package:core/own_sync.dart' show SyncPolicy;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../kit.dart';
import '../../storage_target.dart';
import '../../widgets/storage_locations.dart';
import '../own_sync.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';
import 'own_sync_people.dart';
import 'own_sync_words.dart';

/// Whether the account's personal details are kept by Balsm's server. They are
/// then in neither the backup nor sync.
final FutureProvider<bool> _isOnlineAccountProvider = FutureProvider.autoDispose<bool>(
  (ref) async =>
      AccountMode.fromWire(await ref.watch(secureStorageProvider).readToken(kAccountModeKey)) != AccountMode.deviceOnly,
);

/// What goes with the account holder's medical profile, as rows of its own.
enum _Part { personal, settings }

/// Every kind of data with where it is for [people] and how it stands
/// (`storage.jsx` KindLocList). Tapped, [onOpen] opens its editor.
class OwnSyncKindList extends ConsumerWidget {
  const OwnSyncKindList({required this.s, required this.onOpen, super.key, this.people = const []});
  final PatientAppState s;
  final List<OwnSyncPerson> people;

  /// `isForSelf`: for the account holder only, whoever is picked.
  final void Function(DataCategory kind, {required bool isForSelf}) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backup = ref.watch(syncStatusProvider);
    final everyone = ref.watch(ownSyncPeopleProvider);
    final isOnline = ref.watch(_isOnlineAccountProvider).value ?? false;
    final sync = ref.watch(ownSyncProvider);
    final medical = DataCategory.medical.syncKind;
    // The details and settings are the account holder's alone.
    final isForSelf =
        people.length > 1 || OwnSyncChoices(sync, profiles: const {SyncPolicy.selfProfile}).isOwn(medical);
    final hasParts = people.isEmpty || people.any((p) => p.isSelf);
    _KindRow row(DataCategory kind, Iterable<OwnSyncPerson> people, {_Part? part, bool isForSelf = false}) {
      final choices = people.choices(sync);
      final names = people.names(s);
      final isKeptOnline = part == _Part.personal && isOnline;
      return _KindRow(
        s: s,
        id: part?.name ?? kind.id,
        icon: switch (part) {
          _Part.personal => LucideIcons.user,
          _Part.settings => LucideIcons.settings,
          null => categoryIcon(kind),
        },
        title: switch (part) {
          _Part.personal => s.strings.own_sync.part_personal,
          _Part.settings => s.strings.own_sync.part_settings,
          null => kind.label(s.strings.storage),
        },
        isFirst: kind == DataCategory.values.first,
        line: switch (null) {
          _ when isKeptOnline => s.strings.own_sync.part_online,
          _ when !kind.canOwnSync => s.kindStatus(kind, backup, null, isSyncing: false),
          _ when choices.isMixed(kind.syncKind) => s.strings.own_sync.not_same(names),
          _ => s.kindStatus(
              kind,
              backup,
              s.kindStateLine(choices, [kind], everyone: everyone),
              isSyncing: choices.syncingPlaces([kind.syncKind]).isNotEmpty,
            ),
        },
        spoken: isKeptOnline
            ? s.strings.own_sync.part_online
            : s.kindLine(kind, backup, choices, names: names, everyone: everyone),
        badge: switch (null) {
          _ when isKeptOnline || !kind.canOwnSync => null,
          _ when choices.isMixed(kind.syncKind) => _Badge.mixed,
          _ when choices.isOwn(kind.syncKind) => _Badge.own,
          _ => null,
        },
        places: isKeptOnline
            ? const []
            : {
                ...syncTargetsFor(kind, s, backup),
                if (kind.canOwnSync) ...choices.placesOf([kind.syncKind]),
              }.toList(),
        onOpen: isKeptOnline ? null : () => onOpen(kind, isForSelf: isForSelf),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: DataCategory.values
            .expand(
              (kind) => [
                row(kind, people),
                if (kind == DataCategory.medical && hasParts)
                  ..._Part.values.map(
                    (part) => row(
                      kind,
                      isForSelf ? everyone.where((p) => p.isSelf) : people,
                      part: part,
                      isForSelf: isForSelf,
                    ),
                  ),
              ],
            )
            .toList(),
      ),
    );
  }
}

enum _Badge { own, mixed }

class _KindRow extends StatelessWidget {
  const _KindRow({
    required this.s,
    required this.id,
    required this.icon,
    required this.title,
    required this.isFirst,
    required this.line,
    required this.spoken,
    required this.badge,
    required this.places,
    required this.onOpen,
  });
  final PatientAppState s;
  final String id;
  final IconData icon;
  final String title;
  final bool isFirst;
  final String line;

  /// [line] for a screen reader, with the places that the icons show.
  final String spoken;
  final _Badge? badge;
  final List<StorageTarget> places;

  /// Null when there is nothing to choose.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final badgeText = switch (badge) {
      _Badge.own => t.own_choice,
      _Badge.mixed => t.mixed,
      null => null,
    };
    return Semantics(
      identifier: 'storage.category.$id',
      container: true,
      button: onOpen != null,
      label: [title, badgeText, spoken].nonNulls.join(', '),
      onTap: onOpen,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              border: isFirst ? null : const Border(top: BorderSide(color: AppColors.ink100)),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: ContrastPalette.of(context).textTertiary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            title,
                            style: Typo.bodySm(ar: s.rtl)
                                .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                          ),
                          if (badgeText != null) _BadgePill(s: s, text: badgeText, isMixed: badge == _Badge.mixed),
                        ],
                      ),
                      Text(line, style: Typo.metaOf(context, ar: s.rtl)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                LocIcons(targets: places),
                const SizedBox(width: 6),
                if (onOpen != null) const Chevron(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.s, required this.text, required this.isMixed});
  final PatientAppState s;
  final String text;
  final bool isMixed;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
          color: isMixed ? AppColors.warningBackground : s.accent.bg,
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        child: Text(
          text,
          style: Typo.meta(ar: s.rtl).copyWith(
            fontWeight: FontWeight.w600,
            color: isMixed ? AppColors.onWarningBackground : s.accent.d,
          ),
        ),
      );
}
