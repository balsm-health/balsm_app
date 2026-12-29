import 'package:drift/drift.dart';

/// The settings that go with an account rather than its device, in the
/// encrypted database (`account_settings`), so that they are in the backup
/// and sync.
class AccountSettingsStore {
  const AccountSettingsStore(this._db);

  final GeneratedDatabase _db;

  Future<({String? lang, String? country})?> read(String userId) async {
    final row = await _db.customSelect(
      'SELECT lang, country FROM account_settings WHERE user_id = ?',
      variables: [Variable.withString(userId)],
    ).getSingleOrNull();
    return row == null ? null : (lang: row.readNullable<String>('lang'), country: row.readNullable<String>('country'));
  }

  /// [chosenAt] null: only what the app started with, which gives way to what
  /// was chosen on another device.
  Future<void> save(String userId, {required String lang, required String country, DateTime? chosenAt}) =>
      _db.customUpdate(
        'INSERT INTO account_settings (user_id, lang, country, updated_at) VALUES (?, ?, ?, ?) '
        'ON CONFLICT (user_id) DO UPDATE SET '
        'lang = excluded.lang, country = excluded.country, updated_at = excluded.updated_at',
        variables: [
          Variable.withString(userId),
          Variable.withString(lang),
          Variable.withString(country),
          Variable.withInt(chosenAt?.millisecondsSinceEpoch ?? 0),
        ],
        updateKind: UpdateKind.insert,
      );
}
