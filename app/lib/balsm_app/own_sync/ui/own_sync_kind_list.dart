import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// Every kind of data with where it is for [people] and how it stands
/// (`storage.jsx` KindLocList). Tapped, [onOpen] opens its editor.
class OwnSyncKindList extends ConsumerWidget {
  const OwnSyncKindList({required this.s, required this.onOpen, super.key, this.people = const []});
  final PatientAppState s;
  final List<OwnSyncPerson> people;
  final ValueChanged<DataCategory> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backup = ref.watch(syncStatusProvider);
    final choices = OwnSyncChoices(ref.watch(ownSyncProvider), profiles: people.cloudIds);
    final names = people.names(s);
    final everyone = ref.watch(ownSyncPeopleProvider);
    final isWaiting = people.any((p) => p.needsAgreement) && choices.sync.isOn;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: DataCategory.values
            .map(
              (kind) => _KindRow(
                s: s,
                kind: kind,
                line: s.kindLine(kind, backup, choices, names: names, everyone: everyone),
                badge: switch (null) {
                  _ when !kind.canOwnSync => null,
                  _ when isWaiting => _Badge.waiting,
                  _ when choices.isMixed(kind.syncKind) => _Badge.mixed,
                  _ when choices.isOwn(kind.syncKind) => _Badge.own,
                  _ => null,
                },
                places: {
                  ...syncTargetsFor(kind, s, backup),
                  if (kind.canOwnSync) ...choices.cloudsOf(kind.syncKind),
                }.toList(),
                onOpen: () => onOpen(kind),
              ),
            )
            .toList(),
      ),
    );
  }
}

enum _Badge { own, mixed, waiting }

class _KindRow extends StatelessWidget {
  const _KindRow({
    required this.s,
    required this.kind,
    required this.line,
    required this.badge,
    required this.places,
    required this.onOpen,
  });
  final PatientAppState s;
  final DataCategory kind;
  final String line;
  final _Badge? badge;
  final List<StorageTarget> places;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final title = kind.label(s.strings.storage);
    final badgeText = switch (badge) {
      _Badge.own => t.own_choice,
      _Badge.mixed => t.mixed,
      _Badge.waiting => t.st_agreement,
      null => null,
    };
    return Semantics(
      identifier: 'storage.category.${kind.id}',
      container: true,
      button: true,
      label: [title, badgeText, line].nonNulls.join(', '),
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
              border: kind == DataCategory.values.first ? null : const Border(top: BorderSide(color: AppColors.ink100)),
            ),
            child: Row(
              children: [
                Icon(categoryIcon(kind), size: 18, color: ContrastPalette.of(context).textTertiary),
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
                          if (badgeText != null) _BadgePill(s: s, text: badgeText, isMixed: badge != _Badge.own),
                        ],
                      ),
                      Text(line, style: Typo.metaOf(context, ar: s.rtl)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                LocIcons(targets: places),
                const SizedBox(width: 6),
                const Chevron(),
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
