import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import '../../domain/value_objects/user_id.dart';
import '../../secure_storage/secure_storage_wrapper.dart';
import '../file_store.dart';
import '../storage_exceptions.dart';

/// [UserFileStore] with AES-256-GCM encryption at rest.
///
/// Layout: `<root>/<userId>/<fileName>.enc`, each file stored as the
/// SecretBox concatenation `nonce(12) ‖ ciphertext ‖ mac(16)`. The per-user
/// file key is minted on first use and injected via [keyFor] — production
/// wiring keeps it in the OS keychain ([EncryptedFileStore.withKeychainKey]);
/// tests inject a fixed key and a temp directory.
///
/// The [root] directory is injected too (composition root passes the app
/// documents dir), so core stays free of path_provider.
class EncryptedFileStore implements UserFileStore {
  EncryptedFileStore({
    required this.root,
    required this.activeUser,
    required this.keyFor,
    SecureStorageWrapper? keychain,
  }) : _keychain = keychain;

  /// Production factory: 32-byte per-user key persisted in the keychain
  /// under `balsm.file_key.<userId>` (secrets tier — never the DB or prefs).
  factory EncryptedFileStore.withKeychainKey({
    required Directory root,
    required UserId? Function() activeUser,
    required SecureStorageWrapper keychain,
  }) {
    return EncryptedFileStore(
      root: root,
      activeUser: activeUser,
      keychain: keychain,
      keyFor: (user) async {
        final id = _keyId(user.value);
        final existing = await keychain.readToken(id);
        if (existing != null && existing.isNotEmpty) {
          return base64Decode(existing);
        }
        final key = await AesGcm.with256bits().newSecretKey();
        final bytes = await key.extractBytes();
        await keychain.writeToken(id, base64Encode(bytes));
        return bytes;
      },
    );
  }

  final Directory root;

  /// Where the per-user file keys live, when they live in the keychain
  /// ([EncryptedFileStore.withKeychainKey]). Null when [keyFor] is injected
  /// directly — then only the partition moves in [rekeyOwnerFiles].
  final SecureStorageWrapper? _keychain;

  static String _keyId(String userId) => 'balsm.file_key.$userId';

  /// Resolves the active user at call time (null = signed out).
  final UserId? Function() activeUser;

  /// Returns the user's 32-byte file key (minting it if needed).
  final Future<List<int>> Function(UserId user) keyFor;

  static final _cipher = AesGcm.with256bits();
  static const _nonceLength = 12;
  static const _macLength = 16;

  /// Files from this size on are encrypted and decrypted beside the screens,
  /// which would stand still meanwhile.
  static const int _besideFrom = 256 * 1024;

  static Future<void> _write(({String path, Uint8List content, List<int> key}) job) async {
    final box = await _cipher.encrypt(job.content, secretKey: SecretKey(job.key));
    final file = await File(job.path).open(mode: FileMode.write);
    try {
      await file.writeFrom(box.nonce);
      await file.writeFrom(box.cipherText);
      await file.writeFrom(box.mac.bytes);
      await file.flush();
    } finally {
      await file.close();
    }
  }

  static Future<Uint8List> _open(({String path, List<int> key}) job) async {
    final raw = await File(job.path).readAsBytes();
    final end = raw.length - _macLength;
    if (end < _nonceLength) throw const FormatException('too short');
    final box = SecretBox(
      Uint8List.sublistView(raw, _nonceLength, end),
      nonce: Uint8List.sublistView(raw, 0, _nonceLength),
      mac: Mac(Uint8List.sublistView(raw, end)),
    );
    final clear = await _cipher.decrypt(box, secretKey: SecretKey(job.key));
    return clear is Uint8List ? clear : Uint8List.fromList(clear);
  }

  UserId? _resolve(UserId? scope) => scope ?? activeUser();

  UserId _require(UserId? scope) {
    final user = _resolve(scope);
    if (user == null) throw const NoActiveUserException();
    return user;
  }

  Directory _partition(UserId user) => _partitionOf(user.value);

  Directory _partitionOf(String userId) => Directory('${root.path}${Platform.pathSeparator}$userId');

