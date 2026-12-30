import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

import 'flags.dart';
import 'i18n/strings.i69n.dart';

/// Where the on-device journal is backed up. Closed catalog — adding a
/// target is a product decision, not free-form input.
///
/// [id] is the stable persistence key (matches existing `pa.storage` rows).
/// Localized copy lives in the app i69n bundle; resolve via [label].
enum StorageTarget {
  local,
  icloud,
  gdrive,
  balsmCloud;

  /// Wire / prefs value. Hyphenated where [name] is camelCase.
  String get id => switch (this) {
        balsmCloud => 'balsm-cloud',
        _ => name,
      };

  /// Picker order: device first, then clouds.
  static const List<StorageTarget> picker = [local, icloud, gdrive, balsmCloud];

  static final Map<String, StorageTarget> _byId = Map.fromEntries(values.map((t) => MapEntry(t.id, t)));

  /// Resolve a stored id, or null if unknown / retired.
  static StorageTarget? tryFromId(String id) => _byId[id];

  bool get isLocal => this == local;

  /// Label in the given bundle (`storage.store_*`).
  String label(StorageStrings s) => switch (this) {
        local => s.store_local,
        icloud => s.store_icloud,
        gdrive => s.store_gdrive,
        balsmCloud => s.store_balsm_cloud,
      };
}

/// Whether a target can receive data in this build, on this phone, right now.
///
/// The device always can. iCloud needs the cloud-backup flag and an iPhone;
/// Google Drive needs the flag. Balsm Cloud has no backup adapter yet (the
/// care team mirrors to it on its own switch), so it is "Coming soon". A
/// target that cannot receive a byte must not render as selectable: telling a
/// patient their health record reached a cloud it never left for is the one
/// failure this screen cannot have.
extension StorageTargetAvailability on StorageTarget {
  bool isAvailable(FeatureFlags flags) => switch (this) {
        StorageTarget.local => true,
        StorageTarget.icloud => cloudBackupAllowed(flags) && defaultTargetPlatform == TargetPlatform.iOS,
        StorageTarget.gdrive => cloudBackupAllowed(flags),
        StorageTarget.balsmCloud => false,
      };

  /// The backup engine's name for this target; the device and Balsm Cloud
  /// are not backup targets.
  BackupTarget? toBackupTarget() => switch (this) {
        StorageTarget.icloud => BackupTarget.icloud,
        StorageTarget.gdrive => BackupTarget.drive,
        StorageTarget.local || StorageTarget.balsmCloud => null,
      };
}

/// The picker entry for a backup engine target.
StorageTarget storageTargetFor(BackupTarget t) => switch (t) {
      BackupTarget.icloud => StorageTarget.icloud,
      BackupTarget.drive => StorageTarget.gdrive,
    };

/// What a storage pill, row or sheet can be about: one kind of data
/// ([DataCategory]) or several shown on one screen ([DataGroup]).
sealed class DataScope {
  /// Stable key, for the `cat` a screen's pill names and for test ids.
  String get id;

  /// The kinds of data it covers.
  List<DataCategory> get kinds;

  /// Label in the app bundle (`storage.cat_*`).
  String label(StorageStrings s);

  static final Map<String, DataScope> _byId = Map.fromEntries(
    <DataScope>[...DataCategory.values, ...DataGroup.values].map((c) => MapEntry(c.id, c)),
  );

  /// Resolves a key, or null if unknown. `records` and `symptoms`, kinds of
  /// their own before labs, scans and reports were split, resolve to their
  /// groups.
  static DataScope? tryFromId(String id) => _byId[id];
}

/// The kinds of data the storage screens account for, in the order the design
/// lists them.
///
/// A closed catalog on purpose: this is the patient's answer to "where is my
/// X kept", so every category must map to something the app actually stores.
enum DataCategory implements DataScope {
  labs,
  scans,
  reports,
  rx,
  meds,
  vitals,
  checkins,
  medical,
  care,
  appts;

  @override
  String get id => name;

  @override
  List<DataCategory> get kinds => [this];

  @override
  String label(StorageStrings s) => switch (this) {
        labs => s.cat_labs,
        scans => s.cat_scans,
        reports => s.cat_reports,
        rx => s.cat_rx,
        meds => s.cat_meds,
        vitals => s.cat_vitals,
        checkins => s.cat_checkins,
        medical => s.cat_medical,
        care => s.cat_care,
        appts => s.cat_appts,
      };
}

/// What goes with the account holder's medical profile, to the same cloud, and
/// has a row of its own beside it (`DATA_CATS`).
enum DataPart implements DataScope {
  personal,
  settings;

  @override
  String get id => name;

  @override
  List<DataCategory> get kinds => const [DataCategory.medical];

  @override
  String label(StorageStrings s) => switch (this) {
        personal => s.cat_personal,
        settings => s.cat_settings,
      };
}

/// Kinds of data that one screen holds together, so its pill opens one sheet.
enum DataGroup implements DataScope {
  /// Medical records: lab tests, scans and reports.
  records([DataCategory.labs, DataCategory.scans, DataCategory.reports]),

  /// Symptoms, which are logged with the check-ins.
  symptoms([DataCategory.checkins]);

  const DataGroup(this.kinds);

  @override
  final List<DataCategory> kinds;

  @override
  String get id => name;

  @override
  String label(StorageStrings s) => switch (this) {
        records => s.cat_records,
        symptoms => s.cat_checkins,
      };
}
