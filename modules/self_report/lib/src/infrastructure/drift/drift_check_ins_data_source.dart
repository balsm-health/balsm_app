import 'dart:async';

import 'package:core/core.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/ports/check_ins_data_source.dart';
import '../../domain/aggregates/check_in.dart';
import '../../domain/value_objects/body_region.dart';
import '../../domain/value_objects/body_tissue.dart';
import '../../domain/value_objects/ids.dart';
import '../../domain/value_objects/mood.dart';
import '../../domain/value_objects/pain_level.dart';
import '../../domain/value_objects/pain_site.dart';
import '../../domain/value_objects/symptom.dart';
import '../../domain/value_objects/symptom_detail.dart';
import '../../domain/value_objects/vitals.dart';

/// `check_in.mood` is `INTEGER NOT NULL` and [Mood] is a 1–5 scale, so 0 is the
/// on-disk marker for "no mood reported" ([CheckIn.mood] `== null`). Confined to
/// this data source — the domain only ever sees a real score or null.
const _moodNotReported = 0;

/// Rows of a child table, by the check-in they belong to.
typedef _Children = Map<String, List<QueryRow>>;

/// Drift-backed [CheckInsDataSource]. PHI lives on-device only (SQLCipher).
///
/// Partitions on `health_profile_id`. `scope == null` resolves the ACTIVE
/// profile from [activeProfile] (bound to core's `currentProfileIdProvider`);
/// no active profile → mutations throw [NoActiveProfileException], reads
/// return empty. Check-ins are immutable — [put] inserts; [delete] removes an
/// erroneous entry (child rows cascade).
class DriftCheckInsDataSource extends CheckInsDataSource {
  DriftCheckInsDataSource(this._db, this.activeProfile) : _history = EntryProvenanceStore(_db, 'check_in');

  final AppDatabase _db;

  /// Append-only history of who else added, edited or shared each check-in.
  final EntryProvenanceStore _history;
  final HealthProfileId? Function() activeProfile;

  final _changes = StreamController<void>.broadcast();
  void _notifyChanged() {
    if (!_changes.isClosed) _changes.add(null);
  }

  HealthProfileId? _resolve(HealthProfileId? scope) => scope ?? activeProfile();

  HealthProfileId _require(HealthProfileId? scope) {
    final p = _resolve(scope);
    if (p == null) throw const NoActiveProfileException();
    return p;
  }

  // ── Reads ────────────────────────────────────────────────────────────────

  @override
  Future<CheckIn?> find(CheckInId key, {HealthProfileId? scope}) async {
    final p = _resolve(scope);
    if (p == null) return null;
    final rows = await _db.customSelect(
      'SELECT * FROM check_in WHERE id = ? AND health_profile_id = ? LIMIT 1',
      variables: [Variable<String>(key.value), Variable<String>(p.value)],
    ).get();
    if (rows.isEmpty) return null;
    final (:symptoms, :regions) = await _childrenOf('c.id = ?', key.value);
    return _hydrate(
      rows.first.data,
      await _history.historyOf(key.value, p),
      symptoms: symptoms[key.value] ?? const [],
      regions: regions[key.value] ?? const [],
    );
  }

  @override
  Future<List<CheckIn>> findAll({HealthProfileId? scope}) async {
    final p = _resolve(scope);
    if (p == null) return const [];
    final rows = await _db.customSelect(
      'SELECT * FROM check_in WHERE health_profile_id = ? '
      // Of one moment, the same order on every phone.
      'ORDER BY recorded_at DESC, id',
      variables: [Variable<String>(p.value)],
    ).get();
    final histories = await _history.historiesOf(p);
    final (:symptoms, :regions) = await _childrenOf('c.health_profile_id = ?', p.value);
    return rows.map((r) {
      final id = r.read<String>('id');
      return _hydrate(
        r.data,
        histories[id],
        symptoms: symptoms[id] ?? const [],
        regions: regions[id] ?? const [],
      );
    }).toList();
  }

  @override
  Future<List<CheckIn>> findMany(Iterable<CheckInId> keys, {HealthProfileId? scope}) async {
    final result = <CheckIn>[];
    for (final k in keys) {
      final c = await find(k, scope: scope);
      if (c != null) result.add(c);
    }
    return result;
  }