  File _file(UserId user, String relativeOrName) {
    // Accept both the relative path returned by [save] ('<user>/<name>.enc')
    // and a bare name; either way the resolved file must stay inside the
    // user's partition (no traversal).
    final name = relativeOrName.split('/').last;
    if (name.isEmpty || name == '..' || relativeOrName.contains('..')) {
      throw StorageWriteException('invalid file path "$relativeOrName"');
    }
    return File('${_partition(user).path}${Platform.pathSeparator}$name');
  }

  @override
  Future<List<VaultFile>> listAll() async {
    // Async on purpose: the sync variant would block the UI isolate while files are read.
    // ignore: avoid_slow_async_io
    if (!await root.exists()) return [];
    final owners = await root.list().where((e) => e is Directory).cast<Directory>().toList();
    final perOwner = await Future.wait(
      owners.map((dir) async {
        final owner = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
        final files = await dir.list().where((e) => e is File).cast<File>().toList();
        return files.map((f) => f.uri.pathSegments.last).where((name) => name.endsWith('.enc')).map(
              (name) => VaultFile(
                owner: owner,
                fileName: name.substring(0, name.length - 4),
                path: name,
              ),
            );
      }),
    );
    return perOwner.expand((e) => e).toList();
  }

  @override
  Future<String> save(String fileName, Uint8List bytes, {UserId? scope}) async {
    final user = _require(scope);
    try {
      final file = _file(user, '$fileName.enc');
      await file.parent.create(recursive: true);
      // In one step: a file cut short by the app being closed is worse than none.
      final part = File('${file.path}.part');
      final job = (path: part.path, content: bytes, key: await keyFor(user));
      await (bytes.length < _besideFrom ? _write(job) : compute(_write, job));
      await part.rename(file.path);
      return '${user.value}/$fileName.enc';
    } catch (e) {
      if (e is StorageException) rethrow;
      throw StorageWriteException('save "$fileName" failed', e);
    }
  }

  @override
  Future<Uint8List?> read(String path, {UserId? scope}) async {
    final user = _resolve(scope);
    if (user == null) return null;
    final file = _file(user, path);
    // Async on purpose: the sync variant would block the UI isolate while files are read.
    // ignore: avoid_slow_async_io
    if (!await file.exists()) return null;
    try {
      final job = (path: file.path, key: await keyFor(user));
      return await (await file.length() < _besideFrom ? _open(job) : compute(_open, job));
    } catch (e) {
      if (e is StorageException) rethrow;
      // Wrong key, truncated file, MAC failure — present but unreadable.
      throw StorageDecodeException('file "$path": undecryptable', e);
    }
  }

  @override
  Future<int?> sizeOf(String path, {UserId? scope}) async {
    final user = _resolve(scope);
    if (user == null) return null;
    final file = _file(user, path);
    // Async on purpose: the sync variant would block the UI isolate while files are read.
    // ignore: avoid_slow_async_io
    return await file.exists() ? await file.length() - _nonceLength - _macLength : null;
  }

  @override
  Future<bool> exists(String path, {UserId? scope}) async {
    final user = _resolve(scope);
    if (user == null) return false;
    // Async on purpose: the sync variant would block the UI isolate while files are read.
    // ignore: avoid_slow_async_io
    return _file(user, path).exists();
  }

  @override
  Future<void> delete(String path, {UserId? scope}) async {
    final user = _require(scope);
    final file = _file(user, path);
    try {
      // Async on purpose: the sync variant would block the UI isolate while files are read.
      // ignore: avoid_slow_async_io
      if (await file.exists()) await file.delete();
    } catch (e) {
      throw StorageWriteException('delete "$path" failed', e);
    }
  }

  @override
  Future<void> clear({UserId? scope}) async {
    final user = _resolve(scope);
    if (user == null) return; // idempotent logout cleanup
    final dir = _partition(user);
    try {
      // Async on purpose: the sync variant would block the UI isolate while files are read.
      // ignore: avoid_slow_async_io
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      throw StorageWriteException('clear partition failed', e);
    }
  }

