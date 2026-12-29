import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prescriptions/prescriptions.dart' show PrescribedItem;
import 'package:profile/profile.dart' show AllergySeverity, CareProviderType;
import 'package:records/records.dart' show RecordType;

import '../../app_state.dart';
import '../../screens/care_team_screen.dart' show careTypeLabel;
import '../../screens/records_screen.dart' show recordTypeLabelOne;
import '../../storage_target.dart';
import '../../widgets/storage_overview.dart' show formatBytes;
import '../own_sync_controller.dart';
import '../own_sync_files.dart';
import '../own_sync_ports.dart';
import 'own_sync_attention_card.dart';
import 'own_sync_measure_words.dart';
import 'own_sync_people.dart';
import 'own_sync_plan_words.dart';
import 'own_sync_told_apart.dart';
import 'own_sync_words.dart';

/// What an item is called on this phone, or when it is of, for the questions
/// about it.
// ignore: specify_nonobvious_property_types, the family's type is not exported
final _itemNameProvider =
    FutureProvider.autoDispose.family<String?, ({String entity, String itemId})>((ref, key) async {
  ref.watch(dataRevisionProvider);
  final title = _titles[key.entity];
  if (title == null) return null;
  final rows = await ref.watch(appDatabaseProvider).customSelect(
    'SELECT ${title.column} AS title FROM ${title.table} WHERE id = ?',
    variables: [Variable.withString(key.itemId)],
  ).get();
  return rows.firstOrNull?.readNullable<String>('title');
});

/// The medicine as it is on this phone, for the questions about it.
// ignore: specify_nonobvious_property_types, the family's type is not exported
final _planHereProvider =
    FutureProvider.autoDispose.family<Map<String, Object?>?, ({String entity, String itemId})>((ref, key) async {
  ref.watch(dataRevisionProvider);
  if (key.entity != _medicine) return null;
  final rows = await ref.watch(appDatabaseProvider).customSelect(
    'SELECT name, dose_amount, schedule_type, schedule_config, start_date, end_date, is_controlled, notes '
    'FROM medications WHERE id = ?',
    variables: [Variable.withString(key.itemId)],
  ).get();
  return rows.firstOrNull?.data;
});

/// The photo records whose file is on this phone, when it is about a check-in.
// ignore: specify_nonobvious_property_types, the family's type is not exported
final _photosHereProvider =
    FutureProvider.autoDispose.family<Set<String>, ({String entity, String itemId})>((ref, key) async {
  ref.watch(dataRevisionProvider);
  if (key.entity != _checkIn) return const {};
  final rows = await ref
      .watch(appDatabaseProvider)
      .customSelect("SELECT id, file_path FROM health_record WHERE source = 'check-in' AND file_path IS NOT NULL")
      .get();
  final standings = await Future.wait(
    rows.map(
      (r) async => (
        id: r.read<String>('id'),
        standing: await ref.watch(fileStandingProvider(r.read<String>('file_path')).future),
      ),
    ),
  );
  return standings.where((r) => r.standing?.isHere ?? true).map((r) => r.id).toSet();
});

/// The contents of files that are on this phone; null where that is not known.
final FutureProvider<Set<String>?> _filesHereProvider = FutureProvider.autoDispose((ref) async {
  ref.watch(dataRevisionProvider);
  final ports = ref.watch(ownSyncPortsProvider);
  final userId = ref.watch(currentUserIdProvider)?.value;
  if (ports == null || userId == null) return null;
  return syncedFilesHere(ref.watch(appDatabaseProvider), userId: userId, vault: ports.files);
});

/// Where the name or the date of an item is, among the kinds that sync.
const Map<String, ({String table, String column})> _titles = {
  'allergy': (table: 'allergy', column: 'name'),
  'chronic_condition': (table: 'chronic_condition', column: 'name'),
  'emergency_contact': (table: 'emergency_contact', column: 'name'),
  'care_provider': (table: 'care_provider', column: 'name'),
  _checkIn: (table: _checkIn, column: 'recorded_at'),
  _reading: (table: _checkIn, column: 'recorded_at'),
  _growth: (table: _growth, column: 'measured_on'),
  'pregnancy_item': (table: 'pregnancy_item', column: 'title'),
  'health_record': (table: 'health_record', column: 'title'),
  'prescription': (table: 'prescription', column: "COALESCE(NULLIF(title, ''), clinician)"),
  _medicine: (table: 'medications', column: 'name'),
};
const _medicine = 'medication';
const _checkIn = 'check_in';
const _reading = 'check_in_vitals';
const _growth = 'growth_entry';

