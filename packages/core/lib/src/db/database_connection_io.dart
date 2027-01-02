import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import '../secure_storage/secure_storage_wrapper.dart';
import 'db_file_guard_io.dart';
import 'db_key.dart';

/// Native (iOS/Android/desktop) executor — the real on-device SQLCipher store.
///
/// SQLCipher is bundled by package:sqlite3's build hook (`source: sqlcipher`
/// in app/pubspec.yaml); nothing needs to be loaded by hand here.
QueryExecutor openExecutor() => LazyDatabase(() async {
      // The shared store — see SecureStorageWrapper for why a fresh
      // FlutterSecureStorage() reads a different file on Android.
      const storage = SecureStorageWrapper.storage;
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$kDbFileName');

      // The v1 key was never applied (spec D7); drop it if an old build left it.
      if (await storage.read(key: kLegacyDbKeyStorageKey) != null) {
        await storage.delete(key: kLegacyDbKeyStorageKey);
      }
      var key = await storage.read(key: kDbKeyStorageKey);
      if (key == null) {
        // Pre-launch builds wrote an unencrypted balsm.db. It cannot be opened
        // with a key, and there are no real users to migrate (spec D7). Only
        // a plaintext file is deleted; an encrypted one throws.
        prepareDbFileForNewKey(file);
        key = generateDbKeyHex();
        await storage.write(key: kDbKeyStorageKey, value: key);
      }
      // Spliced into the PRAGMA below, so it must be exactly the hex shape
      // generateDbKeyHex writes.
      if (!isValidDbKeyHex(key)) throw StateError('stored database key is malformed');
      final hexKey = key;
      return NativeDatabase(
        file,
        setup: (db) {
          db.execute("PRAGMA key = \"x'$hexKey'\"");
          // Fails loudly if SQLCipher isn't the loaded sqlite (plain sqlite
          // returns no row here and would silently store plaintext).
          final v = db.select('PRAGMA cipher_version');
          if (v.isEmpty) throw StateError('SQLCipher not loaded; refusing to open an unencrypted database');
        },
      );
    });

/// An executor for the SQLCipher database file at [path], keyed with the
/// raw 64-hex key [keyHex] (e.g. a backup snapshot staged for a merge). It
/// refuses to open the file without SQLCipher, like [openExecutor].
QueryExecutor openKeyedExecutor(String path, String keyHex) {
  if (!isValidDbKeyHex(keyHex)) throw ArgumentError('database key is malformed');
  return NativeDatabase(
    File(path),
    setup: (db) {
      db.execute("PRAGMA key = \"x'$keyHex'\"");
      if (db.select('PRAGMA cipher_version').isEmpty) {
        throw StateError('SQLCipher not loaded; refusing to open an unencrypted database');
      }
    },
  );
}

/// Opens a database file directly, outside drift (a backup's snapshot).
CommonDatabase openRawDatabase(String path) => sqlite3.open(path);
