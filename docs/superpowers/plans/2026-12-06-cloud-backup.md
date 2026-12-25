# Cloud Backup (iCloud / Google Drive) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every user can back up their whole phone (all DB tables + every vault file) end-to-end encrypted to iCloud (iPhone default) or Google Drive (Android; iPhone option), restore it on a new phone, and see storage used per category in the Storage sheet.

**Architecture:** A random backup master key (BMK) lives in the platform's synced keychain (iCloud Keychain / Google Block Store) and, wrapped by an Argon2id password, in the backup manifest. Each backup uploads changed vault files (content-addressed names), then a SQLCipher export of the whole DB re-keyed with a BMK sub-key, then the manifest last. Targets sit behind one `BackupStore` interface (CloudKit via a Swift channel, Drive `appDataFolder`); `BackupEngine` and `RestoreEngine` in `packages/core` are pure Dart and tested against an in-memory store.

**Tech Stack:** Flutter/Dart, drift + SQLCipher (`package:sqlite3` hook), `cryptography` (AES-GCM, HKDF, HMAC, Argon2id), `flutter_secure_storage` 10.x, `googleapis` Drive v3 + `google_sign_in`, Swift CloudKit, Kotlin Google Block Store, `workmanager`, riverpod, go_router, i69n.

**Spec:** `docs/superpowers/specs/2026-12-06-cloud-backup-design.md`

## Global Constraints