  /// Renames `<root>/<from>/` to `<root>/<to>/` and moves the file key from
  /// `balsm.file_key.<from>` to `balsm.file_key.<to>` (new written before the
  /// old is deleted), so every attachment stays readable under the new id.
  ///
  /// Each half is skipped when its source is already gone, so a second call —
  /// or a retry after a crash part-way — finishes the job instead of failing.
  /// A target key that is the very key being moved is such a resume; any
  /// other existing target key or partition throws [StateError].
  @override
  Future<void> rekeyOwnerFiles({required String from, required String to}) async {
    _checkIds([from, to]);
    if (from == to) return;
    final kc = _keychain;
    final fromKey = await kc?.readToken(_keyId(from));
    final toKey = await kc?.readToken(_keyId(to));
    final fromDir = _partitionOf(from);
    final toDir = _partitionOf(to);
    // Async on purpose: the sync variant would block the UI isolate while files are read.
    // ignore: avoid_slow_async_io
    final hasFromDir = await fromDir.exists();
    if (fromKey != null && toKey != null && toKey != fromKey) {
      throw StateError('target owner already has files');
    }
    // Async on purpose: the sync variant would block the UI isolate while files are read.
    // ignore: avoid_slow_async_io
    if (hasFromDir && await toDir.exists()) {
      throw StateError('target owner already has files');
    }
    if (kc != null && fromKey != null && toKey == null) await kc.writeToken(_keyId(to), fromKey);
    if (hasFromDir) await fromDir.rename(toDir.path);
    if (kc != null && fromKey != null) await kc.deleteToken(_keyId(from));
  }

  /// A target with neither a key nor a partition takes [from]'s wholesale
  /// ([rekeyOwnerFiles]). Otherwise every `<root>/<from>/*.enc` is decrypted
  /// with [from]'s key and saved under [to] with [to]'s key, then removed —
  /// one file at a time, so a crash leaves each file readable under at least
  /// one owner and a re-run just finishes. A file that can't be decrypted is
  /// skipped and removed with the partition. [from]'s partition goes before
  /// its key, so a partition is never left without the key that opens it.
  @override
  Future<void> mergeOwnerFiles({required String from, required String to}) async {
    _checkIds([from, to]);
    if (from == to) return;
    final kc = _keychain;
    final toKey = await kc?.readToken(_keyId(to));
    // Async on purpose: the sync variant would block the UI isolate while files are read.
    // ignore: avoid_slow_async_io
    if (toKey == null && !await _partitionOf(to).exists()) {
      return rekeyOwnerFiles(from: from, to: to);
    }
    final src = UserId.value(from);
    final dst = UserId.value(to);
    final fromDir = _partitionOf(from);
    // Async on purpose: the sync variant would block the UI isolate while files are read.
    // ignore: avoid_slow_async_io
    if (await fromDir.exists()) {
      await for (final entry in fromDir.list()) {
        if (entry is! File) continue;
        final name = entry.uri.pathSegments.last;
        if (!name.endsWith('.enc')) continue;
        Uint8List? bytes;
        try {
          bytes = await read(name, scope: src);
        } on StorageDecodeException {
          // Unreadable under any key (corrupt, or its key is gone): it can't
          // be carried over, and must not block the rest. Dropped with the
          // old partition. Any other I/O error still fails the merge.
          bytes = null;
        }
        if (bytes != null) await save(name.substring(0, name.length - 4), bytes, scope: dst);
        await entry.delete();
      }
      await fromDir.delete(recursive: true);
    }
    if (kc != null) await kc.deleteToken(_keyId(from));
  }

  @override
  Future<void> deleteOwnerFiles({required String owner}) async {
    _checkIds([owner]);
    final dir = _partitionOf(owner);
    try {
      // Async on purpose: the sync variant would block the UI isolate while files are read.
      // ignore: avoid_slow_async_io
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      throw StorageWriteException('delete owner files failed', e);
    }
    await _keychain?.deleteToken(_keyId(owner));
  }

  static void _checkIds(List<String> ids) {
    if (ids.any((id) => id.isEmpty || id == '.' || id == '..' || id.contains('/') || id.contains(r'\'))) {
      throw ArgumentError.value('<redacted>', 'id', 'must be a single path segment');
    }
  }
}
