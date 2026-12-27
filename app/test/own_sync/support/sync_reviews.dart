import 'package:core/own_sync.dart';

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
