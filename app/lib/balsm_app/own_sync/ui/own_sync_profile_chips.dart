import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../kit.dart';
import '../own_sync.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';
import 'own_sync_people.dart';

/// "For whom": All profiles, or one or more people. Scrolls sideways, and a
/// picked chip scrolls into view.
class OwnSyncProfileChips extends ConsumerWidget {
  const OwnSyncProfileChips({required this.s, required this.picked, required this.onChanged, super.key});

  final PatientAppState s;

  /// The ids in the cloud; empty: All profiles.
  final Set<String> picked;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = s.strings.own_sync;
    final sync = ref.watch(ownSyncProvider);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: t.for_whom,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _Chip(
              s: s,
              id: 'all',
              label: t.all_profiles,
              isPicked: picked.isEmpty,
              onTap: () => onChanged(const {}),
              lead: Icon(LucideIcons.users, size: 15, color: picked.isEmpty ? s.accent.d : AppColors.textSecondary),
            ),
            ...ref.watch(ownSyncPeopleProvider).map(
                  (p) => _Chip(
                    s: s,
                    id: p.profile,
                    label: p.called(s),
                    isPicked: picked.contains(p.cloudId),
                    hasOwn: _hasOwn(sync, p),
                    onTap: () => onChanged(
                      picked.contains(p.cloudId) ? picked.difference({p.cloudId}) : {...picked, p.cloudId},
                    ),
                    lead: _Face(s: s, initials: accountInitials(p.called(s)), isPicked: picked.contains(p.cloudId)),
                    isPerson: true,
                  ),
                ),
          ],
        ),
      ),
    );
  }

  /// Someone who waits to be asked has made no choice.
  static bool _hasOwn(OwnSync sync, OwnSyncPerson p) => !p.needsAgreement && OwnSyncChoices.hasOwn(sync, p.cloudId);
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.s,
    required this.id,
    required this.label,
    required this.isPicked,
    required this.onTap,
    required this.lead,
    this.hasOwn = false,
    this.isPerson = false,
  });
  final PatientAppState s;
  final String id;
  final String label;
  final bool isPicked;
  final bool hasOwn;
  final bool isPerson;
  final VoidCallback onTap;
  final Widget lead;

  void _pick(BuildContext context) {
    onTap();
    Scrollable.ensureVisible(
      context,
      alignment: 0.5,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fast,
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Semantics(
          identifier: 'ownSync.for.$id',
          container: true,
          button: true,
          selected: isPicked,
          label: hasOwn ? '$label, ${s.strings.own_sync.own_choice_a11y}' : label,
          onTap: () => _pick(context),
          excludeSemantics: true,
          child: MinTapTarget(
            child: Pressable(
              onTap: () => _pick(context),
              child: Container(
                constraints: const BoxConstraints(minHeight: 34),
                padding: isPerson
                    ? const EdgeInsetsDirectional.fromSTEB(4, 3, 12, 3)
                    : const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 3),
                decoration: BoxDecoration(
                  color: isPicked ? s.accent.bg : AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: isPicked ? s.accent.main : ContrastPalette.of(context).ink(AppColors.border),
                    width: isPicked ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    lead,
                    const SizedBox(width: 7),
                    Text(
                      label,
                      style: Typo.bodySm(ar: s.rtl).copyWith(
                        fontWeight: FontWeight.w600,
                        color: isPicked ? s.accent.d : AppColors.textPrimary,
                      ),
                    ),
                    if (hasOwn) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: s.accent.main, shape: BoxShape.circle),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// The initials, or a check once picked.
class _Face extends StatelessWidget {
  const _Face({required this.s, required this.initials, required this.isPicked});
  final PatientAppState s;
  final String initials;
  final bool isPicked;

  @override
  Widget build(BuildContext context) => Avatar(
        initials: initials,
        size: 26,
        fontSize: FontSizes.eyebrow,
        color: isPicked ? s.accent.main : AppColors.hueMintInk,
        ar: s.rtl,
        child: isPicked ? const Icon(LucideIcons.check, size: 14, color: AppColors.white) : null,
      );
}
