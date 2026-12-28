import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';

import '../../app_state.dart';
import '../own_sync_doses.dart';
import '../own_sync_ports.dart';
import 'own_sync_attention_card.dart';
import 'own_sync_plan_words.dart';

/// Active medicines that have the same name, each group once, until the
/// patient said that they are to stay. Two phones that both had the medicine
/// typed in have it twice after they are joined.
// ignore: specify_nonobvious_property_types, the provider's type is not exported
final _sameMedicinesProvider = FutureProvider.autoDispose<List<List<Medication>>>((ref) async {
  if (!ref.watch(dosesSyncProvider)) return const [];
  final prefs = ref.watch(ownSyncPortsProvider)?.prefs;
  final active = (await ref.watch(medicationListProvider.future)).where((m) => !m.isExpired());
  final kept = await prefs?.sameKept() ?? const {};
  return sameNamed(active).where((group) => !kept.contains(_idsOf(group))).toList();
});

String _idsOf(List<Medication> group) => group.map((m) => m.id.value).sorted().join('+');

/// "The same medicine twice?": all of its plans, and which one to keep.
/// Nothing is merged or stopped without the answer.
class OwnSyncSameMedicine extends ConsumerWidget {
  const OwnSyncSameMedicine({required this.s, required this.onKeep, super.key, this.margin = EdgeInsets.zero});
  final PatientAppState s;
  final EdgeInsets margin;

  /// The other ones were stopped.
  final VoidCallback onKeep;

  Future<void> _keep(WidgetRef ref, List<Medication> group, Medication kept) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    final stop = ref.read(deleteMedicationUseCaseProvider(userId));
    await Future.forEach(group.where((m) => m.id != kept.id), (m) => stop(m.id));
    onKeep();
  }

  Future<void> _keepAll(WidgetRef ref, List<Medication> group) async {
    await ref.read(ownSyncPortsProvider)?.prefs.keepSame(_idsOf(group));
    ref.invalidate(_sameMedicinesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = s.strings.own_sync;
    final weekdays = coreMessagesOf(context).calendar_weekdays_full.split('|');
    final groups = ref.watch(_sameMedicinesProvider).value ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: groups
          .map(
            (group) => Padding(
              padding: margin,
              child: OwnSyncAttentionCard(
                s: s,
                id: 'same.${group.first.id.value}',
                icon: LucideIcons.copy,
                title: t.md_same_t,
                body: t.md_same_b(group.first.name),
                wrapsAnswers: true,
                notes: Map.fromEntries(group.map((m) => MapEntry(m.id.value, t.md_same_keep))),
                answers: [
                  ...group.map(
                    (m) => (
                      id: m.id.value,
                      label: s.planWords(planOfMedicine(m), weekdays: weekdays).join('\n'),
                      onTap: () => _keep(ref, group, m),
                    ),
                  ),
                  (id: 'all', label: t.md_same_all, onTap: () => _keepAll(ref, group)),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}
