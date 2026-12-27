import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../own_sync_controller.dart';
import 'own_sync_attention_card.dart';
import 'own_sync_words.dart';

/// What an item is called on this phone, for the questions about it.
// ignore: specify_nonobvious_property_types, the family's type is not exported
final _itemNameProvider =
    FutureProvider.autoDispose.family<String?, ({String entity, String itemId})>((ref, key) async {
  ref.watch(dataRevisionProvider);
  if (!_named.contains(key.entity)) return null;
  final rows = await ref.watch(appDatabaseProvider).customSelect(
    'SELECT name FROM ${key.entity} WHERE id = ?',
    variables: [Variable.withString(key.itemId)],
  ).get();
  return rows.firstOrNull?.readNullable<String>('name');
});

/// The tables whose rows have a name, among the kinds that sync.
const _named = {'allergy', 'chronic_condition', 'emergency_contact', 'care_provider'};

/// "Changed on two phones": deleted on one and changed on the other, or two
/// versions of which nothing says which is right.
class OwnSyncReviewCard extends ConsumerWidget {
  const OwnSyncReviewCard({required this.s, required this.review, super.key});
  final PatientAppState s;
  final SyncReview review;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = s.strings.own_sync;
    final controller = ref.read(ownSyncProvider.notifier);
    final name = ref.watch(_itemNameProvider(review.key)).value ?? t.rv_item;
    final id = 'review.${review.key.itemId}';
    if (review.deletedAt != null) {
      return OwnSyncAttentionCard(
        s: s,
        id: id,
        icon: LucideIcons.gitCompare,
        title: t.rv_title,
        body: t.rv_deleted(name),
        answers: [
          (id: 'keep', label: t.rv_keep, onTap: () => controller.answerDeletion(review, keep: true)),
          (id: 'delete', label: t.rv_delete, onTap: () => controller.answerDeletion(review, keep: false)),
        ],
      );
    }
    // One group at a time: the next question follows its answer.
    final MapEntry(key: group, value: versions) = review.versions.entries.first;
    return OwnSyncAttentionCard(
      s: s,
      id: id,
      icon: LucideIcons.gitCompare,
      title: t.rv_title,
      body: t.rv_differs(name),
      answers: versions.indexed
          .map(
            (v) => (
              id: '${v.$1}',
              label: _describe(v.$2),
              onTap: () => controller.answerReview(review, {group: v.$2}),
            ),
          )
          .toList(),
    );
  }

  /// "Mild · 3 May · in use now".
  String _describe(ReviewVersion version) {
    final t = s.strings.own_sync;
    final at = version.changedAt;
    return [
      version.value.values.nonNulls.map((v) => '$v').join(', '),
      if (at == null) t.rv_before else s.syncDay(at),
      if (version.isInUse) t.rv_in_use,
    ].where((p) => p.isNotEmpty).join(' · ');
  }
}