/// What is about the person as a whole: it has no name of its own.
const _details = {'profile_card', 'profile_medical', 'account_details'};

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
    final title = _titleOf(context, ref.watch(_itemNameProvider(review.key)).value);
    final name = _nameOf(title, ref.watch(ownSyncPeopleProvider));
    final id = 'review.${review.key.itemId}';
    final planHere = ref.watch(_planHereProvider(review.key)).value;
    if (planHere != null && review.deletedAt == null) {
      return _MedicineReview(s: s, id: id, name: name, review: review, here: planHere, whenOf: _whenOf);
    }
    if (review.deletedAt != null) {
      return OwnSyncAttentionCard(
        s: s,
        id: id,
        icon: LucideIcons.gitCompare,
        title: t.rv_title,
        // What "keep" keeps.
        body: [
          t.rv_deleted(name),
          if (planHere != null) s.planWords(planHere, weekdays: _weekdaysOf(context)).join('\n'),
        ].join('\n\n'),
        answers: [
          (id: 'keep', label: t.rv_keep, onTap: () => controller.answerDeletion(review, keep: true)),
          (id: 'delete', label: t.rv_delete, onTap: () => controller.answerDeletion(review, keep: false)),
        ],
      );
    }
    final photosHere = ref.watch(_photosHereProvider(review.key)).value ?? const {};
    final filesHere = ref.watch(_filesHereProvider).value;
    // One group at a time: the next question follows its answer.
    final MapEntry(key: group, value: versions) = review.versions.entries.first;
    final labels = toldApart(
      versions.map((v) => _describe(context, v, versions, photosHere, filesHere)).toList(),
      [
        (i) => switch (versions[i].isFromHere) { null => null, true => t.rv_from_here, false => t.rv_from_there },
        (i) => _momentOf(context, versions[i].changedAt) ?? t.rv_before,
      ],
    );
    return OwnSyncAttentionCard(
      s: s,
      id: id,
      icon: LucideIcons.gitCompare,
      title: t.rv_title,
      wrapsAnswers: true,
      body: [
        t.rv_differs(name),
        if (_fieldOf(group) case final field?) '$field:',
      ].join('\n'),
      answers: versions.indexed
          .map(
            (v) => (
              id: '${v.$1}',
              label: labels[v.$1],
              onTap: () => controller.answerReview(review, {group: v.$2}),
            ),
          )
          .toList(),
      notes: {for (final (i, v) in versions.indexed) '$i': _whenOf(v)},
    );
  }

  /// A name, or what has none by its time: "The reading of 3 May, 9:00 AM".
  String? _titleOf(BuildContext context, String? stored) {
    final t = s.strings.own_sync;
    final at = _momentOf(context, stored);
    return switch (review.key.entity) {
      _checkIn when at != null => t.rv_check_in(at),
      _reading when at != null => t.rv_reading(at),
      _growth when stored != null => t.rv_measure(_day(stored) ?? stored),
      _checkIn || _reading => null,
      _ => stored,
    };
  }

  /// "3 May, 9:00 AM", by this phone's clock.
  String? _momentOf(BuildContext context, Object? stored) {
    final at = _timeOf(stored)?.toLocal();
    if (at == null) return null;
    final time = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(at));
    return '${s.syncDay(at)}${s.strings.own_sync.comma}${s.isolate(time)}';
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

  /// Null for a group that is several fields: its answers name them.
  String? _fieldOf(String group) {
    try {
      return s.strings.own_sync.rv_fields[group] as String?;
    } on Exception {
      // i69n throws for a text it does not have.
      return null;
    }
  }

  /// "3 May · in use now".
  String _whenOf(ReviewVersion version) {
    final t = s.strings.own_sync;
    return [
      switch (version.changedAt) { final at? => s.syncDay(at), null => t.rv_before },
      if (version.isInUse) t.rv_in_use,
    ].join(' · ');
  }

  /// What [version] says, with what the others do not say first.
  String _describe(
    BuildContext context,
    ReviewVersion version,
    List<ReviewVersion> all,
    Set<String> photosHere,
    Set<String>? filesHere,
  ) {
    final said = all.map((v) => _partsOf(context, v, all, photosHere, filesHere).toSet());
    final parts = _partsOf(context, version, all, photosHere, filesHere)
        .groupListsBy((part) => said.every((words) => words.contains(part)));
    final words = [...?parts[false], ...?parts[true]];
    final t = s.strings.own_sync;
    return words.isEmpty ? t.rv_empty : words.join(t.comma);
  }

  Iterable<String> _partsOf(
    BuildContext context,
    ReviewVersion version,
    List<ReviewVersion> all,
    Set<String> photosHere,
    Set<String>? filesHere,
  ) {
    // The time only where it is what differs.
    bool differs(String column) => all.map((v) => v.value[column]).toSet().length > 1;
    return switch (review.key.entity) {
      _reading => [
          if (differs('recorded_at')) _momentOf(context, version.value['recorded_at']),
          ...s.readingWords(version.value),
        ].nonNulls,
      _checkIn => [
          if (differs('recorded_at')) _momentOf(context, version.value['recorded_at']),
          ...s.checkInWords(version.value, hasPhotoHere: photosHere.contains),
        ].nonNulls,
      _growth =>
        [if (differs('measured_on')) _day(version.value['measured_on']), ...s.growthWords(version.value)].nonNulls,
      _ => version.value.entries
          .where((f) => f.key != 'source' || differs('source') || version.value.length == 1)
          .map((f) => _words(context, f, version, all, filesHere))
          .nonNulls,
    };
  }

  /// A stored value the way the app shows it.
  String? _words(
    BuildContext context,
    MapEntry<String, Object?> field,
    ReviewVersion version,
    List<ReviewVersion> all,
    Set<String>? filesHere,
  ) {
    final t = s.strings.own_sync;
    final lang = s.lang.value;
    return switch ((field.key, field.value)) {
      (_, null || '') => null,
      // Its name may be one the app made up. Its date is above it.
      ('file', final Map<Object?, Object?> file) => [
          switch (filesHere?.contains(file['hash']) ?? version.isFromHere) {
            null => t.rv_file,
            true => t.rv_file_here,
            false => t.rv_file_there,
          },
          if (file['size'] case final int size) formatBytes(s.strings.storage, size),
        ].join(t.comma),
      ('tags' || 'items', final String v) => _listed(v),
      ('source', 'self') => t.you,
      ('pages', final v) => '$v ${s.strings.common.pages}',
      ('file_type' || 'attachment_kind', final String v) => switch (v.toLowerCase()) {
          'image' => s.strings.records.rec_kind_image,
          'url' => s.strings.records.att_src_url,
          _ => v.toUpperCase(),
        },
      ('severity', final String v) => AllergySeverity.fromWire(v)?.labelForLang(lang) ?? v,
      ('type', final String v) when review.key.entity == 'health_record' =>
        recordTypeLabelOne(s, RecordType.values.byName(v)),
      ('type', final String v) => careTypeLabel(s.strings.care, CareProviderType.fromId(v)),
      ('relation' || 'relationship', final String v) => Relationship.tryFromCode(v)?.label(kCatalog, locale: lang) ?? v,
      ('sex' || 'gender', 'female') => s.strings.family.sex_female,
      ('sex' || 'gender', 'male') => s.strings.family.sex_male,
      ('is_primary' || 'is_controlled_substance', final v) => v == 1 ? t.rv_yes : t.rv_no,
      ('created_at' || 'date_of_birth' || 'recorded_on' || 'taken_at' || 'issued_at' || 'valid_until', final v) =>
        _dateOf(context, field.key, v, all),
      // Which rows belong to it says nothing in words.
      (_, List()) => null,
      (_, final v) => '$v',
    };
  }

  /// A day, and the time as well when the versions are of the same day.
  String _dateOf(BuildContext context, String column, Object? value, List<ReviewVersion> all) {
    final values = all.map((v) => v.value[column]).toSet();
    final isDayEnough = values.map(_day).toSet().length == values.length;
    return (isDayEnough ? _day(value) : _momentOf(context, value)) ?? '$value';
  }

  /// Tags, or the medicines of a prescription, each with its dose and note.
  String? _listed(String json) {
    final all = switch (jsonDecode(json)) {
      final List<Object?> all => all.map(
          (e) => switch (e) {
            {'name': String()} => _prescribed(PrescribedItem.fromJson(e.cast())),
            _ => '$e',
          },
        ),
      _ => const <String>[],
    };
    return all.isEmpty ? null : all.join(s.strings.own_sync.comma);
  }

  /// "Inventol 5 mg (after food)".
  String _prescribed(PrescribedItem item) => [
        item.name,
        if (item.dose case final dose? when dose.isNotEmpty) isolatedParts(dose, s.dir),
        if (item.notes case final note? when note.isNotEmpty) '($note)',
      ].join(' ');

  String? _day(Object? value) => switch (_timeOf(value)) { null => null, final at => s.syncDay(at) };

  static DateTime? _timeOf(Object? stored) => switch (stored) {
        final DateTime at => at,
        final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
        _ => DateTime.tryParse('$stored'),
      };
}

