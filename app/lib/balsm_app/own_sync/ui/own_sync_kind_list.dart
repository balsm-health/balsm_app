import 'package:core/core.dart';
import 'package:core/own_sync.dart';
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
import 'own_sync_text_button.dart';
import 'own_sync_words.dart';

/// Every kind of data with where it is for [people] and how it stands
/// (`storage.jsx` KindLocList). Tapped, [onOpen] opens its editor.
class OwnSyncKindList extends ConsumerWidget {
  const OwnSyncKindList({
    required this.s,
    required this.onOpen,
    super.key,
    this.people = const [],
    this.picked,
    this.onPick,
  });
  final PatientAppState s;
  final List<OwnSyncPerson> people;

  final ValueChanged<DataScope> onOpen;

  /// The kinds picked to be changed together, and what is picked next; null:
  /// a tap opens the kind. Without [onPick] there is no "Select".
  final Set<DataCategory>? picked;
  final ValueChanged<Set<DataCategory>?>? onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backup = ref.watch(syncStatusProvider);
    final everyone = ref.watch(ownSyncPeopleProvider);
    final sync = ref.watch(ownSyncProvider);
    final t = s.strings.own_sync;
    _KindRow row(DataCategory kind, {required bool isFirst}) {
      final choices = people.choices(sync);
      final names = people.names(s);
      return _KindRow(
        s: s,
        scope: kind,
        isFirst: isFirst,
        line: switch (null) {
          _ when !kind.canOwnSync => s.kindStatus(kind, backup, null, isSyncing: false),
          _ when choices.isMixed(kind.syncKind) => t.not_same(names),
          _ => s.kindStatus(
              kind,
              backup,
              s.kindStateLine(choices, [kind], everyone: everyone),
              isSyncing: choices.syncingPlaces([kind.syncKind]).isNotEmpty,
            ),
        },
        spoken: s.kindLine(kind, backup, choices, names: names, everyone: everyone),
        badge: switch (null) {
          _ when !kind.canOwnSync => null,
          _ when choices.isMixed(kind.syncKind) => _Badge.mixed,
          _ when choices.isOwn(kind.syncKind) => _Badge.own,
          _ => null,
        },
        places: {
          ...syncTargetsFor(kind, s, backup),
          if (kind.canOwnSync) ...choices.placesOf([kind.syncKind]),
        }.toList(),
        isPicked: picked == null || !kind.canOwnSync ? null : picked!.contains(kind),
        onOpen: switch (picked) {
          null => () => onOpen(kind),
          _ when !kind.canOwnSync => null,
          final picked => () => onPick?.call(
                picked.contains(kind) ? picked.difference({kind}) : {...picked, kind},
              ),
        },
        isLocked: false,
      );
    }

    _KindRow homeRow() {
      const kind = DataCategory.medical;
      final choices = OwnSyncChoices(sync);
      final clouds = choices.placesOf([kind.syncKind]);
      final leaving = clouds.where((c) => choices.movingTo(c, kind.syncKind) != null);
      final home = [...leaving, ...clouds].take(1).toList();
      final state = sync.stateOf(kind.syncKind, choices.settled).state;
      final isHeldUp = state != OwnSyncState.off && state.index < OwnSyncState.syncing.index;
      final what = people.isNotEmpty
          ? t.home_locked
          : [
              t.home_has,
              if (choices.homeCopies.isNotEmpty) t.home_copied,
              // Why it does not sync is never left out.
              if (isHeldUp) s.kindStateLine(choices, [kind], everyone: everyone),
            ].nonNulls.join(' · ');
      return _KindRow(
        s: s,
        scope: HomeCloud.home,
        isFirst: true,
        line: what,
        spoken: [what, s.kindLine(kind, backup, choices, names: '', everyone: everyone)].join(', '),
        badge: null,
        // This device and the home alone (until a move is done, the one it
        // leaves): the line tells of the copies, and next to the backup's
        // cloud it would look like one of many.
        places: home,
        // Set once, for the whole account.
        onOpen: people.isNotEmpty || picked != null ? null : () => onOpen(HomeCloud.home),
        isLocked: people.isNotEmpty,
      );
    }

