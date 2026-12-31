import 'sync_entity.dart';
import 'sync_kind.dart';

/// Which tables sync, as what. In the order rows are written on arrival:
/// parents first.
///
/// A new table must be added here or to [kNeverSyncedTables], and a new
/// column of a table here to a group, `localColumns` or `fileColumns`; a test
/// fails until someone has decided.
final List<SyncEntity> kSyncEntities = List.unmodifiable(<SyncEntity>[
  SyncEntity(
    name: 'member_group',
    table: 'member_group',
    kindOf: (_) => SyncKind.groups,
    profileSql: null,
    groups: _fields(['system_key', 'name', 'sort', 'created_at']),
    deletion: DeletionRule.laterActionWins,
    removal: RowRemoval.markDeletedAt,
    dateColumn: 'created_at',
    localColumns: const ['id', 'user_id', 'deleted_at'],
  ),
  SyncEntity(
    name: 'profile_card',
    table: 'health_profile',
    kindOf: (_) => SyncKind.card,
    profileSql: 't.id',
    groups: [
      const SyncGroup('origin', ['kind', 'pregnancy_id']),
      ..._fields(['display_name', 'date_of_birth', 'sex', 'relationship', 'group_id', 'tone', 'sequence']),
      const SyncGroup('status', ['status', 'closed_on']),
    ],
    deletion: DeletionRule.never,
    refs: const {'group_id': RefKind.group},
    dateColumn: 'updated_at',
    localColumns: const ['id', 'user_id', 'is_self', 'updated_at'],
  ),
  SyncEntity(
    name: 'profile_medical',
    table: 'health_profile',
    kindOf: (_) => SyncKind.medical,
    profileSql: 't.id',
    groups: [
      // Two that differ: only the patient can say which is right.
      SyncGroup.field('blood_type', rule: GroupRule.reviewFirst),
      ..._fields(['weight_kg', 'height_cm']),
    ],
    deletion: DeletionRule.never,
    dateColumn: 'updated_at',
  ),
  SyncEntity(
    // The details of an account that is only on the patient's phones. An
    // online account's are kept by Balsm's server.
    name: 'account_details',
    table: 'account_details',
    kindOf: (_) => SyncKind.medical,
    profileSql: _self,
    groups: [
      ..._fields(['first_name', 'last_name', 'handle', 'bio', 'nationality', 'phone']),
      SyncGroup.field('gender', rule: GroupRule.reviewFirst),
      SyncGroup.field('date_of_birth', rule: GroupRule.reviewFirst),
      SyncGroup.field('national_id', rule: GroupRule.reviewFirst),
    ],
    deletion: DeletionRule.never,
    dateColumn: 'updated_at',
    localColumns: const ['user_id', 'updated_at'],
    idColumn: 'user_id',
    isForDeviceOnly: true,
  ),
  SyncEntity(
    name: 'account_settings',
    table: 'account_settings',
    kindOf: (_) => SyncKind.medical,
    profileSql: _self,
    groups: _fields(['lang']),
    deletion: DeletionRule.never,
    dateColumn: 'updated_at',
    localColumns: const ['user_id', 'updated_at'],
    idColumn: 'user_id',
  ),
  SyncEntity(
    name: 'allergy',
    table: 'allergy',
    kindOf: (_) => SyncKind.medical,
    profileSql: _ownProfile,
    groups: _fields(['name', 'severity', 'is_controlled_substance', 'created_at']),
    deletion: DeletionRule.keepEdited,
    dateColumn: 'created_at',
    localColumns: _idAndProfile,
  ),
  SyncEntity(
    name: 'chronic_condition',
    table: 'chronic_condition',
    kindOf: (_) => SyncKind.medical,
    profileSql: _ownProfile,
    groups: _fields(['name', 'icd10_code', 'onset_year', 'created_at']),
    deletion: DeletionRule.keepEdited,
    dateColumn: 'created_at',
    localColumns: _idAndProfile,
  ),
  SyncEntity(
    name: 'emergency_contact',
    table: 'emergency_contact',
    kindOf: (_) => SyncKind.medical,
    profileSql: _ownProfile,
    groups: _fields(['name', 'phone', 'relation', 'is_primary', 'created_at']),
    deletion: DeletionRule.keepEdited,
    dateColumn: 'created_at',
    localColumns: _idAndProfile,
  ),
  SyncEntity(
    name: 'vaccination_record',
    table: 'vaccination_record',
    kindOf: (_) => SyncKind.medical,
    profileSql: _ownProfile,
    groups: _fields(['vaccine', 'dose_number', 'administered_on', 'clinic', 'next_due_on', 'created_at']),
    deletion: DeletionRule.laterActionWins,
    removal: RowRemoval.markDeletedAt,
    dateColumn: 'created_at',
    localColumns: const [..._idAndProfile, 'deleted_at'],
  ),
  SyncEntity(
    name: 'pregnancy',
    table: 'pregnancy',
    kindOf: (_) => SyncKind.medical,
    profileSql: _ownProfile,
    groups: [
      ..._fields(['due_date', 'ob_name', 'ob_phone', 'created_at']),
      const SyncGroup('next_visit', ['next_visit_on', 'next_visit_time', 'next_visit_clinic']),
      const SyncGroup('status', ['status', 'closed_on']),
    ],
    deletion: DeletionRule.laterActionWins,
    removal: RowRemoval.markDeletedAt,
    dateColumn: 'created_at',
    localColumns: const [..._idAndProfile, 'deleted_at'],
  ),
  SyncEntity(
    name: 'pregnancy_item',
    table: 'pregnancy_item',
    kindOf: (row) => switch (row['kind']) {
      'scan' => SyncKind.scans,
      'measure' => SyncKind.vitals,
      _ => SyncKind.reports,
    },
    severalKinds: const {SyncKind.scans, SyncKind.vitals, SyncKind.reports},
    profileSql: '(SELECT p.health_profile_id FROM pregnancy p WHERE p.id = t.pregnancy_id)',
    groups: [
      const SyncGroup(SyncGroup.filing, ['pregnancy_id', 'about', 'kind']),
      ..._fields(['title', 'recorded_on', 'fetal_hr_bpm', 'efw_g', 'created_at']),
      const SyncGroup('other', ['other_label', 'other_value']),
      const SyncGroup(
        'babies',
        [],
        children: [
          SyncChild(
            table: 'pregnancy_item_baby',
            parentColumn: 'item_id',
            columns: ['health_profile_id', 'deleted_at'],
            refs: {'health_profile_id': RefKind.profile},
          ),
        ],
      ),
      const SyncGroup.attached('attachment_ref'),
    ],
    deletion: DeletionRule.laterActionWins,
    removal: RowRemoval.markDeletedAt,
    dateColumn: 'created_at',
    localColumns: const ['id', 'deleted_at'],
    parent: (table: 'pregnancy', column: 'pregnancy_id'),
    carried: const ['due_date', 'status', 'created_at'],
  ),
  SyncEntity(
    name: 'care_provider',
    table: 'care_provider',
    kindOf: (_) => SyncKind.care,
    profileSql: _ownProfile,
    groups: _fields([
      'type',
      'name',
      'specialty',
      'phone',
      'phone2',
      'email',
      'clinic',
      'address',
      'map_url',
      'notes',
      'created_at',
    ]),
    deletion: DeletionRule.laterActionWins,
    dateColumn: 'created_at',
    // `updated_at` and `deleted_at` belong to the unused Balsm Cloud mirror.
    localColumns: const [..._idAndProfile, 'updated_at', 'deleted_at'],
  ),
  SyncEntity(
    name: 'care_provider_file',
    table: 'care_provider_file',
    kindOf: (_) => SyncKind.care,
    profileSql: '(SELECT p.health_profile_id FROM care_provider p WHERE p.id = t.care_provider_id)',
    groups: const [
      SyncGroup('link', ['care_provider_id', 'kind', 'created_at']),
      SyncGroup.attached('path', isFile: _isNoLink),
    ],
    deletion: DeletionRule.laterActionWins,
    isItsFile: true,
    dateColumn: 'created_at',
    localColumns: const ['id'],
    parent: (table: 'care_provider', column: 'care_provider_id'),
  ),
  SyncEntity(
    name: 'medication',
    table: 'medications',
    kindOf: (_) => SyncKind.meds,
    profileSql: _ownProfile,
    groups: const [
      SyncGroup(
        'plan',
        [
          'name',
          'dose_amount',
          'schedule_type',
          'schedule_config',
          'start_date',
          'end_date',
          'is_controlled',
          // Why it was stopped goes with its end, or two phones that each kept
          // another one could not tell, nor two of which one stopped what the
          // other kept.
          'replaced_by',
          'end_date_before',
          'stopped_knowing',
        ],
        rule: GroupRule.review,
      ),
      // "Two tablets" is about the plan it was written for: of two notes, too,
      // the patient says which is right.
      SyncGroup('notes', ['notes'], rule: GroupRule.review),
    ],
    deletion: DeletionRule.keepEdited,
    localColumns: _idAndOwner,
    tracksProvenance: true,
    // Deleting a medicine sets its end date to the day before. Deleted on one
    // phone and changed on the other: it is kept, and the patient is asked.
    useFirst: (group, value, at) => group != 'plan' || !_endedBy(value['end_date'], at),
  ),
  SyncEntity(
    name: 'dose_event',
    table: 'dose_events',
    kindOf: (_) => SyncKind.meds,
    profileSql: '(SELECT m.health_profile_id FROM medications m WHERE m.id = t.medication_id)',
    groups: const [
      SyncGroup(
        'event',
        [
          'medication_id',
          'scheduled_at',
          'recorded_at',
          'outcome',
          'parent_event_id',
          'snooze_until',
          'medication_name',
          'dose_amount',
        ],
      ),
    ],
    deletion: DeletionRule.never,
    dateColumn: 'recorded_at',
    localColumns: const ['id'],
    parent: (table: 'medications', column: 'medication_id'),
  ),
  SyncEntity(
    name: 'prescription',
    table: 'prescription',
    kindOf: (_) => SyncKind.rx,
    profileSql: _ownProfile,
    groups: [
      ..._fields([
        'clinician',
        'specialty',
        'reference',
        'items',
        'issued_at',
        'valid_until',
        'title',
        'source',
        'attachment_kind',
        'created_at',
      ]),
      const SyncGroup.attached('attachment_path', isFile: _isNoUrl),
    ],
    deletion: DeletionRule.laterActionWins,
    dateColumn: 'created_at',
    localColumns: _idAndOwner,
  ),
  SyncEntity(
    name: 'health_record',
    table: 'health_record',
    kindOf: (row) => switch ((row['source'], row['type'])) {
      ('check-in', _) => SyncKind.checkins,
      (_, 'lab') => SyncKind.labs,
      (_, 'scan') => SyncKind.scans,
      _ => SyncKind.reports,
    },
    severalKinds: const {SyncKind.checkins, SyncKind.labs, SyncKind.scans, SyncKind.reports},
    profileSql: _ownProfile,
    groups: [
      const SyncGroup(SyncGroup.filing, ['type', 'source']),
      ..._fields(['title', 'tags', 'result_note', 'taken_at', 'created_at']),
      const SyncGroup('file', ['file_type', 'pages']),
      const SyncGroup.attached('file_path'),
    ],
    deletion: DeletionRule.laterActionWins,
    dateColumn: 'created_at',
    localColumns: _idAndOwner,
    tracksProvenance: true,
  ),
  SyncEntity(
    name: 'check_in',
    table: 'check_in',
    kindOf: (_) => SyncKind.checkins,
    profileSql: _ownProfile,
    groups: const [
      SyncGroup(
        'report',
        ['recorded_at', 'mood', 'pain_level', 'note', 'photo_record_id'],
        rule: GroupRule.review,
        children: [
          SyncChild(
            table: 'check_in_symptom',
            parentColumn: 'check_in_id',
            columns: ['symptom_id', 'urine_color', 'urine_ml', 'blood'],
          ),
          SyncChild(
            table: 'check_in_pain_region',
            parentColumn: 'check_in_id',
            columns: ['region_id', 'tissue_id'],
          ),
        ],
      ),
    ],
    deletion: DeletionRule.laterActionWins,
    removal: RowRemoval.clearColumns,
    // A row with neither half filled in is a check-in with nothing reported.
    isPresent: (row) => _hasReport(row) || !_hasVitals(row),
    dateColumn: 'recorded_at',
    localColumns: _idAndProfile,
    insertDefaults: _emptyReport,
    tracksProvenance: true,
  ),
  SyncEntity(
    name: 'check_in_vitals',
    table: 'check_in',
    kindOf: (_) => SyncKind.vitals,
    profileSql: _ownProfile,
    groups: const [
      SyncGroup('vitals', ['recorded_at', ..._vitals], rule: GroupRule.review),
    ],
    deletion: DeletionRule.laterActionWins,
    removal: RowRemoval.clearColumns,
    isPresent: _hasVitals,
    dateColumn: 'recorded_at',
    insertDefaults: _emptyReport,
    tracksProvenance: true,
  ),
  SyncEntity(
    name: 'growth_entry',
    table: 'growth_entry',
    kindOf: (_) => SyncKind.vitals,
    profileSql: _ownProfile,
    groups: const [
      SyncGroup('entry', ['measured_on', 'weight_kg', 'height_cm', 'created_at']),
    ],
    deletion: DeletionRule.laterActionWins,
    removal: RowRemoval.markDeletedAt,
    dateColumn: 'created_at',
    localColumns: const [..._idAndProfile, 'deleted_at'],
  ),
  SyncEntity(
    name: 'appointment',
    table: 'appointment',
    kindOf: (_) => SyncKind.appts,
    // The table names no person: an appointment is the account holder's.
    profileSql: _self,
    groups: _fields(['clinician', 'specialty', 'location', 'kind', 'starts_at', 'created_at']),
    deletion: DeletionRule.laterActionWins,
    dateColumn: 'created_at',
    localColumns: const ['id', 'user_id'],
  ),
]);