  @override
  Future<bool> exists(CheckInId key, {HealthProfileId? scope}) async => await find(key, scope: scope) != null;

  // ── Watch ────────────────────────────────────────────────────────────────

  @override
  Stream<CheckIn?> watch(CheckInId key, {HealthProfileId? scope}) {
    final p = _resolve(scope);
    if (p == null) return Stream.value(null);
    return liveRead(_changes.stream, () => find(key, scope: p));
  }

  @override
  Stream<List<CheckIn>> watchAll({HealthProfileId? scope}) {
    final p = _resolve(scope);
    if (p == null) return Stream.value(const []);
    return liveRead(_changes.stream, () => findAll(scope: p));
  }

  // ── Writes ───────────────────────────────────────────────────────────────

  @override
  Future<void> put(CheckInId key, CheckIn value, {HealthProfileId? scope}) async {
    final p = _require(scope);
    final v = value.vitals;
    await _db.transaction(() async {
      await _db.customInsert(
        'INSERT OR REPLACE INTO check_in '
        '(id, health_profile_id, recorded_at, mood, pain_level, note, '
        'photo_record_id, systolic, diastolic, heart_rate, temperature, '
        'weight_kg, spo2, glucose_fasting, glucose_post_meal, glucose_random) '
        'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
        variables: [
          Variable<String>(key.value),
          Variable<String>(p.value),
          Variable<String>(value.recordedAt.toUtc().toIso8601String()),
          Variable<int>(value.mood?.score ?? _moodNotReported),
          Variable<int>(value.painLevel.value),
          Variable<String>(value.note),
          Variable<String>(value.photoRecordId),
          Variable<int>(v.systolic),
          Variable<int>(v.diastolic),
          Variable<int>(v.heartRate),
          Variable<double>(v.temperature),
          Variable<double>(v.weightKg),
          Variable<int>(v.spo2),
          Variable<int>(v.glucoseFasting),
          Variable<int>(v.glucosePostMeal),
          Variable<int>(v.glucoseRandom),
        ],
      );
      // Children: clear then re-insert (idempotent on REPLACE).
      await _db.customUpdate(
        'DELETE FROM check_in_symptom WHERE check_in_id = ?',
        variables: [Variable<String>(key.value)],
        updateKind: UpdateKind.delete,
      );
      await _db.customUpdate(
        'DELETE FROM check_in_pain_region WHERE check_in_id = ?',
        variables: [Variable<String>(key.value)],
        updateKind: UpdateKind.delete,
      );
      for (final s in value.symptoms) {
        final detail = value.symptomDetails[s];
        await _db.customInsert(
          'INSERT INTO check_in_symptom (check_in_id, symptom_id, urine_color, urine_ml, blood) VALUES (?, ?, ?, ?, ?)',
          variables: [
            Variable<String>(key.value),
            Variable<String>(s.id),
            // Nullable columns go in as an untyped null Variable — the typed
            // constructor's bound is non-nullable.
            if (detail?.urineColor == null) const Variable(null) else Variable.withString(detail!.urineColor!.id),
            if (detail?.urineMl == null) const Variable(null) else Variable.withInt(detail!.urineMl!),
            Variable<int>(detail?.blood ?? false ? 1 : 0),
          ],
        );
      }
      for (final site in value.painSites) {
        await _db.customInsert(
          'INSERT INTO check_in_pain_region (check_in_id, region_id, tissue_id) VALUES (?, ?, ?)',
          variables: [
            Variable<String>(key.value),
            Variable<String>(site.region.id),
            Variable<String>(site.tissue.id),
          ],
        );
      }
      await _history.append(key.value, p, value.history);
    });
    _notifyChanged();
  }

  @override
  Future<void> putBulk(Map<CheckInId, CheckIn> values, {HealthProfileId? scope}) async {
    final p = _require(scope);
    for (final e in values.entries) {
      await put(e.key, e.value, scope: p);
    }
  }

  @override
  Future<void> delete(CheckInId key, {HealthProfileId? scope}) async {
    final p = _require(scope);
    await _db.customUpdate(
      'DELETE FROM check_in WHERE id = ? AND health_profile_id = ?',
      variables: [Variable<String>(key.value), Variable<String>(p.value)],
      updateKind: UpdateKind.delete,
    );
    _notifyChanged();
  }

