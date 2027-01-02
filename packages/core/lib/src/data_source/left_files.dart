import 'package:drift/drift.dart';

import '../domain/value_objects/user_id.dart';
import 'file_store.dart';
import 'vault_references.dart';

/// Files of the vault that no record uses any more: the record was deleted by
/// another phone, given another file, or removed by a screen that left the
/// file. One rule for all of them: such a file is kept for [wait], because
/// the record may still come back and want it, and then it is deleted. It must
/// have been found unused on [days] separate days, too: one look by a clock
/// that is months ahead deletes nothing. A file that is used again meanwhile
/// starts over (a trigger of `sync_schema.dart` forgets it at once).
class LeftFiles {
  const LeftFiles(this._db, this._vault);

  final GeneratedDatabase _db;
  final UserFileStore _vault;

  /// How long a record that comes back finds its file again.
  static const wait = Duration(days: 30);

  /// On how many days it must have been found unused.
  static const int days = 5;

  /// Notes what is unused since when, and deletes what has waited long
  /// enough. Deletes nothing it has not seen unused before.
  Future<void> tidy(DateTime now) async {
    final files = await _vault.listAll();
    final inUse = await vaultFilesInUse(_db);
    final left = Map.fromEntries(files.where((f) => !inUse.contains(f.fileName)).map((f) => MapEntry(f.key, f)));
    final known = await _known();
    final at = now.millisecondsSinceEpoch;
    // Noted by a clock that was ahead: it starts over.
    final today = at ~/ Duration.millisecondsPerDay;
    final isNew = left.keys.where((k) => (known[k]?.since ?? at + 1) > at).toList();
    final isOver = known.entries
        .where((n) => left.containsKey(n.key) && at - n.value.since >= wait.inMilliseconds)
        .where((n) => n.value.days + (n.value.seenOn == today ? 0 : 1) >= days)
        .map((n) => n.key)
        .toList();
    await _db.transaction(() async {
      await Future.forEach(known.keys.where((k) => !left.containsKey(k)), _forget);
      await Future.forEach(
        isNew,
        (k) => _db.customStatement(
          'INSERT OR REPLACE INTO own_sync_left_file (file, since, seen_on) VALUES (?, ?, ?)',
          [k, at, today],
        ),
      );
      await _db.customStatement(
        'UPDATE own_sync_left_file SET days = days + 1, seen_on = ? WHERE COALESCE(seen_on, 0) <> ?',
        [today, today],
      );
      await _db.customStatement(
        'DELETE FROM own_sync_removed_row WHERE at <= ?',
        [at - wait.inMilliseconds],
      );
      await _forgetGone({...inUse, ...files.map((f) => f.fileName)});
    });
    await Future.forEach(isOver, (k) async {
      await _vault.delete(left[k]!.path, scope: UserId.value(left[k]!.owner));
      await _forget(k);
    });
  }

  /// The files waiting to be deleted, by [VaultFileKey.key]: noted as unused
  /// and still so. A backup leaves them out.
  Future<Set<String>> waiting() async {
    final known = await _known();
    if (known.isEmpty) return const {};
    final inUse = await vaultFilesInUse(_db);
    return known.keys.where((k) => !inUse.contains(k.substring(k.indexOf('/') + 1))).toSet();
  }

  /// What sync knows of files that are in neither [names]: not here, and not
  /// on their way.
  Future<void> _forgetGone(Set<String> names) async {
    final paths = (await _db.customSelect('SELECT DISTINCT path FROM own_sync_file').get())
        .map((r) => r.read<String>('path'))
        .where((p) => !names.contains(vaultFileName(p)));
    await Future.forEach(
      paths,
      (p) => _db.customStatement('DELETE FROM own_sync_file WHERE path = ?', [p]),
    );
  }

  Future<Map<String, ({int since, int days, int? seenOn})>> _known() async => Map.fromEntries(
        (await _db.customSelect('SELECT file, since, days, seen_on FROM own_sync_left_file').get()).map(
          (r) => MapEntry(
            r.read<String>('file'),
            (since: r.read<int>('since'), days: r.read<int>('days'), seenOn: r.readNullable<int>('seen_on')),
          ),
        ),
      );

  Future<void> _forget(String key) => _db.customStatement('DELETE FROM own_sync_left_file WHERE file = ?', [key]);
}
