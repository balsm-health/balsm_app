import 'package:core/own_sync.dart';

/// Invented questions about an invented item.
final SyncReview deletedReview = SyncReview(
  key: (entity: 'allergy', itemId: 'x'),
  kind: 'medical',
  profile: SyncPolicy.selfProfile,
  versions: const {},
  deletedAt: DateTime.utc(2026, 3, 2),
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
