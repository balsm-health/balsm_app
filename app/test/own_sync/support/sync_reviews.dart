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