List<String> _weekdaysOf(BuildContext context) => coreMessagesOf(context).calendar_weekdays_full.split('|');

/// Two versions of a medicine: each plan in full, with the note that was
/// written for it. The answer takes both.
class _MedicineReview extends ConsumerWidget {
  const _MedicineReview({
    required this.s,
    required this.id,
    required this.name,
    required this.review,
    required this.here,
    required this.whenOf,
  });

  final PatientAppState s;
  final String id;
  final String name;
  final SyncReview review;

  /// The medicine as it is on this phone.
  final Map<String, Object?> here;
  final String Function(ReviewVersion version) whenOf;

  /// One answer for each version of the plan, or of the note where only that
  /// differs. A note goes with the plan of the phone that wrote it.
  Iterable<Map<String, ReviewVersion>> get _answers {
    final notes = review.versions['notes'] ?? const [];
    final plans = review.versions['plan'];
    if (plans == null) return notes.map((n) => {'notes': n});
    return plans.map((plan) {
      final note = notes.where((n) => n.stamp.phone == plan.stamp.phone).firstOrNull ??
          notes.where((n) => n.isInUse).firstOrNull;
      return {'plan': plan, if (note != null) 'notes': note};
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = s.strings.own_sync;
    final weekdays = _weekdaysOf(context);
    final answers = _answers.toList();
    final plans = answers
        .map(
          (use) => {
            ...here,
            ...use.values.fold(const <String, Object?>{}, (all, v) => {...all, ...v.value}),
          },
        )
        .toList();
    final labels = toldApart(
      plans.map((plan) => s.planWords(plan, weekdays: weekdays).join('\n')).toList(),
      [
        (i) => switch (answers[i].values.first.isFromHere) {
              null => null,
              true => t.rv_from_here,
              false => t.rv_from_there,
            },
      ],
    );
    return OwnSyncAttentionCard(
      s: s,
      id: id,
      icon: LucideIcons.gitCompare,
      title: t.rv_title,
      wrapsAnswers: true,
      body: [t.rv_differs(name), t.rv_what(s.planDifferences(plans))].join('\n'),
      answers: answers.indexed
          .map(
            (a) => (
              id: '${a.$1}',
              label: labels[a.$1],
              onTap: () => ref.read(ownSyncProvider.notifier).answerReview(review, a.$2),
            ),
          )
          .toList(),
      notes: {for (final (i, use) in answers.indexed) '$i': whenOf(use.values.first)},
    );
  }
}
