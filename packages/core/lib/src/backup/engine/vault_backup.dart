import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../data_source/file_store.dart';
import '../../domain/value_objects/user_id.dart';
import '../backup_exceptions.dart';
import '../keys/backup_keys.dart';
import '../manifest/backup_manifest.dart';
import '../store/backup_store.dart';

final _aes = AesGcm.with256bits();

Uint8List _randomNonce() {
  final rng = Random.secure();
  return Uint8List.fromList(List<int>.generate(12, (_) => rng.nextInt(256)));
}

/// Uploads every vault file not owned by [excludeOwners] and not in [leaveOut]
/// (`<owner>/<name>`: no record uses it any more), once per distinct content: the object name is content-addressed ([objectNameFor]), so equal
/// bytes share one object and names in [alreadyUploaded] are skipped. Objects
/// are `nonce(12) ‖ ciphertext ‖ mac(16)` under the backup file key.
///
/// Returns `"$owner/$fileName"` -> [FileRef] for every covered file.
/// [onProgress] fires after each file (skipped ones included).
Future<Map<String, FileRef>> uploadVault({
  required UserFileStore vault,
  required BackupStore store,
  required String backupId,
  required BackupKeys keys,
  required Set<String> alreadyUploaded,
  Set<String> excludeOwners = const {},
  Set<String> leaveOut = const {},
  void Function(int done, int total)? onProgress,
}) async {
  final files = (await vault.listAll())
      .where((f) => !excludeOwners.contains(f.owner) && !leaveOut.contains('${f.owner}/${f.fileName}'))
      .toList();
  final fileKey = SecretKey(await keys.fileKey());
  final namingKey = await keys.namingKey();
  final uploaded = {...alreadyUploaded};
  final refs = <String, FileRef>{};

  await Future.forEach(files, (file) async {
    final plain = await vault.read(file.path, scope: UserId.value(file.owner));
    // Never report success while a listed file is missing from the backup.
    if (plain == null) throw StateError('vault file vanished during backup');
    final objectName = await objectNameFor(namingKey, plain);
    if (uploaded.add(objectName)) {
      final box = await _aes.encrypt(plain, secretKey: fileKey, nonce: _randomNonce());
      await store.put(BackupPaths.file(backupId, objectName), Uint8List.fromList(box.concatenation()));
    }
    refs['${file.owner}/${file.fileName}'] = FileRef(
      owner: file.owner,
      fileName: file.fileName,
      bytes: plain.length,
      objectName: objectName,
    );
    onProgress?.call(refs.length, files.length);
  });
  return refs;
}

/// Downloads each file's object into [cacheDir] (kept across runs so an
/// interrupted restore resumes), decrypts it, saves it into [vault] under its
/// owner (or the one [ownerFor] gives, for a merge into another account),
/// then removes the cache file. Content that does not match the object's name
/// counts as corrupt.
Future<void> restoreVault({
  required Map<String, FileRef> files,
  required UserFileStore vault,
  required BackupStore store,
  required String backupId,
  required BackupKeys keys,
  required Directory cacheDir,
  String Function(FileRef ref)? ownerFor,
}) async {
  final fileKey = SecretKey(await keys.fileKey());
  final namingKey = await keys.namingKey();
  await cacheDir.create(recursive: true);

  final validName = RegExp(r'^[0-9a-f]{64}$');

  await Future.forEach(files.values, (ref) async {
    if (!validName.hasMatch(ref.objectName)) throw const BackupDecryptException('invalid object name');
    final cached = File('${cacheDir.path}${Platform.pathSeparator}${ref.objectName}');

    Future<void> download() async {
      final raw = await store.get(BackupPaths.file(backupId, ref.objectName));
      if (raw == null) throw const BackupDecryptException('missing backup file object');
      // Write-then-rename so an interrupted download never leaves a truncated cache entry.
      final part = File('${cached.path}.part');
      await part.writeAsBytes(raw, flush: true);
      await part.rename(cached.path);
    }

    Future<Uint8List> decryptCached() async {
      final box = SecretBox.fromConcatenation(await cached.readAsBytes(), nonceLength: 12, macLength: 16);
      final plain = Uint8List.fromList(await _aes.decrypt(box, secretKey: fileKey));
      // Every file is locked with the same key: the name says which it is.
      if (await objectNameFor(namingKey, plain) != ref.objectName) {
        throw const BackupDecryptException('object holds another file');
      }
      return plain;
    }

    // Async on purpose: the sync variant would block the UI isolate.
    // ignore: avoid_slow_async_io
    final hadCache = await cached.exists();
    if (!hadCache) await download();
    Uint8List plain;
    try {
      plain = await decryptCached();
    } on Object {
      // A bad cache entry (e.g. from an older interrupted run) is dropped and fetched once more.
      await cached.delete();
      if (!hadCache) throw const BackupDecryptException('backup file corrupt');
      await download();
      try {
        plain = await decryptCached();
      } on Object {
        await cached.delete();
        throw const BackupDecryptException('backup file corrupt');
      }
    }
    await vault.save(ref.fileName, plain, scope: UserId.value(ownerFor?.call(ref) ?? ref.owner));
    await cached.delete();
  });
}
