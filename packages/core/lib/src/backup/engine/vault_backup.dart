import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../data_source/file_store.dart';
import '../../domain/value_objects/user_id.dart';
import '../blob_codec.dart';
import '../keys/backup_keys.dart';
import '../manifest/backup_manifest.dart';
import '../store/backup_store.dart';

final _aes = AesGcm.with256bits();

Uint8List _randomNonce() {
  final rng = Random.secure();
  return Uint8List.fromList(List<int>.generate(12, (_) => rng.nextInt(256)));
}

/// Uploads every vault file not owned by [excludeOwners], once per distinct
/// content: the object name is content-addressed ([objectNameFor]), so equal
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
  void Function(int done, int total)? onProgress,
}) async {
  final files = (await vault.listAll()).where((f) => !excludeOwners.contains(f.owner)).toList();
  final fileKey = SecretKey(await keys.fileKey());
  final namingKey = await keys.namingKey();
  final uploaded = {...alreadyUploaded};
  final refs = <String, FileRef>{};

  await Future.forEach(files, (file) async {
    final plain = await vault.read('${file.fileName}.enc', scope: UserId.value(file.owner));
    // A file listed but unreadable (removed concurrently) has nothing to back up.
    if (plain != null) {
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
    }
    onProgress?.call(refs.length, files.length);
  });
  return refs;
}

/// Downloads each file's object into [cacheDir] (kept across runs so an
/// interrupted restore resumes), decrypts it, saves it into [vault] under its
/// owner, then removes the cache file.
Future<void> restoreVault({
  required Map<String, FileRef> files,
  required UserFileStore vault,
  required BackupStore store,
  required String backupId,
  required BackupKeys keys,
  required Directory cacheDir,
}) async {
  final fileKey = SecretKey(await keys.fileKey());
  await cacheDir.create(recursive: true);

  await Future.forEach(files.values, (ref) async {
    final cached = File('${cacheDir.path}${Platform.pathSeparator}${ref.objectName}');
    // Async on purpose: the sync variant would block the UI isolate.
    // ignore: avoid_slow_async_io
    if (!await cached.exists()) {
      final raw = await store.get(BackupPaths.file(backupId, ref.objectName));
      if (raw == null) throw const BackupDecryptException('missing backup file object');
      await cached.writeAsBytes(raw, flush: true);
    }
    final Uint8List plain;
    try {
      final box = SecretBox.fromConcatenation(await cached.readAsBytes(), nonceLength: 12, macLength: 16);
      plain = Uint8List.fromList(await _aes.decrypt(box, secretKey: fileKey));
    } on Object {
      // A bad cache entry must not poison the next resume.
      await cached.delete();
      throw const BackupDecryptException('backup file corrupt');
    }
    await vault.save(ref.fileName, plain, scope: UserId.value(ref.owner));
    await cached.delete();
  });
}
