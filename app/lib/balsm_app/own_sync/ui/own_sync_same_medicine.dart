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

typedef _Same = ({List<Medication> medicines, _Question question});

enum _Question {
  /// Several of the same name run.
  twice,

  /// Two phones each kept another one.
  keptDifferently,

  /// One phone stopped the one that the other had kept: none runs.
  noneRunning,
}

/// Medicines that have the same name, each group once: active ones, until the
/// patient said that they are to stay, and those of which two phones each kept
/// another one, or one stopped what the other kept. Two phones that both had
/// the medicine typed in have it twice after they are joined.
// ignore: specify_nonobvious_property_types, the provider's type is not exported
final _sameMedicinesProvider = FutureProvider.autoDispose<List<_Same>>((ref) async {
  if (!ref.watch(dosesSyncProvider)) return const [];
  final prefs = ref.watch(ownSyncPortsProvider)?.prefs;
  final all = await ref.watch(medicationListProvider.future);
  final kept = await prefs?.sameKept() ?? const {};
  final same = SameMedicine(all);
  return [
    ...same.noneRunning.map((group) => (medicines: group, question: _Question.noneRunning)),
    ...same.undecided.map((group) => (medicines: group, question: _Question.keptDifferently)),
    ...sameNamed(all.where((m) => !m.isExpired()))
        .where((group) => !kept.contains(_idsOf(group)))
        .map((group) => (medicines: group, question: _Question.twice)),
  ];
});

String _idsOf(List<Medication> group) => group.map((m) => m.id.value).sorted().join('+');

/// "The same medicine twice?": all of its plans, and which one to keep.
/// Nothing is merged or stopped without the answer. "Is this medicine
/// stopped?": when none of them runs any more; none is started without it.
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

  Future<void> _putBack(BuildContext context, WidgetRef ref, List<Medication> group, Medication chosen) async {
    final done = s.strings.own_sync.md_none_back_done(chosen.name);
    await ref.read(keepMedicationUseCaseProvider).only(chosen, group: group);
    if (context.mounted) ScreenReader.announce(context, done);
    onKeep();
  }

  Future<void> _keepNone(BuildContext context, WidgetRef ref, List<Medication> group) async {
    final done = s.strings.own_sync.md_none_yes_done(group.first.name);
    await ref.read(keepMedicationUseCaseProvider).none(group);
    if (context.mounted) ScreenReader.announce(context, done);
    ref.invalidate(_sameMedicinesProvider);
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
    String planOf(Medication m) => s.planWords(planOfMedicine(m), weekdays: weekdays).join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: groups
          .map(
            (same) => Padding(
              padding: margin,
              child: switch (same) {
                (:final medicines, question: _Question.noneRunning) => OwnSyncAttentionCard(
                    s: s,
                    id: 'none.${medicines.first.id.value}',
                    title: t.md_none_t,
                    body: t.md_none_b(medicines.first.name),
                    wrapsAnswers: true,
                    notes: Map.fromEntries(medicines.map((m) => MapEntry(m.id.value, t.md_none_back))),
                    answers: [
                      ...medicines.where((m) => !m.isExpired()).map(
                            (m) => (
                              id: m.id.value,
                              label: planOf(m),
                              onTap: () => _putBack(context, ref, medicines, m),
                            ),
                          ),
                      (id: 'yes', label: t.md_none_yes, onTap: () => _keepNone(context, ref, medicines)),
                    ],
                  ),
                (:final medicines, :final question) => OwnSyncAttentionCard(
                    s: s,
                    id: 'same.${medicines.first.id.value}',
                    icon: LucideIcons.copy,
                    title: t.md_same_t,
                    body: question == _Question.keptDifferently
                        ? t.md_same_both(medicines.first.name)
                        : t.md_same_b(medicines.first.name),
                    wrapsAnswers: true,
                    notes: Map.fromEntries(medicines.map((m) => MapEntry(m.id.value, t.md_same_keep))),
                    answers: [
                      ...medicines.map(
                        (m) => (id: m.id.value, label: planOf(m), onTap: () => _keep(ref, medicines, m)),
                      ),
                      (id: 'all', label: t.md_same_all, onTap: () => _keepAll(ref, medicines)),
                    ],
                  ),
              },
            ),
          )
          .toList(),
    );
  }
}