/// "Added by…" rows: they travel inside the item they describe.
const kProvenanceTable = 'entry_provenance';
const kProvenanceColumns = ['actor_kind', 'actor_name', 'care_provider_id', 'action', 'occurred_at'];

/// Tables that never leave the phone, each on purpose.
const kNeverSyncedTables = {
  'active_profile',
  'disclosure_acceptance',
  'cache_entry',
  'map_pack_download',
  'map_pack_name',
  // Balsm Cloud's, not this sync's.
  'sync_outbox',
  'sync_cursor',
};

SyncEntity? syncEntityNamed(String name) => kSyncEntities.where((e) => e.name == name).firstOrNull;

/// The profile of the account holder, for a row that names no person.
const _self = '(SELECT h.id FROM health_profile h WHERE h.user_id = t.user_id AND h.is_self = 1 ORDER BY h.rowid '
    'LIMIT 1)';
const _ownProfile = 't.health_profile_id';
const _idAndProfile = ['id', 'health_profile_id'];
const _idAndOwner = ['id', 'user_id', 'health_profile_id'];

List<SyncGroup> _fields(List<String> columns) => columns.map(SyncGroup.field).toList();

const _vitals = [
  'systolic',
  'diastolic',
  'heart_rate',
  'temperature',
  'weight_kg',
  'spo2',
  'glucose_fasting',
  'glucose_post_meal',
  'glucose_random',
];