- Whole feature behind `AppFlags.cloudBackup` = `FeatureFlag('cloud_backup', fallback: false, label: 'Cloud backup')`.
- No plaintext health data on disk at any step (temp files are SQLCipher-encrypted or AES-GCM ciphertext).
- AES-256-GCM for all ciphertext; HKDF-SHA256 for sub-keys; Argon2id via existing `deriveKey` (`memory: 65536, parallelism: 1, iterations: 3, hashLength: 32`).
- Keep exactly 2 DB generations (latest + previous), except a purge run keeps 1.
- Write order every backup: files → DB snapshot → manifest. Never overwrite the manifest before the new DB object exists.
- Password: required on Android and on iPhone+Drive; optional on iPhone+iCloud. Min length 8 (builder's call per spec, recorded here).
- Defaults: backup on Wi-Fi only; "Use cellular" switch; daily OS background run; ~1 h debounce after changes; stale warning when last success > 7 days.
- Telemetry only via `AnalyticsLogger.logEvent`; never file names, table names, item counts or any PHI.
- UI: `EdgeInsetsDirectional` only (never `EdgeInsets.fromLTRB/only`); strings in i69n `messages.i69n.jsonc` + `messages_ar.i69n.jsonc`.
- Dart: declarative collections (`map/where/fold/expand`), no `for` loops for transforms; `forEach` only with tear-offs; `Future.wait`/`Future.forEach` for async.
- iOS deployment target 15.0. No API (server) changes.
- Tests: `cd packages/core && flutter test <file>`; app: `cd app && flutter test <file>`; full: `melos run test`, `melos run analyze`.

## Review Focus

1. **App killed mid-backup** (after files, before manifest) → the previous backup still restores in full. Test in Task 8.
2. **Restore interrupted** (network drop / app killed) then retried → resumes without re-downloading finished objects, ends identical. Test in Task 9.
3. **Cloud storage full** (CloudKit `quotaExceeded`, Drive 403 `storageQuotaExceeded`) → status says storage is full, old backup intact, no retry loop until next trigger. Tests in Tasks 8 and 11.
4. **Backup from a newer app version** (manifest `schemaVersion` > app's) → restore refuses with "update Balsm first" before touching local data. Test in Task 9.
5. **Stale password** (changed on phone A, old one typed on phone B) → clean "wrong password" error, can retry, no partial restore. Test in Task 9.

---

## File Structure

`packages/core/lib/src/backup/` (existing dir)

| File | Responsibility |
|---|---|
| `keys/backup_keys.dart` (new) | BMK generation, HKDF sub-keys, password wrap/unwrap, object naming |
| `keys/backup_key_vault.dart` (new) | Local + cloud custody of the BMK and `backupId` |
| `keys/icloud_keychain_key_store.dart` (new) | iOS synced keychain `CloudKeyStore` |
| `keys/block_store_key_store.dart` (new) | Android Block Store `CloudKeyStore` (MethodChannel client) |
| `manifest/backup_manifest.dart` (new) | Manifest model + binary codec (plaintext header, encrypted body) |
| `store/backup_store.dart` (new, replaces `backup_adapter.dart`) | Path-based object store interface + layout helpers |
| `store/drive_backup_store.dart` (replaces `drive_backup_adapter.dart`) | Drive `appDataFolder` store + Drive-only authorization |
| `store/cloudkit_backup_store.dart` (new, replaces `icloud_backup_adapter.dart`) | CloudKit MethodChannel client |
| `engine/db_snapshotter.dart` (new) | SQLCipher export/import with a given key |
| `engine/vault_backup.dart` (new) | Encrypt/upload and download/restore vault files |
| `engine/backup_engine.dart` (new) | One backup run: ownership, write order, GC, purge |
| `engine/restore_engine.dart` (new) | Discover, resolve key, restore, resumable |
| `backup_service.dart` (rewrite) | App-facing service: settings, triggers, status, telemetry |
| `backup_scheduler.dart` (new) | WorkManager / BGProcessingTask registration |
| `storage_usage.dart` (new) | Per-category on-device storage breakdown |

Deleted at the end (Task 14): `snapshot_service.dart`, `recovery_code.dart`, `backup_adapter.dart`, `drive_backup_adapter.dart`, `icloud_backup_adapter.dart`, `restore_service.dart`, recovery-code parts of `backup_prompts.dart`, their tests.

Native: `app/ios/Runner/CloudKitBackupPlugin.swift`, `app/ios/Runner/Runner.entitlements`; `app/android/app/src/main/kotlin/.../BlockStorePlugin.kt`.

App/modules: `app/lib/balsm_app/flags.dart`, `app/lib/balsm_app/prefs.dart`, `app/lib/brands/balsm/main_balsm.dart:353-384`, `modules/account/lib/src/presentation/screens/backup_settings_screen.dart`, `modules/account/lib/src/presentation/routes.dart`, `app/lib/balsm_app/screens/profile_screen.dart` (router ~384), `app/lib/balsm_app/screens/auth_flow.dart`, `app/lib/balsm_app/screens/storage_sheet.dart`, `modules/deletion/lib/src/application/use_cases/request_deletion_use_case.dart`, `delete_account_now_use_case.dart`.

---

### Task 1: Backup keys

**Files:**
- Create: `packages/core/lib/src/backup/keys/backup_keys.dart`
- Test: `packages/core/test/backup/backup_keys_test.dart`
- Modify: `packages/core/lib/core.dart` (export)

**Interfaces:**
- Consumes: `deriveKey(String, List<int>)` from `backup_key_derivation.dart`; `BackupDecryptException` from `blob_codec.dart`.
- Produces:
  - `class BackupKeys { BackupKeys(Uint8List master); final Uint8List master; static BackupKeys generate(); Future<Uint8List> snapshotKey(); Future<Uint8List> fileKey(); Future<Uint8List> namingKey(); Future<Uint8List> manifestKey(); }` — HKDF-SHA256, empty salt, 32-byte output, info strings `balsm.backup.snapshot.v1`, `balsm.backup.file.v1`, `balsm.backup.naming.v1`, `balsm.backup.manifest.v1`.
  - `class WrappedKey { final Uint8List salt; final Uint8List nonce; final Uint8List mac; final Uint8List cipherText; Map<String, String> toJson(); factory WrappedKey.fromJson(Map<String, dynamic>); }` (base64 fields)
  - `Future<WrappedKey> wrapMaster(Uint8List master, String password)` / `Future<Uint8List> unwrapMaster(WrappedKey w, String password)` (throws `BackupDecryptException`)
  - `Future<String> objectNameFor(Uint8List namingKey, Uint8List plaintext)` = lowercase hex of HMAC-SHA256(namingKey, SHA-256(plaintext)).
  - `const kMinBackupPasswordLength = 8;`

- [ ] **Step 1: Write the failing tests**

```dart
test('sub-keys are 32 bytes, distinct, and stable for one master', () async {
  final k = BackupKeys(Uint8List(32)..fillRange(0, 32, 7));
  final s = await k.snapshotKey(), f = await k.fileKey(), n = await k.namingKey(), m = await k.manifestKey();
  expect({s.length, f.length, n.length, m.length}, {32});
  expect({hex(s), hex(f), hex(n), hex(m)}.length, 4);
  expect(hex(await BackupKeys(k.master).snapshotKey()), hex(s));
});
test('generate() yields different 32-byte masters', () {
  expect(BackupKeys.generate().master.length, 32);
  expect(hex(BackupKeys.generate().master), isNot(hex(BackupKeys.generate().master)));
});
test('wrap/unwrap round-trips; wrong password throws', () async {
  final master = BackupKeys.generate().master;
  final w = await wrapMaster(master, 'correct horse');
  expect(await unwrapMaster(WrappedKey.fromJson(w.toJson()), 'correct horse'), master);
  expect(() => unwrapMaster(w, 'wrong pass'), throwsA(isA<BackupDecryptException>()));
});
test('object names are deterministic per key and differ across keys', () async {
  final data = Uint8List.fromList(utf8.encode('x-ray.pdf bytes'));
  final a = await objectNameFor(Uint8List(32), data);
  expect(a, await objectNameFor(Uint8List(32), data));
  expect(a, isNot(await objectNameFor(Uint8List(32)..[0] = 1, data)));
  expect(a, matches(RegExp(r'^[0-9a-f]{64}$')));
});
```

- [ ] **Step 2: Run** `cd packages/core && flutter test test/backup/backup_keys_test.dart` — Expected: FAIL (undefined `BackupKeys`).
- [ ] **Step 3: Implement** in `keys/backup_keys.dart` with `package:cryptography` (`Hkdf(hmac: Hmac.sha256(), outputLength: 32)`, `Hmac.sha256()`, `Sha256()`, `AesGcm.with256bits()`); `wrapMaster` uses a fresh 16-byte salt → `deriveKey(password, salt)`.
- [ ] **Step 4: Run** same command — Expected: PASS.
- [ ] **Step 5: Commit** `git add packages/core && git commit -m "feat(backup): master key, sub-keys, password wrap"`

---

### Task 2: Key custody (local + iCloud Keychain)

**Files:**
- Create: `packages/core/lib/src/backup/keys/backup_key_vault.dart`, `keys/icloud_keychain_key_store.dart`
- Test: `packages/core/test/backup/backup_key_vault_test.dart`

**Interfaces:**
- Consumes: `SecureStorageWrapper` (`readToken/writeToken/deleteToken`).
- Produces:
  - `class VaultedKey { const VaultedKey(this.backupId, this.master); final String backupId; final Uint8List master; }`
  - `abstract interface class CloudKeyStore { Future<bool> isAvailable(); Future<void> put(VaultedKey key); Future<VaultedKey?> get(); Future<void> delete(); }`
  - `class BackupKeyVault { BackupKeyVault({required SecureStorageWrapper local, CloudKeyStore? cloud}); Future<VaultedKey?> read(); Future<void> write(VaultedKey key); Future<void> delete(); Future<bool> cloudCopyAvailable(); }` — local keys `balsm.backup.bmk` (base64) and `balsm.backup.id`. `read()`: local first, else cloud (and then caches to local). `write()`: always local; cloud only when `cloud?.isAvailable()` is true.
  - `class ICloudKeychainKeyStore implements CloudKeyStore` — its own `FlutterSecureStorage(iOptions: IOSOptions(synchronizable: true, accessibility: KeychainAccessibility.first_unlock))`, keys `balsm.backup.sync.bmk` / `balsm.backup.sync.id`; `isAvailable()` returns `true` (iOS cannot detect iCloud Keychain state). Do **not** change `SecureStorageWrapper._storage`.

- [ ] **Step 1: Write failing tests** with an in-memory `SecureStorageWrapper` fake and a `FakeCloudKeyStore(available: bool)`:

```dart
test('write stores locally and in cloud when available', () async { /* read back both */ });
test('write skips cloud when unavailable', () async { expect(await cloud.get(), isNull); });
test('read falls back to cloud and caches locally', () async {
  await cloud.put(VaultedKey('b1', master));
  expect((await vault.read())!.backupId, 'b1');
  expect(await local.readToken('balsm.backup.id'), 'b1');
});
test('delete clears both copies', () async { expect(await vault.read(), isNull); });
```

- [ ] **Step 2: Run** `flutter test test/backup/backup_key_vault_test.dart` — FAIL.
- [ ] **Step 3: Implement** both files.
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(backup): BMK custody with iCloud Keychain copy`

---

### Task 3: Android Block Store key store

**Files:**
- Create: `app/android/app/src/main/kotlin/<package path>/BlockStorePlugin.kt` (register in `MainActivity`)
- Modify: `app/android/app/build.gradle(.kts)` — add `com.google.android.gms:play-services-auth-blockstore` (latest 16.x)
- Create: `packages/core/lib/src/backup/keys/block_store_key_store.dart`
- Test: `packages/core/test/backup/block_store_key_store_test.dart`

**Interfaces:**
- Consumes: `CloudKeyStore`, `VaultedKey` (Task 2).
- Produces: `class BlockStoreKeyStore implements CloudKeyStore` over `MethodChannel('balsm/blockstore')` with methods:
  - `isE2EEncryptionAvailable` → `bool` (Block Store `isEndToEndEncryptionAvailable()`; `isAvailable()` returns this — false means no screen lock)
  - `store` `{key: 'balsm.backup.bmk', bytes: Uint8List, backupId: String}` → stores with `setShouldBackupToCloud(true)`; backupId stored under key `balsm.backup.id`
  - `retrieve` → `{bytes, backupId}` or `null`
  - `delete` → deletes both keys

- [ ] **Step 1: Write failing tests** using `TestDefaultBinaryMessengerBinding` mock handler: `isAvailable` mirrors `isE2EEncryptionAvailable`; `put` sends both fields; `get` maps reply to `VaultedKey`; `get` returns null on `null` reply.
- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement** Dart client and Kotlin plugin (`Blockstore.getClient(context)`, `StoreBytesData.Builder().setKey(...).setShouldBackupToCloud(true)`, `RetrieveBytesRequest`, `DeleteBytesRequest`).
- [ ] **Step 4: Run** Dart tests — PASS. Then on an Android device with a screen lock: `flutter run`, call store → uninstall → reinstall → retrieve returns the bytes (log only `backupId`, never bytes).
- [ ] **Step 5: Commit** `feat(backup): Android Block Store key store`

---

### Task 4: Manifest

**Files:**
- Create: `packages/core/lib/src/backup/manifest/backup_manifest.dart`
- Test: `packages/core/test/backup/backup_manifest_test.dart`

**Interfaces:**
- Consumes: `WrappedKey`, `BackupKeys.manifestKey()` (Task 1).
- Produces:
  - `class ManifestHeader { int formatVersion /*=2*/; DateTime createdAt; String deviceInstallId; String deviceModel; String platform /*'ios'|'android'*/; String appVersion; WrappedKey? wrappedKey; }`
  - `class ManifestAccount { String id; String type /*'server'|'device_only'*/; String displayName; String? email; String? provider; }`
  - `class FileRef { String owner; String fileName; int bytes; String objectName; }`
  - `class ManifestGeneration { int generation; String dbObject; int dbBytes; int schemaVersion; Map<String, FileRef> files /* key "$owner/$fileName" → ref */; }`
  - `class BackupManifest { ManifestHeader header; List<ManifestAccount> accounts; List<ManifestGeneration> generations /* newest first */; Set<String> get referencedObjects; }`
  - `abstract final class ManifestCodec { static Future<Uint8List> encode(BackupManifest m, Uint8List manifestKey); static ManifestHeader readHeader(Uint8List bytes); static Future<BackupManifest> decode(Uint8List bytes, Uint8List manifestKey); }`
- Byte layout (fixed): `"BLSM"(4) | version=2 (1) | headerLen uint32 BE (4) | header JSON UTF-8 | nonce(12) | mac(16) | AES-GCM(body JSON)`. Body = accounts + generations. `readHeader` needs no key. `decode` throws `BackupDecryptException` on bad magic, version ≠ 2, or MAC failure.

- [ ] **Step 1: Write failing tests**: round-trip equality; `readHeader` works without key and exposes `wrappedKey`; wrong key throws; flipping one ciphertext byte throws; version 1 blob (old `BackupCodec` output) throws `BackupDecryptException('unsupported version')`; `referencedObjects` = union of all generations' `files.values.objectName` + `dbObject`s.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(backup): manifest model and codec`

---

### Task 5: BackupStore interface + Drive store

**Files:**
- Create: `packages/core/lib/src/backup/store/backup_store.dart`, `store/drive_backup_store.dart`
- Create: `packages/core/test/backup/fakes/in_memory_backup_store.dart`
- Test: `packages/core/test/backup/drive_backup_store_test.dart`
- Leave `drive_backup_adapter.dart` in place until Task 14.

**Interfaces:**
- Produces:
  - `abstract interface class BackupStore { Future<void> put(String path, Uint8List bytes); Future<Uint8List?> get(String path); Future<Set<String>> list(String prefix); Future<void> delete(String path); Future<void> deletePrefix(String prefix); }`
  - `class BackupStoreQuotaException implements Exception {}`; `class BackupUnavailableException` (reuse existing one from `drive_backup_adapter.dart` — move it here).
  - `abstract final class BackupPaths { static String root(String id) => 'backup/$id/'; static String manifest(String id) => 'backup/$id/manifest'; static String db(String id, int gen) => 'backup/$id/db/$gen'; static String file(String id, String obj) => 'backup/$id/files/$obj'; static const legacyPrefix = 'balsm-backup-'; }`
  - `class InMemoryBackupStore implements BackupStore` (test fake; `failNextPutAt(String pathPrefix, Object error)` hook for failure tests).
  - `class DriveBackupStore implements BackupStore { DriveBackupStore({required Future<http.Client?> Function() clientFactory}); }` — file `name` = path, parent `appDataFolder`; `list` queries `name contains '<prefix>'` with paging and filters `startsWith(prefix)` client-side; HTTP 403 with reason `storageQuotaExceeded` → `BackupStoreQuotaException`; null client → `BackupUnavailableException`.
  - `Future<http.Client?> driveAppDataClient({bool interactive = false})` — Google authorization for scope `drive.appdata` only, independent of the Balsm login (use `google_sign_in`'s scope authorization API; `interactive: true` shows the account picker). Works on iOS and Android.

- [ ] **Step 1: Write failing tests** with a fake `http.Client` (pattern from existing `drive_backup_adapter` `clientFactory`): put creates then updates same name; get returns bytes / null; list filters prefix across 2 pages; delete/deletePrefix; 403 quota → `BackupStoreQuotaException`; null client → `BackupUnavailableException`.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(backup): path-based BackupStore and Drive implementation`

---

### Task 6: DB snapshotter (SQLCipher export/import)

**Files:**
- Create: `packages/core/lib/src/backup/engine/db_snapshotter.dart`
- Test: `packages/core/test/backup/db_snapshotter_test.dart`

**Interfaces:**
- Consumes: `AppDatabase` (`customStatement`, `customSelect`), `kDbFileName`, `isValidDbKeyHex`.
- Produces: `class DbSnapshotter { DbSnapshotter(GeneratedDatabase db, {required Directory tempDir}); Future<File> export(Uint8List snapshotKey); Future<void> importInto({required File snapshot, required Uint8List snapshotKey, required File target, required String targetKeyHex}); Future<int> schemaVersionOf(File snapshot, Uint8List snapshotKey); Future<int> sourceBytes(); }` — `sourceBytes` = main DB file + `-wal` size.
- `export`: `ATTACH DATABASE '<tempDir>/snap.db' AS bk KEY "x'<hex>'"; SELECT sqlcipher_export('bk'); PRAGMA bk.user_version = <current>; DETACH DATABASE bk;` Returns that file. Caller deletes it.
- `importInto`: opens `snapshot` with its key via `package:sqlite3`, attaches `target` with `targetKeyHex`, `sqlcipher_export`, copies `user_version`. Target must not exist.

- [ ] **Step 1: Write failing tests** (skip with reason if `PRAGMA cipher_version` returns no row on the host):
  - export → open snapshot with the key → same rows as source in 2 tables;
  - opening the snapshot with a different key fails;
  - snapshot file's first 16 bytes ≠ `'SQLite format 3\u0000'` (encrypted);
  - `importInto` → open target with target key → same rows; `user_version` preserved;
  - no file in `tempDir` other than `snap.db` after export.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(backup): SQLCipher snapshot export/import`

---

### Task 7: Vault file backup

**Files:**
- Modify: `packages/core/lib/src/data_source/file_store.dart` — add `Future<List<VaultFile>> listAll();` with `class VaultFile { final String owner; final String fileName; }`
- Modify: `impl/encrypted_file_store.dart` (scan `<root>/*/*.enc`), `impl/web_encrypted_file_store.dart` (return `[]`; web out of scope), `app/lib/balsm_app/vault/memory_file_store.dart`
- Create: `packages/core/lib/src/backup/engine/vault_backup.dart`
- Test: `packages/core/test/backup/vault_backup_test.dart`, extend `packages/core/test/data_source/encrypted_file_store_test.dart` (or nearest existing) for `listAll`

**Interfaces:**
- Consumes: `UserFileStore.read/save`, `BackupStore`, `BackupPaths`, `objectNameFor`, `BackupKeys.fileKey/namingKey`, `FileRef`.
- Produces:
  - `Future<Map<String, FileRef>> uploadVault({required UserFileStore vault, required BackupStore store, required String backupId, required BackupKeys keys, required Set<String> alreadyUploaded, Set<String> excludeOwners = const {}, void Function(int done, int total)? onProgress})` — calls `onProgress` after each file (done counts skipped + uploaded); returns `"$owner/$fileName"` → FileRef for every vault file not owned by `excludeOwners`; uploads only object names not in `alreadyUploaded` (identical bytes share one object). File ciphertext = `nonce(12) ‖ ciphertext ‖ mac(16)` with `fileKey`.
  - `Future<void> restoreVault({required Map<String, FileRef> files, required UserFileStore vault, required BackupStore store, required String backupId, required BackupKeys keys, required Directory cacheDir})` — downloads to `cacheDir/<objectName>` if absent (resume), decrypts, `vault.save(ref.fileName, bytes, scope: UserId(ref.owner))`, deletes the cache file after save.

- [ ] **Step 1: Write failing tests**: 3 files across 2 owners → 3 puts; second call with the returned object names as `alreadyUploaded` → 0 puts; identical bytes under 2 file names → 1 put, 2 refs with the same `objectName`, both restorable; `excludeOwners: {'u2'}` → no u2 refs; restore into empty vault → `vault.read(fileName, scope: UserId(owner))` equals original bytes; restore with a cached object present → store `get` not called for it; stored object bytes contain no plaintext substring.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(backup): content-addressed vault file backup/restore`

---

### Task 8: BackupEngine

**Files:**
- Create: `packages/core/lib/src/backup/engine/backup_engine.dart`
- Test: `packages/core/test/backup/backup_engine_test.dart`

**Interfaces:**
- Consumes: Tasks 1, 2, 4, 5, 6, 7.
- Produces:
  - `abstract interface class BackupAccountsReader { Future<List<ManifestAccount>> accounts(); }`
  - `class DeviceIdentity { final String installId; final String model; final String platform; final String appVersion; }`
  - `sealed class BackupRunResult` → `BackupCompleted(DateTime at, int totalBytes, int filesUploaded)`, `BackupOwnedElsewhere(String deviceModel, DateTime lastAt)`, `BackupNeedsPassword()`, `BackupInsufficientSpace(int neededBytes)`.
  - `class BackupEngine { BackupEngine({required BackupStore store, required BackupKeyVault keyVault, required DbSnapshotter db, required UserFileStore vault, required BackupAccountsReader accounts, required DeviceIdentity device, required SecureStorageWrapper local, required Future<int> Function() freeBytes, void Function(int done, int total)? onProgress, DateTime Function()? now}); Future<BackupRunResult> run({required bool passwordRequired, Set<String> purgeAccounts = const {}, bool takeOver = false}); Future<void> setPassword(String? password); Future<void> deleteAll(); Future<void> startSeparateBackup(); }`
- Algorithm for `run`:
  1. `keyVault.read()`; if null → generate BMK + random `backupId` (UUID v4) and `write`.
  2. Read manifest header if present. If `header.deviceInstallId != device.installId` and not `takeOver` and local `balsm.backup.pending_takeover != backupId` → `BackupOwnedElsewhere`.
  3. If `passwordRequired` and the manifest (or, on a first run, the pending local wrapped key) has no `wrappedKey` → `BackupNeedsPassword`, nothing uploaded.
  4. Free space: if `await freeBytes() < await db.sourceBytes()` → `BackupInsufficientSpace(sourceBytes)`, nothing uploaded.
  5. `uploadVault` (passing `onProgress`) with `alreadyUploaded` = existing manifest's referenced objects ∩ `store.list(files prefix)`.
  6. `db.export(snapshotKey)` → `put(BackupPaths.db(id, prevGen+1))` → delete temp file.
  7. Write manifest: header (this device, `wrappedKey` carried over), accounts from reader minus `purgeAccounts`, generations `[new, previous]` (or `[new]` when `purgeAccounts` non-empty). Clear `pending_takeover`.
  8. GC: delete `db/*` and `files/*` not in `referencedObjects`. Delete `BackupPaths.legacyPrefix*` objects.
  - `purgeAccounts`: passed to `uploadVault(excludeOwners:)`; the DB export is taken after the caller has deleted that account's rows.
  - `setPassword(p)`: `wrapMaster` → store wrapped key locally (`balsm.backup.wrapped_key`, JSON) and, if a manifest exists, rewrite it with the new header (no re-upload of db/files); `null` removes it.
  - `startSeparateBackup()`: new BMK + `backupId`, overwrite vault copy (old backup left to its owner).

- [ ] **Step 1: Write failing tests** (InMemoryBackupStore, fakes):
  - first run uploads N files, 1 db, 1 manifest; manifest decodes with BMK; `BackupCompleted`.
  - second run with no changes uploads 0 files, new db gen; 2 generations kept; third run → gen 1 deleted.
  - **killed mid-backup**: `failNextPutAt('backup/<id>/db/', StateError())` → run throws; manifest bytes unchanged; a RestoreEngine-style decode of the old manifest still references only existing objects.
  - **quota**: store throws `BackupStoreQuotaException` on put → run rethrows it; manifest unchanged.
  - ownership: header from other install id → `BackupOwnedElsewhere`; with `takeOver: true` → completes and header now has this install id.
  - purge: `purgeAccounts: {'u2'}` → manifest has 1 generation, no u2 account, no u2 file objects remain in store.
  - legacy `balsm-backup-u1.aes` deleted after success.
  - `setPassword('pw12345678')` → `readHeader().wrappedKey` unwraps to BMK.
  - free space below DB size → `BackupInsufficientSpace`, store has no new objects.
  - `onProgress` receives `(1,3)`, `(2,3)`, `(3,3)` for 3 files.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(backup): backup engine with ownership, GC and purge`

---

### Task 9: RestoreEngine

**Files:**
- Create: `packages/core/lib/src/backup/engine/restore_engine.dart`
- Test: `packages/core/test/backup/restore_engine_test.dart`

**Interfaces:**
- Consumes: Tasks 1, 2, 4, 5, 6, 7; `AppDatabase.schemaVersion`.
- Produces:
  - `class BackupCandidate { final String backupId; final ManifestHeader header; }`
  - `sealed class KeyResolution` → `KeyResolved(BackupKeys keys)`, `PasswordNeeded()`, `Unrecoverable()` (no keychain copy and no `wrappedKey`).
  - `sealed class RestoreProgress` → `RestoreStep(String stage /*'manifest'|'database'|'files'*/, double fraction)`, `RestoreDone(List<ManifestAccount> accounts)`.
  - `class RestoreNewerVersionException`, `class RestoreWrongPasswordException`, `class RestoreInsufficientSpaceException { final int neededBytes; }`.
  - `class RestoreEngine { RestoreEngine({required BackupStore store, required BackupKeyVault keyVault, required SecureStorageWrapper local, required UserFileStore vault, required Directory workDir, required File dbFile, required Future<void> Function() closeDb, required int appSchemaVersion, required Future<int> Function() freeBytes}); Future<List<BackupCandidate>> discover(); Future<KeyResolution> resolveKey(BackupCandidate c, {String? password}); Stream<RestoreProgress> restore(BackupCandidate c, BackupKeys keys); }`
- `discover`: list `backup/` → for each `backup/<id>/manifest` → `readHeader`; sort by `createdAt` desc.
- `resolveKey`: vault copy with matching `backupId` → `KeyResolved`; else `password` given → unwrap (`RestoreWrongPasswordException` on failure); else `wrappedKey != null` → `PasswordNeeded`; else `Unrecoverable`.
- `restore` steps: decode manifest → if `generations.first.schemaVersion > appSchemaVersion` throw `RestoreNewerVersionException` **before** any local write → free space: needed = `dbBytes × 2 + Σ file bytes − bytes already cached in workDir`; if `freeBytes()` < needed throw `RestoreInsufficientSpaceException(needed)` before any download or local write → download db gen to `workDir/<id>/db_<gen>` (skip if present) → if `importInto` fails, try next generation → `closeDb()` → move existing `dbFile` aside as `<dbFile>.pre-restore` → new local key `generateDbKeyHex()` written to `kDbKeyStorageKey` → `importInto(target: dbFile)` → `DELETE FROM sync_outbox; DELETE FROM sync_cursor;` → `restoreVault` (cache in `workDir/<id>/files`) → `keyVault.write(VaultedKey(id, master))` → `local.writeToken('balsm.backup.pending_takeover', id)` → delete `.pre-restore` and `workDir/<id>` → `RestoreDone(accounts)`. On any failure after the move, restore the `.pre-restore` file and old key.

- [ ] **Step 1: Write failing tests** (build a backup with `BackupEngine` on an in-memory store, restore into a fresh temp dir):
  - discover lists 2 backups newest first.
  - resolveKey: keychain hit → `KeyResolved`; no keychain + wrappedKey → `PasswordNeeded`; **stale password** → `RestoreWrongPasswordException`, then correct password → `KeyResolved`; neither → `Unrecoverable`.
  - full restore → rows equal, vault files equal, `sync_outbox` and `sync_cursor` empty, `pending_takeover` set, emits `RestoreDone` with manifest accounts.
  - **newer version**: manifest `schemaVersion = appSchemaVersion + 1` → throws `RestoreNewerVersionException`; local `dbFile` bytes unchanged.
  - corrupt latest db object → falls back to previous generation.
  - free space below needed → `RestoreInsufficientSpaceException` with the computed bytes; store `get` never called for db/files; local `dbFile` unchanged.
  - **interrupted**: store throws on the 2nd file `get` → stream errors, old db restored; retry → completes, and `get` is not called again for the db object or the 1st file.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(backup): resumable restore engine`

---

### Task 10: CloudKit store (iOS)

**Files:**
- Create: `app/ios/Runner/CloudKitBackupPlugin.swift` (register in `AppDelegate.swift`)
- Modify: `app/ios/Runner/Runner.entitlements` (+ Xcode capability): `com.apple.developer.icloud-services = [CloudKit]`, `com.apple.developer.icloud-container-identifiers = [iCloud.<bundle id>]`
- Create: `packages/core/lib/src/backup/store/cloudkit_backup_store.dart`
- Test: `packages/core/test/backup/cloudkit_backup_store_test.dart`

**Interfaces:**
- Consumes: `BackupStore`, `BackupStoreQuotaException`, `BackupUnavailableException` (Task 5).
- Produces: `class CloudKitBackupStore implements BackupStore` over `MethodChannel('balsm/cloudkit')`; methods `put{path, bytes}`, `get{path}`, `list{prefix}`, `delete{path}`, `deletePrefix{prefix}`, `accountStatus` → `'available'|'noAccount'|'restricted'|'temporarilyUnavailable'`. Platform errors: code `quota` → `BackupStoreQuotaException`, `noAccount` → `BackupUnavailableException`.
- Swift: private database, default zone; record type `BackupObject`, recordName = path, field `asset: CKAsset` (temp file written then deleted), field `path: String` (queryable + sortable index for `BEGINSWITH` list). `CKError.quotaExceeded` → `quota`. Save with `.allKeys` policy (overwrite).

- [ ] **Step 1: Write failing Dart tests** with a mocked channel: each method's arguments; `quota` / `noAccount` mapping; `get` null when channel returns null.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement** Dart + Swift.
- [ ] **Step 4: Run** Dart tests — PASS. On a device signed in to iCloud: put/list/get/delete via a debug button or integration test; confirm records in CloudKit Console (Development). Deploy the `BackupObject` schema to Production in CloudKit Console before release (add to release checklist in `docs/google-drive-backup-setup.md` → renamed in Task 14).
- [ ] **Step 5: Commit** `feat(backup): CloudKit backup store`

---

### Task 11: BackupService rewrite + scheduling

**Files:**
- Rewrite: `packages/core/lib/src/backup/backup_service.dart`
- Create: `packages/core/lib/src/backup/backup_scheduler.dart`
- Modify: `packages/core/lib/src/backup/backup_debouncer.dart` (keep 1 h window; emit unchanged event), `sync_status.dart` (add `SyncState.quotaFull`, `SyncState.ownedElsewhere`, `SyncState.needsPassword`, `SyncState.lowSpace`, `SyncState.paused`, and `bool get stale` = `lastSyncedAt` older than 7 days)
- Modify: `app/pubspec.yaml` (+ `workmanager`), `app/ios/Runner/Info.plist` (`BGTaskSchedulerPermittedIdentifiers` = `health.balsm.backup.daily`; `UIBackgroundModes` += `processing`)
- Modify: `app/lib/balsm_app/prefs.dart` — `backupEnabled` (bool, false), `backupTarget` (`'icloud'|'drive'`, platform default), `backupCellular` (bool, false), `backupConsentAt` (ISO string, null)
- Modify: `app/lib/brands/balsm/main_balsm.dart:353-384` — wire new service, drop `restoreServiceProvider` override (replaced by `restoreEngineProvider`)
- Test: rewrite `packages/core/test/backup/backup_service_test.dart`

**Interfaces:**
- Consumes: `BackupEngine`, `BackupRunResult`, `SyncStatusNotifier`, `AnalyticsLogger`, `connectivityOnlineStream`.
- Produces:
  - `enum BackupTarget { icloud, drive }`
  - `class BackupSettings { final bool enabled; final BackupTarget target; final bool cellular; }`
  - `class BackupService { BackupService({required EventBus bus, required BackupEngine Function(BackupTarget) engineFor, required SyncStatusNotifier status, required AnalyticsLogger analytics, required Future<BackupSettings> Function() settings, required Future<bool> Function() onWifi, Stream<bool>? onlineStream}); Future<void> flush({bool manual = false}); Future<void> hydrateStatus(); Future<void> onAccountDeleted(String userId, {required bool lastAccount}); void dispose(); }`
  - Also on `BackupService`: `Future<void> setPassword(String? password)`, `Future<void> deleteBackup()`, `Future<void> backUpSeparately()`, `Future<void> switchTarget(BackupTarget to, {required bool deleteOld})` (full backup to `to`, then `deleteAll()` on the old engine when `deleteOld`), `bool passwordRequiredFor(BackupTarget t)` = Android or `t == drive`.
  - Also: `class BackupProgress { final int filesDone; final int filesTotal; }` and `final backupProgressProvider = StateProvider<BackupProgress?>((_) => null)` (set during a run, null after); `Future<void> pauseAutomatic()` (local `balsm.backup.paused = '1'`; every `flush`, manual included, is skipped and status = `paused`); `Future<bool> isPaused()`; `Future<void> resume()` (clears the flag, then `flush(manual: true)`); `Future<void> onDeletionCancelled()` (= `flush(manual: true)`).
  - Flag off: bootstrap's `settings()` returns `enabled: false` when `AppFlags.cloudBackup` is off, so no run happens; nothing is deleted.
  - `final backupServiceProvider` (same name, now this type); `final restoreEngineProvider = Provider<RestoreEngine>(...)` (overridden in bootstrap).
  - `Future<void> registerBackupScheduler()` — Android `Workmanager().registerPeriodicTask('health.balsm.backup.daily', ..., frequency: Duration(hours: 24), constraints: Constraints(networkType: NetworkType.unmetered))`; iOS processing task with the same id; callback boots a minimal container and calls `flush()`.
- `flush` rules: skip if not enabled; skip non-manual runs when `!cellular && !await onWifi()`; map results → status: `BackupCompleted` → `synced` (+ telemetry `backup_completed {target, duration_ms, size_bucket, files_bucket}`), `BackupOwnedElsewhere` → `ownedElsewhere`, `BackupNeedsPassword` → `needsPassword`, `BackupInsufficientSpace` → `lowSpace` (message carries `neededBytes`), `BackupStoreQuotaException` → `quotaFull` (no auto-retry until next trigger), other errors → `offline`/`error` + dirty flag + retry on reconnect (existing behaviour) + `backup_failed {target, error_class}`. Size buckets: `<10MB, 10-100MB, 100MB-1GB, >1GB`; files buckets `0, 1-10, 11-100, >100`.

- [ ] **Step 1: Write failing tests**: disabled → engine not called; cellular off + not Wi-Fi → skipped, manual → runs; each result → expected `SyncState`; quota → `quotaFull` and online event does not retry; generic error → dirty + retries on online; telemetry props contain only the allowed keys (assert key set equality); `stale` true for 8-day-old timestamp; paused → manual and automatic flush both skipped, status `paused`, `resume()` runs one backup; `onDeletionCancelled()` runs a manual backup; flag off → engine never called; progress provider goes non-null during run and null after.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement** + wiring + scheduler. **Step 4: Run** tests — PASS; `cd app && flutter build ios --no-codesign --debug` and `flutter build apk --debug` succeed.
- [ ] **Step 5: Commit** `feat(backup): backup service, status states and daily scheduling`

---

### Task 12: Storage sheet target picker, settings screen, password, flag

**Files:**
- Modify: `app/lib/balsm_app/flags.dart` — add `AppFlags.cloudBackup` (see Global Constraints) and include in `all`
- Modify: `app/lib/balsm_app/storage_target.dart` — `isAvailable`: `local` always; `icloud` when flag on and iOS; `gdrive` when flag on; `balsmCloud` false ("Coming soon"). Fix the stale "not wired" note at lines 42-52.
- Rewrite: `app/lib/balsm_app/screens/storage_sheet.dart` to the design's `storage.jsx` `StorageSyncSheet` provider-card layout (port via the `apply-design` skill, `ds_sync.py map storage.jsx`): cards This device (always on) / iCloud / Google Drive / Balsm Cloud; selecting a card → "Connecting to …" → backup moves there. Remove the per-category cloud map from the sheet (`_CategoryRow` list) but keep the care-team Balsm Cloud switch (`careSyncsToCloud`) as its own row. `syncTargetsFor` / `locSummary` / `CategorySyncBody` are also used by `app/lib/balsm_app/widgets/data_loc_pill.dart` on many screens, so keep them and change their meaning: `syncTargetsFor(category, s)` = `[active backup target]` when backup is on (same for every category) `+ balsmCloud` for care when `careSyncsToCloud`; `CategorySyncBody` becomes a read-only body ("Backed up to iCloud with the rest of your data" / "Only on this phone") with an "Open storage" button → `showStorageSync`. Leave a slot for the Breakdown section (Task 15). "Backup settings" row links to `/account/backup`.
- Rewrite: `modules/account/lib/src/presentation/screens/backup_settings_screen.dart`
- Create: `modules/account/lib/src/presentation/widgets/backup_password_sheet.dart`
- Modify: `modules/account/lib/src/presentation/routes.dart` — `GoRoute(path: '/account/backup', name: 'account.backup', builder: (_, __) => const BackupSettingsScreen())`; mount where `profile_screen.dart` router (~line 384) lists settings routes
- Modify: i18n — `modules/account/lib/src/i18n/messages.i69n.jsonc` + `messages_ar.i69n.jsonc`; app storage strings (`app/lib/balsm_app/i18n/`)
- Test: `modules/account/test/backup_settings_screen_test.dart`, `app/test/storage_sheet_test.dart`

**Interfaces:**
- Consumes: `backupServiceProvider` (`flush(manual: true)`, `setPassword`, `deleteBackup`, `backUpSeparately`, `switchTarget`, `passwordRequiredFor`), `BackupSettings`, `BackupTarget`, `SyncState` values, `kMinBackupPasswordLength`.
- Produces:
  - `Future<String?> showBackupPasswordSheet(BuildContext, {required bool required})` (returns password or null if skipped; Skip hidden when `required`).
  - `StorageTarget.toBackupTarget()` → `BackupTarget?` (`local`/`balsmCloud` → null).
  - Storage sheet public slot: `Widget storageBreakdownSlot(BuildContext)` defaulting to `SizedBox.shrink()` (filled in Task 15).
- **Storage sheet behaviour:** active card = `local` when backup is off, else the current target, with status line (last backup, `stale` warning, `quotaFull` / `ownedElsewhere` / `needsPassword` messages; `ownedElsewhere` → "Back up this phone separately" → `backUpSeparately`). Picking iCloud/Drive while off → turn backup on with that target (password sheet `required: passwordRequiredFor(t)`; cancel reverts). Picking another cloud while on → `switchTarget(t, deleteOld: <answer to "Delete the backup in X?">)`. Picking This device while on → confirm "Stop backing up?" → `enabled = false` (offer Delete backup). iCloud card hidden on Android.
- **Progress / space / flag-off:** while `backupProgressProvider` is non-null the active card shows "Backing up N of M files"; `lowSpace` shows "Free up X on this phone"; `paused` shows "Backup paused" — turning on (card or switch) while paused shows "Your backup from <date> will be replaced — restore it instead?" with Restore (Task 13 flow) / Replace (`resume()`). Flag off: cloud cards hidden; if the key vault holds a `backupId`, a row "Your backup in <target> is kept · Restore" opens the restore flow (Task 13; route stub until then).
- **Settings screen rows:** on/off; status (last backup + size); Back up now; Use cellular; Password (set / change; remove only on iOS+iCloud); Delete backup (confirm). iOS+iCloud without password → banner "Add a password so you can restore even if…" with dismiss (stored in prefs).

- [ ] **Step 1: Write failing widget tests**:
  - data-location pill: backup off → "This device only"; backup on Drive → "Device + Google Drive" for meds and records alike; its sheet shows the read-only body and "Open storage".
  - storage sheet: Android → no iCloud card; Balsm Cloud card shows "Coming soon" and is not tappable; flag off → only This device enabled; picking Drive on Android opens required password sheet, cancel keeps This device active; iOS picking iCloud opens optional sheet with Skip; switching iCloud → Drive asks "Delete the backup in iCloud?" and calls `switchTarget(drive, deleteOld: true)`; care-team switch still present and toggles `careCloudSync`; `quotaFull` renders storage-full message; progress `BackupProgress(120, 450)` renders "120 of 450"; `lowSpace` renders free-up message; paused + turn on → replace-warning dialog; flag off with stored `backupId` → "kept · Restore" row and no cloud cards.
  - settings: password < 8 chars → error, no save; remove-password hidden on Android; banner shown for iOS+iCloud without password, hidden after dismiss.
- [ ] **Step 2: Run** `cd modules/account && flutter test test/backup_settings_screen_test.dart` and `cd app && flutter test test/storage_sheet_test.dart` — FAIL.
- [ ] **Step 3: Implement** (`EdgeInsetsDirectional`, en + ar strings, `backup_enabled {target}` telemetry on enable).
- [ ] **Step 4: Run** — PASS; `melos run analyze` clean.
- [ ] **Step 5: Commit** `feat(backup): storage sheet target picker, backup settings and password`

---

### Task 13: Consent prompt + restore flow

**Files:**
- Create: `app/lib/balsm_app/screens/backup_consent_sheet.dart`, `app/lib/balsm_app/screens/restore_flow.dart`
- Modify: `app/lib/balsm_app/screens/auth_flow.dart` — "Restore from backup" entry above the welcome screen's sign-in options (first launch / no local accounts; shown even when the flag is off if a backup is discoverable)
- Modify: `app/lib/balsm_app/screens/remove_device_account.dart` — backup guard before removal (Profile "Remove from this phone" and Unlock "Start over" at `auth_flow.dart:862` both go through it)
- Modify: `app/lib/balsm_app/shell.dart` — call `maybeShowBackupConsent` once on launch for already-onboarded users
- Modify: `modules/account/lib/src/presentation/screens/backup_settings_screen.dart` — "Restore from backup" row → `RestoreFlow(replaceExisting: true)`
- Modify: app i18n files (same pattern as the screens above)
- Test: `app/test/backup_consent_sheet_test.dart`, `app/test/restore_flow_test.dart`

**Interfaces:**
- Consumes: `restoreEngineProvider` (`discover/resolveKey/restore`), `driveAppDataClient(interactive: true)`, `CloudKitBackupStore`, `PatientAppPrefs.backupConsentAt/backupEnabled`, `rekeyOwner(db, from:, to:, dropOutbox: true)`, `rekeyOwnerFiles`.
- Produces: `Future<void> maybeShowBackupConsent(BuildContext, WidgetRef)` (called after onboarding completes **and** on app launch from `shell.dart`; no-op when flag off, `backupConsentAt != null`, or previously declined); `class RestoreFlow extends ConsumerStatefulWidget { const RestoreFlow({bool replaceExisting = false}); }`; `Future<bool> guardRemovalWithBackup(BuildContext, WidgetRef)` — returns true to proceed with removal.
- Removal guard: if the key vault holds a `backupId` or `restoreEngine.discover()` finds one → sheet "You have a backup from <date>" with **Restore from backup** (opens `RestoreFlow(replaceExisting: true)`, returns false) / **Remove anyway** (`backupService.pauseAutomatic()` **before** returning true) / Cancel (false). No backup → true.
- Free space: `RestoreInsufficientSpaceException` → "Free up X on this phone, then try again".
- Consent: Accept → `backupConsentAt = now`, `backupEnabled = true`, then password sheet (required on Android, optional on iOS); Decline → store declined, Settings keeps a quiet reminder.
- Restore flow states: choose source (iOS: iCloud auto-checked + "Restore from Google Drive" button; Android: Drive account picker) → list candidates (device model + date) when > 1 → key resolution (`PasswordNeeded` → password field, wrong password message, retry; `Unrecoverable` → plain explanation + "Start fresh") → `RestoreNewerVersionException` → "Update Balsm to restore this backup" → progress (stage + fraction) → if phone already has data, confirm dialog before start → `RestoreDone`:
  - each `device_only` account → enters as today;
  - each `server` account → sign-in screen pre-filled with `email`/`provider`; signing in to the **same** id → enter; the care-team sync service then runs its normal pull (its cursor was cleared by restore, so it fetches everything); "I can't sign in" or a different account id → choice: keep as device-only (`rekeyOwner` + `rekeyOwnerFiles` to a new local id) or discard (`deleteOwnerFiles` + delete rows).
- `closeDb` for `RestoreEngine` = close the open `AppDatabase`; after `RestoreDone` the flow calls `ref.invalidate(appDatabaseProvider)` so every provider reopens the restored file.
- Telemetry: `restore_started {target}`, `restore_completed {target, key_source: 'keychain'|'password'}`, `restore_failed {target, error_class}`.

- [ ] **Step 1: Write failing widget tests** with a fake `RestoreEngine`: two candidates → list shown; `PasswordNeeded` → field, wrong password message, then success; `Unrecoverable` → explanation + Start fresh; newer version → update message, engine `restore` not called; `RestoreDone` with a server account → sign-in prefilled email; "I can't sign in" → keep-as-device-only calls `rekeyOwner(..., dropOutbox: true)`; consent accept on Android → required password sheet; consent shown once; consent shown on launch for an onboarded user with no consent record; removal guard with a backup → Remove anyway calls `pauseAutomatic()` before the remover runs, Restore opens the flow and the remover is not called; no backup → remover runs; Settings "Restore from backup" shows the replace confirm; insufficient space → free-up message.
- [ ] **Step 2: Run** `cd app && flutter test test/restore_flow_test.dart test/backup_consent_sheet_test.dart` — FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** — PASS. Manual on device: back up on phone A (Android with screen lock), wipe/reinstall, restore with keychain (Google device restore) and with password; repeat on iPhone with iCloud; then iPhone(Drive) → Android with password.
- [ ] **Step 5: Commit** `feat(backup): consent prompt and restore flow`

---

### Task 14: Account deletion purge + legacy removal

**Files:**
- Modify: `modules/deletion/lib/src/application/use_cases/request_deletion_use_case.dart`, `delete_account_now_use_case.dart`, `cancel_deletion_use_case.dart` — after the server accepts, call a new port `BackupErasurePort.eraseAccount(String userId, {required bool lastAccount})`; implemented in app bootstrap by `BackupService.onAccountDeleted` (single account → `engine.deleteAll()`; multi-account → delete rows/files locally first, then `engine.run(purgeAccounts: {userId})`); if offline, persist `balsm.backup.pending_purge=<userId>` and run at next launch before anything else
- Create: `modules/deletion/lib/src/application/ports/backup_erasure_port.dart`
- Delete: `snapshot_service.dart`, `recovery_code.dart`, `backup_adapter.dart`, `drive_backup_adapter.dart`, `icloud_backup_adapter.dart`, `restore_service.dart`, recovery-code dialog in `backup_prompts.dart`, and tests `recovery_code_test.dart`, `snapshot_excludes_cache_test.dart`, `blob_codec_test.dart` (keep `blob_codec.dart` only if still referenced; else delete)
- Modify: `app/lib/balsm_app/screens/storage_sheet.dart:27` comment and `storage_target.dart:42-52` (Drive/iCloud now available); exclude `balsm.db` and `vault/` from Android Auto Backup in `data_extraction_rules.xml` / `full_backup_content.xml` (a restored DB without its key is useless and confusing); rename `docs/google-drive-backup-setup.md` → `docs/cloud-backup-setup.md` (Drive OAuth, CloudKit container + schema deploy, Block Store, Info.plist keys); `CHANGELOG.md` line ending with the PR link
- Test: `modules/deletion/test/backup_erasure_test.dart`, `packages/core/test/backup/backup_service_test.dart` (pending purge)

**Interfaces:**
- Consumes: `BackupService.onAccountDeleted`, `BackupEngine.run(purgeAccounts:)`, `deleteAll()`.
- Produces: `abstract interface class BackupErasurePort { Future<void> eraseAccount(String userId, {required bool lastAccount}); Future<void> onDeletionCancelled(); }` + `backupErasurePortProvider`. `cancel_deletion_use_case.dart` calls `onDeletionCancelled()` after the server confirms the cancel (→ `BackupService.onDeletionCancelled`, a full backup).

- [ ] **Step 1: Write failing tests**: deletion use case calls port once after success, never on failure; `lastAccount: true` → `deleteAll`; `false` → `run(purgeAccounts: {id})`; offline → pending flag written, next `hydrateStatus()` runs the purge and clears the flag; cancel use case calls `onDeletionCancelled()` once after success, never on failure.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement** + deletions.
- [ ] **Step 4: Run** `melos run analyze && melos run test` — all PASS, no references to deleted files (`grep -rn "RecoveryCode\|SnapshotService\|DriveBackupAdapter\|ICloudBackupAdapter\|RestoreService" packages app/lib modules` → empty).
- [ ] **Step 5: Commit** `feat(backup): erase account from backup on deletion; remove legacy backup`

---

### Task 15: Storage breakdown

**Files:**
- Create: `packages/core/lib/src/backup/storage_usage.dart`
- Modify: `packages/core/lib/src/backup/store/drive_backup_store.dart` — add `Future<CloudQuota?> quota()` (Drive `about.get(fields: 'storageQuota')`)
- Modify: `packages/core/lib/src/backup/backup_service.dart` — expose `Future<int?> lastBackupBytes()` (from manifest: latest generation `dbBytes` + its files' `bytes`) and `Future<CloudQuota?> quota()` (Drive only, else null)
- Modify: `app/lib/balsm_app/screens/storage_sheet.dart` — fill `storageBreakdownSlot` with the design's Breakdown section (`storage.jsx` lines ~163-180: row = icon + label + "12.4 MB" + `UsageBar`)
- Modify: app storage i18n (en + ar) — row labels below
- Path matching: DB columns hold the vault locator returned by `EncryptedFileStore.save` — `'<userId>/<fileName>.enc'` (`encrypted_file_store.dart:104`); match against `listAll()` entries as `'${owner}/${fileName}.enc'`. If a stored value lacks the `.enc` suffix or owner prefix (older rows), normalize before matching.
- Test: `packages/core/test/backup/storage_usage_test.dart`, extend `app/test/storage_sheet_test.dart`, extend `drive_backup_store_test.dart`

**Interfaces:**
- Consumes: `UserFileStore.listAll()` (Task 7), `GeneratedDatabase`, db file path (`kDbFileName` in app documents dir), vault root dir, `DriveBackupStore` (Task 5), `BackupService` (Task 11).
- Produces:
  - `enum UsageCategory { labTests, scans, reports, prescriptions, careFiles, checkInPhotos, healthData, other }`
  - `class StorageUsage { final Map<UsageCategory, int> bytes; int get total; }` (`total` = sum of `bytes.values`)
  - `class CloudQuota { final int usedBytes; final int? limitBytes; }` (`limitBytes` null = unlimited)
  - `class StorageUsageService { StorageUsageService({required GeneratedDatabase db, required File dbFile, required Directory vaultRoot, required UserFileStore vault}); Future<StorageUsage> compute(); }`
  - `final storageUsageProvider = FutureProvider<StorageUsage>(...)` (overridden in bootstrap)
- **Attribution** (one query per source, paths matched against `listAll()` entries; a file counted once, first match wins in this order):
  1. Check-in photos: `health_record.file_path` where `source = 'check-in'`
  2. Lab tests / Scans / Reports: `health_record.file_path` by `type` = `lab` / `scan` / `report`
  3. Scans / Reports (pregnancy): `pregnancy_item.attachment_ref` where `kind = 'scan'` → scans, `kind = 'doc'` → reports
  4. Prescriptions: `prescription.attachment_path`
  5. Care team files: `care_provider_file.path`
  6. Other: every remaining vault file
  - Size = `File.stat().size` of `<vaultRoot>/<owner>/<fileName>.enc` (no decryption). Soft-deleted rows (`deleted_at` not null) don't claim files (they fall to Other until purged).
  - Health data = `dbFile` size + `-wal` file size if present.
- **UI:** rows with size > 0 only, sorted by size desc; sizes formatted `KB` < 1 MB, `MB` < 1 GB, else `GB` with one decimal (`12.4 MB`), localized digits per locale. Each `UsageBar` is relative to the phone total. Totals: "On this phone: X" and, when backup is on, "Backup: X" (`lastBackupBytes`); Drive adds "· Y of Z used" from `quota()` (or "Y used" when `limitBytes` null); iCloud shows no quota. Never a fixed "of 5 GB".
- Labels (en / ar): Lab tests / تحاليل, Scans / أشعة, Reports / تقارير, Prescriptions / الروشتات, Care team files / ملفات فريق الرعاية, Check-in photos / صور المتابعة, Health data / البيانات الصحية, Other / أخرى. (Copy may be tuned to match the design's wording.)

- [ ] **Step 1: Write failing tests**:
  - core: vault with 1 lab, 1 scan, 1 report, 1 check-in photo (record `type = 'scan'`, `source = 'check-in'`), 1 pregnancy scan, 1 prescription attachment, 1 care file, 1 orphan → each category's bytes equal the `.enc` sizes; check-in photo counted under `checkInPhotos` not `scans`; pregnancy scan under `scans`; orphan under `other`; soft-deleted record's file under `other`; `healthData` = db + wal size; `total` = sum and equals (all `.enc` sizes + db + wal).
  - Drive: `quota()` maps `storageQuota.usage`/`limit`; missing `limit` → `limitBytes` null.
  - widget: zero-byte rows hidden; rows sorted by size; Drive shows "of" quota text; iCloud shows no quota text; no "5 GB" string anywhere (`find.textContaining('5 GB')` → nothing).
- [ ] **Step 2: Run** `cd packages/core && flutter test test/backup/storage_usage_test.dart` and `cd app && flutter test test/storage_sheet_test.dart` — FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** — PASS; `melos run analyze` clean.
- [ ] **Step 5: Commit** `feat(backup): storage breakdown by category`

---

### Task 16: Release checklist + device test matrix

**Files:**
- Modify: `docs/cloud-backup-setup.md` (from Task 14) — "Release checklist" section with the items below as checkboxes
- Create: `docs/qa/cloud-backup-test-matrix.md` — matrix with result + date + device columns
- Modify (separate repo, separate PR): `website/src/app/[locale]/privacy` (en + ar)
- Create (optional): Android ARTEMIS-driven integration flows under `app/integration_test/backup/` for rows marked (A)

**Interfaces:**
- Consumes: the finished feature (Tasks 1–15).
- Produces: a passed matrix and a ticked checklist; no product code unless a row fails (then fix in the owning task's files with a regression test).

- [ ] **Step 1: Write the release checklist**: privacy policy (backup to the user's own iCloud / Google Drive, E2E encrypted, Balsm cannot read it, how to delete it; en + ar); App Store privacy labels; Google Play Data safety form; Google OAuth consent screen lists `drive.appdata` (submit verification if Google requires it); iCloud/CloudKit entitlement present in dev, staging and prod provisioning profiles; CloudKit `BackupObject` schema deployed to Production; `cloud_backup` flag created in PostHog at fallback off.
- [ ] **Step 2: Write the matrix** (each row: setup → action → expected):
  1. iPhone → iPhone, iCloud, no password: restore via iCloud Keychain, all rows + files present, Storage breakdown totals match the old phone.
  2. Android → Android with Google device restore at setup, password set: restores without asking for the password. (A)
  3. Android → Android skipping Google device restore: asks for the password, restores. (A)
  4. iPhone (Drive, password) → Android: restores with password. Android → iPhone (Drive): same.
  5. Storage full (fill iCloud / Drive): `quotaFull` message, previous backup still restores.
  6. Kill the app mid first backup (airplane mode at ~50% files): relaunch → resumes, completes; earlier backup intact meanwhile.
  7. Two phones on one backup: restore onto phone B; phone A shows "used by your other phone"; A's "Back up separately" creates a second backup listed on next restore.
  8. Start over / Remove device account with a backup present: guard sheet; Remove anyway → backup paused, cloud copy unchanged (restore it on another phone to confirm).
  9. Request deletion → backup gone from the cloud; cancel within grace → a new backup appears.
  10. Low device storage: restore shows free-up message, nothing written.
  11. Flag turned off after enabling: no new backups, "kept · Restore" row works.
  12. Arabic (RTL) pass over Storage sheet, Backup settings, consent, restore flow.
- [ ] **Step 3: Run the matrix** on at least one iPhone (iOS 15 and latest) and two Android phones (one without a screen lock for the Block Store fallback). Android rows (A) may run through ARTEMIS; record trace ids in the matrix.
- [ ] **Step 4: Fix failures** in the owning task's files with a regression test each; re-run the failed rows.
- [ ] **Step 5: Commit** `docs(backup): release checklist and device test matrix results`
