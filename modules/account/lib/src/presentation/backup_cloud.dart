import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

import 'backup_actions.dart' show backupTargetName;
import 'i18n/i18n.dart';

/// A cloud in "Your clouds" (`backup.jsx` bkClouds): the backup targets, plus
/// Balsm Cloud, which is listed but has no backup yet ("Coming soon").
enum BackupCloud {
  icloud('icloud'),
  drive('gdrive'),
  balsmCloud('balsm-cloud');

  const BackupCloud(this.id);

  /// Stable key, as in the app's storage targets and the Semantics
  /// identifiers (`backup.cloud.<id>`).
  final String id;

  /// The backup engine's target; null for Balsm Cloud.
  BackupTarget? get target => switch (this) {
        icloud => BackupTarget.icloud,
        drive => BackupTarget.drive,
        balsmCloud => null,
      };

  /// This phone's clouds in the design's order: iPhone has iCloud first,
  /// Android only Google Drive and Balsm Cloud.
  static List<BackupCloud> forThisPhone() => [
        if (defaultTargetPlatform == TargetPlatform.iOS) icloud,
        drive,
        balsmCloud,
      ];
}

/// "iCloud" / "Google Drive" / "Balsm Cloud".
String backupCloudName(Messages m, BackupCloud c) => switch (c.target) {
      final t? => backupTargetName(m, t),
      null => m.targetBalsmCloud,
    };
