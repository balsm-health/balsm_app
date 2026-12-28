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

typedef _Same = ({List<Medication> medicines, bool isKeptDifferently});

/// Medicines that have the same name, each group once: active ones, until the
/// patient said that they are to stay, and those of which two phones each kept
/// another one. Two phones that both had the medicine typed in have it twice
/// after they are joined.
// ignore: specify_nonobvious_property_types, the provider's type is not exported
final _sameMedicinesProvider = FutureProvider.autoDispose<List<_Same>>((ref) async {
  if (!ref.watch(dosesSyncProvider)) return const [];
  final prefs = ref.watch(ownSyncPortsProvider)?.prefs;
  final all = await ref.watch(medicationListProvider.future);
  final kept = await prefs?.sameKept() ?? const {};
  return [
    ...SameMedicine(all).undecided.map((group) => (medicines: group, isKeptDifferently: true)),
    ...sameNamed(all.where((m) => !m.isExpired()))
        .where((group) => !kept.contains(_idsOf(group)))
        .map((group) => (medicines: group, isKeptDifferently: false)),
  ];
});

String _idsOf(List<Medication> group) => group.map((m) => m.id.value).sorted().join('+');

/// "The same medicine twice?": all of its plans, and which one to keep.
/// Nothing is merged or stopped without the answer.
class OwnSyncSameMedicine extends ConsumerWidget {
  const OwnSyncSameMedicine({required this.s, required this.onKeep, super.key, this.margin = EdgeInsets.zero});
  final PatientAppState s;
  final EdgeInsets margin;

  /// What is running changed.
  final VoidCallback onKeep;

  Future<void> _keep(WidgetRef ref, List<Medication> group, Medication kept) async {
    await ref.read(keepMedicationUseCaseProvider).only(kept, group: group);
    onKeep();
  }

  Future<void> _keepAll(WidgetRef ref, List<Medication> group) async {
    final prefs = ref.read(ownSyncPortsProvider)?.prefs;
    await ref.read(keepMedicationUseCaseProvider).all(group);
    await prefs?.keepSame(_idsOf(group));
    ref.invalidate(_sameMedicinesProvider);
    onKeep();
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
            (same) => Padding(
              padding: margin,
              child: OwnSyncAttentionCard(
                s: s,
                id: 'same.${same.medicines.first.id.value}',
                icon: LucideIcons.copy,
                title: t.md_same_t,
                body: same.isKeptDifferently
                    ? t.md_same_both(same.medicines.first.name)
                    : t.md_same_b(same.medicines.first.name),
                wrapsAnswers: true,
                notes: Map.fromEntries(same.medicines.map((m) => MapEntry(m.id.value, t.md_same_keep))),
                answers: [
                  ...same.medicines.map(
                    (m) => (
                      id: m.id.value,
                      label: s.planWords(planOfMedicine(m), weekdays: weekdays).join('\n'),
                      onTap: () => _keep(ref, same.medicines, m),
                    ),
                  ),
                  (id: 'all', label: t.md_same_all, onTap: () => _keepAll(ref, same.medicines)),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}
