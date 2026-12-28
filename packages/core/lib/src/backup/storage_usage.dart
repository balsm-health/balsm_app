import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show FutureProviderFamily;

import '../data_source/file_store.dart';
import '../data_source/vault_references.dart';
import 'backup_service.dart' show BackupTarget;

/// What takes up room on the phone, as the Storage sheet groups it.
enum UsageCategory { labTests, scans, reports, prescriptions, careFiles, checkInPhotos, healthData, other }

/// Bytes per [UsageCategory], on this phone or in a backup.
class StorageUsage {
  const StorageUsage(this.bytes, {this.byProfile = const {}});

  final Map<UsageCategory, int> bytes;

  /// The files of each profile, by its id; null: the account holder's older
  /// rows, written before rows named a profile. The database is one file for
  /// everyone, so [UsageCategory.healthData] is in nobody's part, nor is
  /// [UsageCategory.other].
  final Map<String?, Map<UsageCategory, int>> byProfile;

  /// What is [profile]'s own; [isSelf]: the account holder.
  StorageUsage of(String profile, {bool isSelf = false}) {
    final own = [byProfile[profile], if (isSelf) byProfile[null]].nonNulls;
    return StorageUsage(
      Map.fromEntries(
        UsageCategory.values
            .map((c) => MapEntry(c, own.fold(0, (sum, m) => sum + (m[c] ?? 0))))
            .where((e) => e.value > 0),
      ),
    );
  }

  int get total => bytes.values.fold(0, (a, b) => a + b);
}

/// A cloud account's storage: [limitBytes] is null when it has no limit.
class CloudQuota {
  const CloudQuota({required this.usedBytes, this.limitBytes});

  final int usedBytes;
  final int? limitBytes;
}

/// The phone's storage by category; the app overrides it with the real
/// [StorageUsageService] at bootstrap.
final FutureProvider<StorageUsage> storageUsageProvider = FutureProvider.autoDispose(
  (ref) => throw UnimplementedError('storageUsageProvider is overridden in bootstrap'),
);

/// What a backup holds: its database and each file (`owner/name`), in bytes.
typedef BackupContents = ({int dbBytes, Map<String, int> files});

/// The backup in a cloud by category; null when it cannot be read. The app
/// overrides it at bootstrap.
final FutureProviderFamily<StorageUsage?, BackupTarget> backupUsageProvider =
    FutureProvider.autoDispose.family<StorageUsage?, BackupTarget>((ref, target) async => null);

/// Measures the phone's storage by category without decrypting anything.
///
/// Each vault file is counted once, under the first source that refers to it:
/// check-in photos, then health records by type, then pregnancy items, then
/// prescriptions, then care team files; whatever no live row refers to is
/// [UsageCategory.other]. A soft-deleted row does not claim its file. Health
/// data is the database file plus its `-wal`.
class StorageUsageService {
  StorageUsageService({
    required GeneratedDatabase db,
    required File dbFile,
    required Directory vaultRoot,
    required UserFileStore vault,
  })  : _db = db,
        _dbFile = dbFile,
        _vaultRoot = vaultRoot,
        _vault = vault;

  final GeneratedDatabase _db;
  final File _dbFile;
  final Directory _vaultRoot;
  final UserFileStore _vault;

