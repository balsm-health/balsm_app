import 'package:core/core.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/ports/account_details_port.dart';

/// [AccountDetailsPort] over the `account_details` table of the encrypted
/// app database, so the details are in its backups.
class DriftAccountDetails implements AccountDetailsPort {
  DriftAccountDetails(this._db);

  final GeneratedDatabase _db;

  static const _columns = [
    'first_name',
    'last_name',
    'handle',
    'bio',
    'gender',
    'nationality',
    'phone',
    'date_of_birth',
    'national_id',
  ];

  static final _insert = 'INSERT INTO account_details (user_id, ${_columns.join(', ')}, updated_at) '
      'VALUES (?, ${_columns.map((_) => '?').join(', ')}, ?) ON CONFLICT(user_id) DO';

  // An update, not a replaced row: change tracking sees which fields moved.
  static final _update = 'UPDATE SET ${[..._columns, 'updated_at'].map((c) => '$c = excluded.$c').join(', ')}';

  @override
  Future<StoredAccountDetails?> read(String userId) async {
    final row = await _db.customSelect(
      'SELECT * FROM account_details WHERE user_id = ?',
      variables: [Variable.withString(userId)],
    ).getSingleOrNull();
    if (row == null) return null;
    return (
      firstName: row.readNullable<String>('first_name'),
      lastName: row.readNullable<String>('last_name'),
      handle: row.readNullable<String>('handle'),
      bio: row.readNullable<String>('bio'),
      gender: row.readNullable<String>('gender'),
      nationality: row.readNullable<String>('nationality'),
      phone: row.readNullable<String>('phone'),
      dateOfBirth: row.readNullable<String>('date_of_birth'),
      nationalId: row.readNullable<String>('national_id'),
    );
  }

  @override
  Future<void> save(String userId, StoredAccountDetails details) => _write('$_insert $_update', userId, details);

  @override
  Future<void> addIfAbsent(String userId, StoredAccountDetails details) => _write('$_insert NOTHING', userId, details);

  @override
  Future<void> delete(String userId) => _db.customUpdate(
        'DELETE FROM account_details WHERE user_id = ?',
        variables: [Variable.withString(userId)],
        updateKind: UpdateKind.delete,
      );

  Future<void> _write(String sql, String userId, StoredAccountDetails d) => _db.customUpdate(
        sql,
        variables: [
          Variable.withString(userId),
          ...[
            d.firstName,
            d.lastName,
            d.handle,
            d.bio,
            d.gender,
            d.nationality,
            d.phone,
            d.dateOfBirth,
            d.nationalId,
          ].map(Variable<String>.new),
          Variable.withInt(DateTime.now().millisecondsSinceEpoch),
        ],
        updateKind: UpdateKind.insert,
      );
}

/// Follows the database: after a restore swapped it, the details are read
/// again.
final accountDetailsPortProvider =
    Provider<AccountDetailsPort>((ref) => DriftAccountDetails(ref.watch(appDatabaseProvider)));
