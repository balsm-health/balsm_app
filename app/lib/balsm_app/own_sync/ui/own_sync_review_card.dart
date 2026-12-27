import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:profile/profile.dart' show AllergySeverity, CareProviderType;

import '../../app_state.dart';
import '../../screens/care_team_screen.dart' show careTypeLabel;
import '../../storage_target.dart';
import '../own_sync_controller.dart';
import 'own_sync_attention_card.dart';
import 'own_sync_people.dart';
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

/// What is about the person as a whole: it has no name of its own.
const _details = {'profile_card', 'profile_medical'};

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
    final name = _nameOf(ref.watch(_itemNameProvider(review.key)).value, ref.watch(ownSyncPeopleProvider));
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
      body: [t.rv_differs(name), if (_fieldOf(group) case final field?) '$field:'].join('\n'),
      answers: versions.indexed
          .map(
            (v) => (
              id: '${v.$1}',
              label: _describe(v.$2),
              onTap: () => controller.answerReview(review, {group: v.$2}),
            ),
          )
          .toList(),
      notes: {for (final (i, v) in versions.indexed) '$i': _whenOf(v)},
    );
  }

  /// "Penicillin (Testkid)", "Testkid’s details".
  String _nameOf(String? name, List<OwnSyncPerson> people) {
    final t = s.strings.own_sync;
    final person = people.where((p) => p.cloudId == review.profile).firstOrNull;
    if (_details.contains(review.key.entity)) {
      return person == null || person.isSelf ? t.rv_details_own : t.rv_details(person.called(s));
    }
    final kind = DataCategory.values.where((k) => k.name == review.kind).firstOrNull ?? DataCategory.medical;
    final item = name ?? t.rv_item_in(kind.label(s.strings.storage));
    return person == null ? item : t.rv_whose(item, person.isSelf ? t.you : person.called(s));
  }

  String? _fieldOf(String group) => s.strings.own_sync.rv_fields[group] as String?;

  /// "3 May · in use now".
  String _whenOf(ReviewVersion version) {
    final t = s.strings.own_sync;
    return [
      switch (version.changedAt) { final at? => s.syncDay(at), null => t.rv_before },
      if (version.isInUse) t.rv_in_use,
    ].join(' · ');
  }

  String _describe(ReviewVersion version) {
    final parts = version.value.entries.map(_words).nonNulls;
    return parts.isEmpty ? s.strings.own_sync.rv_empty : parts.join(', ');
  }

  /// A stored value the way the app shows it.
  String? _words(MapEntry<String, Object?> field) {
    final t = s.strings.own_sync;
    final lang = s.lang.value;
    return switch ((field.key, field.value)) {
      (_, null || '') => null,
      ('severity', final String v) => AllergySeverity.fromWire(v)?.labelForLang(lang) ?? v,
      ('type', final String v) => careTypeLabel(s.strings.care, CareProviderType.fromId(v)),
      ('relation' || 'relationship', final String v) => Relationship.tryFromCode(v)?.label(kCatalog, locale: lang) ?? v,
      ('is_primary' || 'is_controlled_substance', final v) => v == 1 ? t.rv_yes : t.rv_no,
      ('created_at' || 'date_of_birth', final v) => _day(v) ?? '$v',
      (_, final v) => '$v',
    };
  }

  String? _day(Object? value) {
    final at = switch (value) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      _ => DateTime.tryParse('$value'),
    };
    return at == null ? null : s.syncDay(at);
  }
}