  @override
  Future<void> deleteMany(Iterable<CheckInId> keys, {HealthProfileId? scope}) async {
    for (final k in keys) {
      await delete(k, scope: scope);
    }
  }

  @override
  Future<void> clear({HealthProfileId? scope}) async {
    final p = _resolve(scope);
    if (p == null) return; // idempotent logout cleanup
    await _db.customUpdate(
      'DELETE FROM check_in WHERE health_profile_id = ?',
      variables: [Variable<String>(p.value)],
      updateKind: UpdateKind.delete,
    );
    _notifyChanged();
  }

  @override
  Future<void> clearAll() async {
    await _db.customUpdate('DELETE FROM check_in', updateKind: UpdateKind.delete);
    _notifyChanged();
  }

  // ── Hydration ──────────────────────────────────────────────────────────

  /// The symptoms and marked places of the check-ins [where] picks, read at
  /// once: years of check-ins are read again after every sync.
  Future<({_Children symptoms, _Children regions})> _childrenOf(String where, String value) async {
    Future<_Children> read(String table) async {
      final rows = await _db.customSelect(
        'SELECT x.* FROM $table x JOIN check_in c ON c.id = x.check_in_id WHERE $where',
        variables: [Variable<String>(value)],
      ).get();
      return rows.fold<_Children>({}, (all, r) => all..putIfAbsent(r.read('check_in_id'), () => []).add(r));
    }

    return (symptoms: await read('check_in_symptom'), regions: await read('check_in_pain_region'));
  }

  static CheckIn _hydrate(
    Map<String, dynamic> row,
    EntryHistory? history, {
    required List<QueryRow> symptoms,
    required List<QueryRow> regions,
  }) {
    return CheckIn(
      id: CheckInId.value(row['id'] as String),
      healthProfileId: HealthProfileId.value(row['health_profile_id'] as String),
      recordedAt: DateTime.parse(row['recorded_at'] as String),
      mood: switch (row['mood'] as int) {
        _moodNotReported => null,
        final score => Mood(score),
      },
      painLevel: PainLevel(row['pain_level'] as int),
      painSites: regions
          // Legacy rows predate tissue_id and default to muscle. A pair that no
          // longer resolves (retired location, or one dropped from that layer)
          // is skipped rather than coerced onto a layer it is not on.
          .map(
            (r) => BodyRegion.fromId(
              r.read<String>('region_id'),
              BodyTissue.fromId(r.read<String>('tissue_id')) ?? BodyTissue.muscle,
            ),
          )
          .nonNulls
          .map(PainSite.new)
          .toSet(),
      symptoms: symptoms.map((s) => SymptomId.fromId(s.read<String>('symptom_id'))).nonNulls.toSet(),
      symptomDetails: Map.fromEntries(
        symptoms.expand(
          (s) => switch (SymptomId.fromId(s.read<String>('symptom_id'))) {
            final sym? => switch (_detailOf(s)) {
                final d? when !d.isEmpty => [MapEntry(sym, d)],
                _ => const <MapEntry<SymptomId, SymptomDetail>>[],
              },
            null => const <MapEntry<SymptomId, SymptomDetail>>[],
          },
        ),
      ),
      vitals: Vitals.fromRow(row),
      note: row['note'] as String?,
      photoRecordId: row['photo_record_id'] as String?,
      history: history ?? EntryHistory.none,
    );
  }

  /// Reads the per-symptom observation columns. Older rows predate them, so a
  /// missing column reads as "nothing reported" rather than throwing.
  static SymptomDetail? _detailOf(QueryRow row) {
    final data = row.data;
    if (!data.containsKey('blood')) return null;
    return SymptomDetail(
      urineColor: UrineColor.fromId(data['urine_color'] as String?),
      urineMl: (data['urine_ml'] as num?)?.toInt(),
      blood: (data['blood'] as num?)?.toInt() == 1,
    );
  }
}

/// Bound to the active profile via core's `currentProfileIdProvider`.
final checkInsDataSourceProvider = Provider<CheckInsDataSource>((ref) {
  ref.watch(dataRevisionProvider);
  return DriftCheckInsDataSource(
    ref.watch(appDatabaseProvider),
    () => ref.read(currentProfileIdProvider),
  );
});
