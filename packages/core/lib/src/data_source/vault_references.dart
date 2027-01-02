import 'dart:math';

import 'package:drift/drift.dart';

import 'file_store.dart';

/// A column that says where a file of the vault is.
class VaultColumn {
  const VaultColumn(this.table, this.column, {this.where});

  final String table;
  final String column;

  /// The rows in which [column] holds a file and not, say, a link.
  final String? where;
}

/// Every column that refers to a file of the vault. One that is missing here
/// makes its files look left behind, and those are deleted in the end
/// (`LeftFiles`): a test compares this list with the tables that sync.
const List<VaultColumn> kVaultColumns = [
  VaultColumn('health_record', 'file_path'),
  VaultColumn('pregnancy_item', 'attachment_ref'),
  VaultColumn('prescription', 'attachment_path', where: "COALESCE(attachment_kind, '') <> 'url'"),
  VaultColumn('care_provider_file', 'path', where: "kind <> 'link'"),
];

/// The name a stored locator gives its file. A locator is
/// `<owner>/<name>.enc`; older rows may lack the owner or the suffix.
String vaultFileName(String locator) {
  final last = locator.split('/').last;
  return last.endsWith('.enc') ? last.substring(0, last.length - 4) : last;
}

/// The names of the files that rows of the app's tables use. A soft-deleted
/// row uses none.
///
/// By name alone, whoever owns the row: after an account went online its rows
/// may still name the former owner, and a file must never look unused because
/// of that.
Future<Set<String>> vaultFilesInUse(GeneratedDatabase db) async {
  final names = await Future.wait(
    kVaultColumns.map((c) async {
      final isSoft = (await db.customSelect(
        "SELECT 1 FROM pragma_table_info(?) WHERE name = 'deleted_at'",
        variables: [Variable.withString(c.table)],
      ).get())
          .isNotEmpty;
      final rows = await db
          .customSelect(
            'SELECT ${c.column} AS p FROM ${c.table} WHERE ${[
              "COALESCE(${c.column}, '') <> ''",
              if (c.where case final where?) where,
              if (isSoft) 'deleted_at IS NULL',
            ].join(' AND ')}',
          )
          .get();
      return rows.map((r) => vaultFileName(r.read<String>('p')));
    }),
  );
  return names.expand((n) => n).toSet();
}

extension VaultFileKey on VaultFile {
  String get key => '$owner/$fileName';
}

final _unique = RegExp('^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}_(?=.)');
final _unsafe = RegExp(r'[\x00-\x1f/\\:*?"<>|]|\.\.');

/// What a picked file called [name] is kept as: never the name of another
/// one, which would take that one's place. [id] is a uuid.
String uniqueVaultName(String id, String name) {
  final safe = name.replaceAll(_unsafe, ' ').trim();
  // The end tells what it is; file systems allow 255 bytes.
  return '${id}_${String.fromCharCodes(safe.runes.skip(max(0, safe.runes.length - 50)))}';
}

/// What the patient knows the file at [locator] as.
String vaultDisplayName(String locator) => vaultFileName(locator).replaceFirst(_unique, '');

/// Whether the file at [locator] is a PDF, going by its name: all there is
/// before it was read. What it holds counts more (`vaultFileKind`).
bool isVaultPdf(String locator) => vaultFileName(locator).toLowerCase().endsWith('.pdf');