  /// The phone's storage, or that of [backup], whose files are told apart by
  /// the same rows. A file since deleted here counts as other.
  Future<StorageUsage> compute({BackupContents? backup}) async {
    final keys = backup?.files.keys.toSet() ?? (await _vault.listAll()).map((f) => '${f.owner}/${f.fileName}').toSet();
    final byName = keys.fold<Map<String, List<String>>>(
      {},
      (m, k) => m..putIfAbsent(k.split('/').last, () => []).add(k),
    );

    final claimed = <String>{};
    final claims = <UsageCategory, Set<String>>{};
    final owners = <String, String?>{};
    Future<void> claim(
      UsageCategory c,
      String table,
      String column, {
      String? where,
      String profile = 'health_profile_id',
    }) async {
      final live = await _hasColumn(table, 'deleted_at') ? ' AND deleted_at IS NULL' : '';
      final rows = await _db
          .customSelect(
            'SELECT $column AS p, $profile AS who FROM "$table" '
            "WHERE $column IS NOT NULL AND $column <> ''${where == null ? '' : ' AND ($where)'}$live",
          )
          .get();
      final into = claims.putIfAbsent(c, () => {});
      rows
          .expand((r) => _resolve(r.read<String>('p'), keys, byName).map((k) => (k, r.read<String?>('who'))))
          .where((e) => claimed.add(e.$1))
          .forEach((e) {
        into.add(e.$1);
        owners[e.$1] = e.$2;
      });
    }

    await claim(UsageCategory.checkInPhotos, 'health_record', 'file_path', where: "source = 'check-in'");
    await claim(UsageCategory.labTests, 'health_record', 'file_path', where: "type = 'lab'");
    await claim(UsageCategory.scans, 'health_record', 'file_path', where: "type = 'scan'");
    await claim(UsageCategory.reports, 'health_record', 'file_path', where: "type = 'report'");
    const ofPregnancy = '(SELECT health_profile_id FROM pregnancy WHERE pregnancy.id = pregnancy_item.pregnancy_id)';
    await claim(UsageCategory.scans, 'pregnancy_item', 'attachment_ref', where: "kind = 'scan'", profile: ofPregnancy);
    await claim(UsageCategory.reports, 'pregnancy_item', 'attachment_ref', where: "kind = 'doc'", profile: ofPregnancy);
    await claim(UsageCategory.prescriptions, 'prescription', 'attachment_path');
    await claim(
      UsageCategory.careFiles,
      'care_provider_file',
      'path',
      where: "kind <> 'link'",
      profile:
          '(SELECT health_profile_id FROM care_provider WHERE care_provider.id = care_provider_file.care_provider_id)',
    );

    final sizes =
        backup?.files ?? Map.fromEntries(await Future.wait(keys.map((k) async => MapEntry(k, await _size(k)))));
    int sum(Iterable<String> ks) => ks.fold(0, (a, k) => a + (sizes[k] ?? 0));

    return StorageUsage(
      {
        for (final c in UsageCategory.values)
          c: switch (c) {
            UsageCategory.healthData => backup?.dbBytes ?? await _dbBytes(),
            UsageCategory.other => sum(keys.where((k) => !claimed.contains(k))),
            _ => sum(claims[c] ?? const {}),
          },
      },
      byProfile: {
        for (final who in owners.values.toSet())
          who: claims.map((c, files) => MapEntry(c, sum(files.where((k) => owners[k] == who)))),
      },
    );
  }

  /// The vault keys a stored locator refers to ([vaultFileName]). One without
  /// an owner, or with one that has no such file (the account went online
  /// since), matches every owner's file of that name.
  static Iterable<String> _resolve(String locator, Set<String> keys, Map<String, List<String>> byName) {
    final parts = locator.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return const [];
    final name = vaultFileName(locator);
    final key = parts.length == 1 ? null : '${parts[parts.length - 2]}/$name';
    return key != null && keys.contains(key) ? [key] : byName[name] ?? const [];
  }

  Future<bool> _hasColumn(String table, String column) async {
    final rows = await _db.customSelect('PRAGMA table_info("$table")').get();
    return rows.any((r) => r.read<String>('name') == column);
  }

  Future<int> _size(String key) => _length(File('${_vaultRoot.path}/$key.enc'));

  Future<int> _dbBytes() async => await _length(_dbFile) + await _length(File('${_dbFile.path}-wal'));

  /// A file's size; 0 when it is absent.
  static Future<int> _length(File f) async {
    try {
      return await f.length();
    } on FileSystemException {
      return 0;
    }
  }
}
