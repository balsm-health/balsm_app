import 'package:core/own_sync.dart';

/// Two versions of a check-in's half, or of a measurement, with id "x".
SyncReview measureReview(String entity, Map<String, Object?> inUse, Map<String, Object?> other) => SyncReview(
      key: (entity: entity, itemId: 'x'),
      kind: entity == 'check_in' ? 'checkins' : 'vitals',
      profile: SyncPolicy.selfProfile,
      deletedAt: null,
      versions: {
        'group': [
          ReviewVersion(stamp: const SyncStamp(1, 0, 'a'), value: inUse, isInUse: true),
          ReviewVersion(stamp: const SyncStamp(1, 0, 'b'), value: other, isInUse: false),
        ],
      },
    );

/// Invented questions about an invented item.
final SyncReview deletedReview = SyncReview(
  key: (entity: 'allergy', itemId: 'x'),
  kind: 'medical',
  profile: SyncPolicy.selfProfile,
  versions: const {},
  deletedAt: DateTime.utc(2026, 3, 2),
);

/// The child's date of birth, which has no name of its own.
const SyncReview birthReview = SyncReview(
  key: (entity: 'profile_card', itemId: 'test-child'),
  kind: 'profile',
  profile: 'test-child',
  deletedAt: null,
  versions: {
    'date_of_birth': [
      ReviewVersion(stamp: SyncStamp(1, 0, 'a'), value: {'date_of_birth': '2020-02-03'}, isInUse: true),
      ReviewVersion(stamp: SyncStamp(1, 0, 'b'), value: {'date_of_birth': '2020-03-02'}, isInUse: false),
    ],
  },
);

/// The gender of a device-only account.
const SyncReview genderReview = SyncReview(
  key: (entity: 'account_details', itemId: 'self'),
  kind: 'card',
  profile: SyncPolicy.selfProfile,
  deletedAt: null,
  versions: {
    'gender': [
      ReviewVersion(stamp: SyncStamp(1, 0, 'a'), value: {'gender': 'female'}, isInUse: true),
      ReviewVersion(stamp: SyncStamp(1, 0, 'b'), value: {'gender': 'male'}, isInUse: false),
    ],
  },
);

const SyncReview differingReview = SyncReview(
  key: (entity: 'allergy', itemId: 'x'),
  kind: 'medical',
  profile: SyncPolicy.selfProfile,
  deletedAt: null,
  versions: {
    'severity': [
      ReviewVersion(stamp: SyncStamp(1, 0, 'a'), value: {'severity': 'mild'}, isInUse: true),
      ReviewVersion(stamp: SyncStamp(1, 0, 'b'), value: {'severity': 'severe'}, isInUse: false),
    ],
  },
);

/// The same item, asked about under another kind it was in before.
final SyncReview inAnotherKind = SyncReview(
  key: differingReview.key,
  kind: 'reports',
  profile: SyncPolicy.selfProfile,
  deletedAt: null,
  versions: differingReview.versions,
);

/// The same question about another item.
final SyncReview ofAnotherItem = SyncReview(
  key: (entity: 'allergy', itemId: 'y'),
  kind: 'medical',
  profile: SyncPolicy.selfProfile,
  deletedAt: null,
  versions: differingReview.versions,
);

/// The same item, after the other device changed it once more.
const SyncReview laterReview = SyncReview(
  key: (entity: 'allergy', itemId: 'x'),
  kind: 'medical',
  profile: SyncPolicy.selfProfile,
  deletedAt: null,
  versions: {
    'severity': [
      ReviewVersion(stamp: SyncStamp(1, 0, 'a'), value: {'severity': 'mild'}, isInUse: true),
      ReviewVersion(stamp: SyncStamp(2, 0, 'b'), value: {'severity': 'moderate'}, isInUse: false),
    ],
  },
);

/// Things that arrived and are not in the app; invented.
SetAsideItem setAside(
  String id, {
  Map<String, Object?> values = const {},
  String kind = 'medical',
  bool needsNewerApp = false,
}) =>
    SetAsideItem(
      key: (entity: 'allergy', itemId: id),
      kind: kind,
      profile: 'self',
      values: values,
      needsNewerApp: needsNewerApp,
    );

/// An invented medicine's plan as sync stores it, with [but] changed.
Map<String, Object?> planOf([Map<String, Object?> but = const {}]) => {
      'name': 'Inventol',
      'dose_amount': '5 mg',
      'schedule_type': 'daily',
      'schedule_config': '{"times":["08:00","20:00"]}',
      'start_date': '2026-05-03T00:00:00.000',
      'end_date': null,
      'is_controlled': 0,
      ...but,
    };

/// Two plans for the medicine [id], for the patient to choose from.
SyncReview planReview(
  Map<String, Object?> inUse,
  Map<String, Object?> other, {
  String id = 'med-x',
  (String, String)? notes,
}) =>
    SyncReview(
      key: (entity: 'medication', itemId: id),
      kind: 'meds',
      profile: SyncPolicy.selfProfile,
      deletedAt: null,
      versions: {
        'plan': [
          ReviewVersion(stamp: const SyncStamp(1, 0, 'a'), value: inUse, isInUse: true, isFromHere: true),
          ReviewVersion(stamp: const SyncStamp(1, 0, 'b'), value: other, isInUse: false, isFromHere: false),
        ],
        if (notes != null)
          'notes': [
            ReviewVersion(stamp: const SyncStamp(1, 0, 'b'), value: {'notes': notes.$2}, isInUse: true),
            ReviewVersion(stamp: const SyncStamp(1, 0, 'a'), value: {'notes': notes.$1}, isInUse: false),
          ],
      },
    );