    final others = DataCategory.values.where((k) => !k.syncKind.isInOneCloud);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupTitle(s: s, text: t.group_home, icon: LucideIcons.house),
        _Group(rows: [homeRow()]),
        const SizedBox(height: 6),
        if (onPick case final onPick?)
          _PickTitle(
            s: s,
            picked: picked,
            kinds: others.where((k) => k.canOwnSync).toSet(),
            onPick: onPick,
          )
        else
          _GroupTitle(s: s, text: t.group_rest),
        _Group(rows: others.map((k) => row(k, isFirst: k == others.first)).toList()),
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle({required this.s, required this.text, this.icon});
  final PatientAppState s;
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = ContrastPalette.of(context).textTertiary;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 4, 6),
      child: Row(
        children: [
          if (icon != null) ...[ExcludeSemantics(child: Icon(icon, size: 12, color: color)), const SizedBox(width: 6)],
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: color)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The title of the records with "Select"; while picking, how many are, and
/// the ways to pick all or stop.
class _PickTitle extends StatelessWidget {
  const _PickTitle({required this.s, required this.picked, required this.kinds, required this.onPick});
  final PatientAppState s;
  final Set<DataCategory>? picked;

  /// All that can be picked.
  final Set<DataCategory> kinds;
  final ValueChanged<Set<DataCategory>?> onPick;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final picked = this.picked;
    final hasAll = picked != null && picked.length == kinds.length;
    final title = Semantics(
      header: true,
      liveRegion: picked != null,
      child: Text(
        picked == null ? t.group_rest : t.pk_count(picked.length, kinds.length),
        style:
            Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: ContrastPalette.of(context).textTertiary),
      ),
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 0, 4),
      child: picked == null
          ? Row(
              children: [
                Expanded(child: title),
                Semantics(
                  identifier: 'ownSync.select',
                  container: true,
                  child: PButton(
                    t.pk_select,
                    icon: LucideIcons.listChecks,
                    size: BtnSize.sm,
                    variant: BtnVariant.secondary,
                    accent: s.accent,
                    ar: s.rtl,
                    onTap: () => onPick(const {}),
                  ),
                ),
              ],
            )
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                title,
                Wrap(
                  spacing: 12,
                  children: [
                    OwnSyncTextButton(
                      s: s,
                      id: 'ownSync.selectAll',
                      label: hasAll ? t.pk_none : t.pk_all,
                      fontSize: FontSizes.bodySm,
                      onTap: () => onPick(hasAll ? const {} : kinds),
                    ),
                    OwnSyncTextButton(
                      s: s,
                      id: 'ownSync.selectCancel',
                      label: t.cl_cancel,
                      fontSize: FontSizes.bodySm,
                      color: AppColors.textSecondary,
                      onTap: () => onPick(null),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.rows});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: rows),
      );
}

enum _Badge { own, mixed }

class _KindRow extends StatelessWidget {
  const _KindRow({
    required this.s,
    required this.scope,
    required this.isFirst,
    required this.line,
    required this.spoken,
    required this.badge,
    required this.places,
    required this.onOpen,
    required this.isLocked,
    this.isPicked,
  });
  final PatientAppState s;
  final DataScope scope;
  final bool isFirst;
  final String line;

  /// [line] for a screen reader, with the places that the icons show.
  final String spoken;
  final _Badge? badge;
  final List<StorageTarget> places;

  /// Opens it, or picks it. Null when there is nothing to choose.
  final VoidCallback? onOpen;

  /// It is changed elsewhere.
  final bool isLocked;

  /// Null while kinds are not picked, or this one cannot be.
  final bool? isPicked;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final title = scope.label(s.strings.storage);
    final badgeText = switch (badge) {
      _Badge.own => t.own_choice,
      _Badge.mixed => t.mixed,
      null => null,
    };
    return Semantics(
      identifier: 'storage.category.${scope.id}',
      container: true,
      button: isPicked == null,
      checked: isPicked,
      enabled: onOpen != null,
      label: [title, badgeText, spoken].nonNulls.join(', '),
      onTap: onOpen,
      excludeSemantics: true,
      child: Material(
        color: isPicked ?? false ? s.accent.bg : Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              border: isFirst ? null : const Border(top: BorderSide(color: AppColors.ink100)),
            ),
            // Nothing to pick here, for now.
            foregroundDecoration: onOpen == null && !isLocked ? const BoxDecoration(color: Color(0x80FFFFFF)) : null,
            child: Row(
              children: [
                Icon(categoryIcon(scope), size: 18, color: ContrastPalette.of(context).textTertiary),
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
                if (isPicked case final isPicked?)
                  _PickBox(s: s, isPicked: isPicked)
                else if (!isLocked)
                  const Chevron()
                else
                  Icon(LucideIcons.lock, size: 14, color: ContrastPalette.of(context).textTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PickBox extends StatelessWidget {
  const _PickBox({required this.s, required this.isPicked});
  final PatientAppState s;
  final bool isPicked;

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: isPicked ? s.accent.d : AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: isPicked ? null : Border.all(color: AppColors.ink500, width: 1.5),
        ),
        child: isPicked ? const Icon(LucideIcons.check, size: 14, color: AppColors.white) : null,
      );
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
