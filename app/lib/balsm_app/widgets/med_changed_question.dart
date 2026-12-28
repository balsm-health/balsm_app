import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';

import '../app_state.dart';
import '../own_sync/ui/own_sync_attention_card.dart';
import '../own_sync/ui/own_sync_plan_words.dart';

/// The medicine changed, or was stopped, while its form was open here: both
/// plans in full, and which of them is right.
class MedChangedQuestion extends StatelessWidget {
  const MedChangedQuestion({
    required this.s,
    required this.question,
    required this.onStored,
    required this.onMine,
    super.key,
  });

  final PatientAppState s;
  final MedicationEditQuestion question;

  /// What is saved now stays; what was typed is dropped.
  final Future<void> Function() onStored;

  /// What was typed takes its place.
  final Future<void> Function() onMine;

  static String titleOf(PatientAppState s, MedicationEditQuestion question) =>
      question.isStopped ? s.strings.meds.med_stopped_t : s.strings.meds.med_changed_t;

  @override
  Widget build(BuildContext context) {
    final m = s.strings.meds;
    final weekdays = coreMessagesOf(context).calendar_weekdays_full.split('|');
    final mine = planOfMedicine(question.mine);
    final stored = question.stored == null ? null : planOfMedicine(question.stored!);
    final name = question.stored?.name ?? question.mine.name;
    String words(Map<String, Object?> plan) => s.planWords(plan, weekdays: weekdays).join('\n');
    return OwnSyncAttentionCard(
      s: s,
      id: 'medChanged',
      icon: LucideIcons.gitCompare,
      title: titleOf(s, question),
      wrapsAnswers: true,
      body: [
        if (question.isStopped) m.med_stopped_b(name) else m.med_changed_b(name),
        if (stored != null) s.strings.own_sync.rv_what(s.planDifferences([stored, mine])),
      ].join('\n'),
      notes: {'stored': m.med_as_stored, 'mine': m.med_as_typed},
      answers: [
        (
          id: 'stored',
          label: [if (question.isStopped) m.med_leave_stopped, if (stored != null) words(stored)].join('\n'),
          onTap: onStored,
        ),
        (
          id: 'mine',
          label: [if (question.isStopped) m.med_still_taken, words(mine)].join('\n'),
          onTap: onMine,
        ),
      ],
    );
  }
}
