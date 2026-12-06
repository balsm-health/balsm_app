import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data_source/file_store.dart';

/// What takes up room on the phone, as the Storage sheet groups it.
enum UsageCategory { labTests, scans, reports, prescriptions, careFiles, checkInPhotos, healthData, other }

/// Bytes on this phone per [UsageCategory].
class StorageUsage {
  const StorageUsage(this.bytes);

  final Map<UsageCategory, int> bytes;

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

  Future<StorageUsage> compute() async {
    final files = await _vault.listAll();
    final keys = files.map((f) => '${f.owner}/${f.fileName}').toSet();
    final byName = keys.fold<Map<String, List<String>>>(
      {},
      (m, k) => m..putIfAbsent(k.split('/').last, () => []).add(k),
    );

    final claimed = <String>{};
    final claims = <UsageCategory, Set<String>>{};
    Future<void> claim(UsageCategory c, String table, String column, {String? where}) async {
      final live = await _hasColumn(table, 'deleted_at') ? ' AND deleted_at IS NULL' : '';
      final rows = await _db
          .customSelect(
            'SELECT $column AS p FROM "$table" '
            "WHERE $column IS NOT NULL AND $column <> ''${where == null ? '' : ' AND ($where)'}$live",
          )
          .get();
      final into = claims.putIfAbsent(c, () => {});
      rows
          .map((r) => _resolve(r.read<String>('p'), keys, byName))
          .expand((m) => m)
          .where(claimed.add)
          .forEach(into.add);
    }

    await claim(UsageCategory.checkInPhotos, 'health_record', 'file_path', where: "source = 'check-in'");
    await claim(UsageCategory.labTests, 'health_record', 'file_path', where: "type = 'lab'");
    await claim(UsageCategory.scans, 'health_record', 'file_path', where: "type = 'scan'");
    await claim(UsageCategory.reports, 'health_record', 'file_path', where: "type = 'report'");
    await claim(UsageCategory.scans, 'pregnancy_item', 'attachment_ref', where: "kind = 'scan'");
    await claim(UsageCategory.reports, 'pregnancy_item', 'attachment_ref', where: "kind = 'doc'");
    await claim(UsageCategory.prescriptions, 'prescription', 'attachment_path');
    await claim(UsageCategory.careFiles, 'care_provider_file', 'path', where: "kind <> 'link'");

    final sizes = Map.fromEntries(await Future.wait(keys.map((k) async => MapEntry(k, await _size(k)))));
    int sum(Iterable<String> ks) => ks.fold(0, (a, k) => a + (sizes[k] ?? 0));

    return StorageUsage({
      for (final c in UsageCategory.values)
        c: switch (c) {
          UsageCategory.healthData => await _dbBytes(),
          UsageCategory.other => sum(keys.where((k) => !claimed.contains(k))),
          _ => sum(claims[c] ?? const {}),
        },
    });
  }

  /// The vault keys a stored locator refers to. A locator is
  /// `<owner>/<name>.enc`; older rows may lack the owner or the suffix, and a
  /// bare name matches every owner's file of that name.
  static Iterable<String> _resolve(String locator, Set<String> keys, Map<String, List<String>> byName) {
    final parts = locator.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return const [];
    final last = parts.last;
    final name = last.endsWith('.enc') ? last.substring(0, last.length - 4) : last;
    if (parts.length == 1) return byName[name] ?? const [];
    final key = '${parts[parts.length - 2]}/$name';
    return keys.contains(key) ? [key] : const [];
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