extension SyncEntityRow on SyncEntity {
  /// The other items that are part of the same row.
  Iterable<SyncEntity> get others => kSyncEntities.where((e) => e.table == table && e.name != name);
}

/// `check_in.mood` is NOT NULL; 0 is the app's "no mood reported".
const _emptyReport = <String, Object?>{'mood': 0, 'pain_level': 0};

bool _hasVitals(Map<String, Object?> row) => _vitals.any((c) => row[c] != null);

bool _hasReport(Map<String, Object?> row) =>
    row['mood'] != 0 ||
    row['pain_level'] != 0 ||
    row['note'] != null ||
    row['photo_record_id'] != null ||
    const ['check_in_symptom', 'check_in_pain_region'].any((t) => (row[t] as List?)?.isNotEmpty ?? false);

/// Whether a medicine with [endDate] had already ended when it was edited. The
/// date is stored without a time zone. It is read as UTC, not by the clock of
/// this phone: the phones may be in different zones and must agree. A deleted
/// medicine ended the day before, which has passed wherever it was deleted.
bool _endedBy(Object? endDate, DateTime at) {
  final end = endDate is String ? DateTime.tryParse(endDate) : null;
  if (end == null) return false;
  final wall = DateTime.utc(end.year, end.month, end.day, end.hour, end.minute, end.second, end.millisecond);
  return !wall.isAfter(at.toUtc());
}

bool _isNoLink(Map<String, Object?> row) => row['kind'] != 'link';
bool _isNoUrl(Map<String, Object?> row) => row['attachment_kind'] != 'url';
