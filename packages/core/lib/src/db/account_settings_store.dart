import 'package:drift/drift.dart';

/// The settings that go with an account rather than its device, in the
/// encrypted database (`account_settings`), so that they are in the backup
/// and sync.
class AccountSettingsStore {
  const AccountSettingsStore(this._db);

  final GeneratedDatabase _db;

  /// The language of the account [userId]; null when none was saved.
  Future<String?> language(String userId) async {
    final row = await _db.customSelect(
      'SELECT lang FROM account_settings WHERE user_id = ?',
      variables: [Variable.withString(userId)],
    ).getSingleOrNull();
    return row?.readNullable<String>('lang');
  }

  /// [chosenAt] null: only what the app started with, which gives way to what
  /// was chosen on another device.
  Future<void> saveLanguage(String userId, String lang, {DateTime? chosenAt}) => _db.customUpdate(
        'INSERT INTO account_settings (user_id, lang, updated_at) VALUES (?, ?, ?) '
        'ON CONFLICT (user_id) DO UPDATE SET lang = excluded.lang, updated_at = excluded.updated_at',
        variables: [
          Variable.withString(userId),
          Variable.withString(lang),
          Variable.withInt(chosenAt?.millisecondsSinceEpoch ?? 0),
        ],
        updateKind: UpdateKind.insert,
      );
}
