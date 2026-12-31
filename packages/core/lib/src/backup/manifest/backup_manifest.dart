import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import '../backup_exceptions.dart';
import '../keys/backup_keys.dart';

/// The HMAC key of [backupOwnerTag]. Fixed and public on purpose: the tag
/// only has to let a signed-in phone recognise its own account's backup, not
/// keep the id secret from someone who already knows it.
const kBackupOwnerTagKey = 'balsm.backup.owner.v1';

/// Bytes of HMAC-SHA256 kept in a [backupOwnerTag].
const _ownerTagBytes = 16;

/// The keyed hash a manifest header records for an account in the backup
/// ([ManifestHeader.ownerTags]): base64url (unpadded) of HMAC-SHA256 with key
/// UTF-8 [kBackupOwnerTagKey] over UTF-8 [userId], truncated to 16 bytes.
/// Never the raw id, email or anything else about the account.
Future<String> backupOwnerTag(String userId) async {
  final mac = await Hmac.sha256().calculateMac(
    utf8.encode(userId),
    secretKey: SecretKey(utf8.encode(kBackupOwnerTagKey)),
  );
  return base64Url.encode(mac.bytes.sublist(0, _ownerTagBytes)).replaceAll('=', '');
}

/// [backupOwnerTag] of every account in [accounts], in order, without repeats.
Future<List<String>> backupOwnerTags(Iterable<ManifestAccount> accounts) async =>
    (await Future.wait(accounts.map((a) => backupOwnerTag(a.id)))).toSet().toList();

/// Plaintext manifest header: lets a new phone discover a backup and read the
/// wrapped key before it has the key.
///
/// Versioning: [formatVersion] is the container's version byte and changes
/// only when the container layout does. Header fields are added as optional
/// JSON keys: older readers ignore keys they do not know, a header without a
/// newer key reads it back as null, and the whole header is the body's AAD,
/// so a changed (or stripped) key fails [ManifestCodec.decode].
class ManifestHeader {
  const ManifestHeader({
    required this.createdAt,
    required this.deviceInstallId,
    required this.deviceModel,
    required this.platform,
    required this.appVersion,
    this.wrappedKey,
    this.sizeBytes,
    this.ownerTags,
    this.recoveryKey,
  });

  factory ManifestHeader.fromJson(Map<String, dynamic> json) {
    final wk = json['wrappedKey'];
    final rk = json['recoveryKey'];
    return ManifestHeader(
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      deviceInstallId: json['deviceInstallId'] as String,
      deviceModel: json['deviceModel'] as String,
      platform: json['platform'] as String,
      appVersion: json['appVersion'] as String,
      wrappedKey: wk == null ? null : WrappedKey.fromJson(wk as Map<String, dynamic>),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
      ownerTags: switch (json['ownerTags']) {
        final List<dynamic> tags => tags.whereType<String>().toList(),
        _ => null,
      },
      recoveryKey: rk == null ? null : WrappedKey.fromJson(rk as Map<String, dynamic>),
    );
  }

  /// Always 2 (the container version byte).
  int get formatVersion => 2;
  final DateTime createdAt;
  final String deviceInstallId;
  final String deviceModel;

  /// 'ios' | 'android'.
  final String platform;
  final String appVersion;
  final WrappedKey? wrappedKey;

  /// The latest generation's size (its DB snapshot plus every distinct file
  /// it references), so the restore list can tell backups apart before the
  /// key is known. The store's own object sizes already reveal as much. Null
  /// for a backup written before it was recorded.
  final int? sizeBytes;

  /// [backupOwnerTag] of each account in the backup, so a signed-in phone can
  /// tell its own account's backup before any password. Null for a backup
  /// written before it was recorded: its owner is unknown until unlocked.
  /// Untrusted until [ManifestCodec.decode] succeeds, like the whole header.
  final List<String>? ownerTags;

  /// The master key wrapped under the recovery key (`RecoveryKey`), the same
  /// way [wrappedKey] wraps it under the password; null when none was made.
  /// A separate slot, so either one opens the backup. Added as an optional
  /// key (older readers ignore it; the container version stays 2).
  final WrappedKey? recoveryKey;

  Map<String, dynamic> toJson() => {
        'formatVersion': formatVersion,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'deviceInstallId': deviceInstallId,
        'deviceModel': deviceModel,
        'platform': platform,
        'appVersion': appVersion,
        if (wrappedKey != null) 'wrappedKey': wrappedKey!.toJson(),
        if (sizeBytes != null) 'sizeBytes': sizeBytes,
        if (ownerTags != null) 'ownerTags': ownerTags,
        if (recoveryKey != null) 'recoveryKey': recoveryKey!.toJson(),
      };

  /// This header with [wrappedKey] and [recoveryKey] (the key slots) changed.
  ManifestHeader withKeys({required WrappedKey? wrappedKey, required WrappedKey? recoveryKey}) => ManifestHeader(
        createdAt: createdAt,
        deviceInstallId: deviceInstallId,
        deviceModel: deviceModel,
        platform: platform,
        appVersion: appVersion,
        wrappedKey: wrappedKey,
        sizeBytes: sizeBytes,
        ownerTags: ownerTags,
        recoveryKey: recoveryKey,
      );
}

class ManifestAccount {
  const ManifestAccount({
    required this.id,
    required this.type,
    required this.displayName,
    this.email,
    this.provider,
  });

  factory ManifestAccount.fromJson(Map<String, dynamic> json) => ManifestAccount(
        id: json['id'] as String,
        type: json['type'] as String,
        displayName: json['displayName'] as String,
        email: json['email'] as String?,
        provider: json['provider'] as String?,
      );

  final String id;

  /// 'server' | 'device_only'.
  final String type;
  final String displayName;
  final String? email;
  final String? provider;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'displayName': displayName,
        if (email != null) 'email': email,
        if (provider != null) 'provider': provider,
      };
}

class FileRef {
  const FileRef({
    required this.owner,
    required this.fileName,
    required this.bytes,
    required this.objectName,
  });

  factory FileRef.fromJson(Map<String, dynamic> json) => FileRef(
        owner: json['owner'] as String,
        fileName: json['fileName'] as String,
        bytes: json['bytes'] as int,
        objectName: json['objectName'] as String,
      );

  final String owner;
  final String fileName;
  final int bytes;
  final String objectName;

  Map<String, dynamic> toJson() => {
        'owner': owner,
        'fileName': fileName,
        'bytes': bytes,
        'objectName': objectName,
      };
}

class ManifestGeneration {
  const ManifestGeneration({
    required this.generation,
    required this.dbObject,
    required this.dbBytes,
    required this.schemaVersion,
    required this.files,
    this.createdAt,
    this.deviceModel,
    this.beforeRestore = false,
    this.dbHash,
  });

  factory ManifestGeneration.fromJson(Map<String, dynamic> json) => ManifestGeneration(
        generation: json['generation'] as int,
        dbObject: json['dbObject'] as String,
        dbBytes: json['dbBytes'] as int,
        schemaVersion: json['schemaVersion'] as int,
        files: (json['files'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, FileRef.fromJson(v as Map<String, dynamic>)),
        ),
        createdAt: switch (json['createdAt']) {
          final String at => DateTime.tryParse(at)?.toUtc(),
          _ => null,
        },
        deviceModel: json['deviceModel'] as String?,
        beforeRestore: json['beforeRestore'] == true,
        dbHash: json['dbHash'] as String?,
      );

  final int generation;
  final String dbObject;
  final int dbBytes;
  final int schemaVersion;

  /// Key `"$owner/$fileName"` to its stored object.
  final Map<String, FileRef> files;

  /// When this generation was written. Null for one written before backup
  /// history (the manifest then kept only two): it is kept only as one of
  /// the two newest (see `retainGenerations`).
  final DateTime? createdAt;

  /// The phone that wrote it; null for one written before backup history.
  final String? deviceModel;

  /// The phone as it was just before a restore replaced it ("we save a copy
  /// of this phone as it is now to your backup history"): kept for the whole
  /// history window, even when a later backup the same day would otherwise
  /// take its place.
  final bool beforeRestore;

  /// SHA-256 (hex) of the stored database snapshot, so that a restore only
  /// uses the very object this generation wrote. Null for a generation
  /// written before it was recorded.
  final String? dbHash;

  static Future<String> hashOf(Uint8List snapshot) async =>
      (await Sha256().hash(snapshot)).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// Whether [snapshot] is the database object this generation wrote; true
  /// when it recorded no [dbHash].
  Future<bool> wrote(Uint8List snapshot) async => dbHash == null || dbHash == await hashOf(snapshot);

  /// Its database snapshot plus every distinct file object it references.
  int get sizeBytes =>
      dbBytes +
      Map.fromEntries(files.values.map((f) => MapEntry(f.objectName, f.bytes))).values.fold<int>(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
        'generation': generation,
        'dbObject': dbObject,
        'dbBytes': dbBytes,
        'schemaVersion': schemaVersion,
        'files': files.map((k, v) => MapEntry(k, v.toJson())),
        if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
        if (deviceModel != null) 'deviceModel': deviceModel,
        if (beforeRestore) 'beforeRestore': true,
        if (dbHash != null) 'dbHash': dbHash,
      };
}

class BackupManifest {
  const BackupManifest({
    required this.header,
    required this.accounts,
    required this.generations,
  });

  final ManifestHeader header;
  final List<ManifestAccount> accounts;

  /// Newest first.
  final List<ManifestGeneration> generations;

  /// Every storage object any generation still needs.
  Set<String> get referencedObjects =>
      generations.expand((g) => [g.dbObject, ...g.files.values.map((f) => f.objectName)]).toSet();

  Map<String, dynamic> toJson() => {
        'header': header.toJson(),
        ..._bodyJson(),
      };

  Map<String, dynamic> _bodyJson() => {
        'accounts': accounts.map((a) => a.toJson()).toList(),
        'generations': generations.map((g) => g.toJson()).toList(),
      };
}

/// Manifest container:
/// ```text
/// "BLSM"(4) | version=2 (1) | headerLen uint32 BE (4) | header JSON UTF-8
///           | nonce(12) | mac(16) | AES-GCM(body JSON)
/// ```
/// The header is plaintext; the body (accounts + generations) is encrypted
/// under the manifest key.
abstract final class ManifestCodec {
  static const _magic = [0x42, 0x4C, 0x53, 0x4D]; // "BLSM"
  static const _version = 2;
  static const _nonceLength = 12;
  static const _macLength = 16;
  static final _aes = AesGcm.with256bits();

  static Future<Uint8List> encode(BackupManifest m, Uint8List manifestKey) async {
    final headerBytes = utf8.encode(jsonEncode(m.header.toJson()));
    final body = utf8.encode(jsonEncode(m._bodyJson()));
    final box = await _aes.encrypt(
      body,
      secretKey: SecretKey(manifestKey),
      nonce: _aes.newNonce(),
      aad: headerBytes,
    );
    final lengthBytes = ByteData(4)..setUint32(0, headerBytes.length);
    return (BytesBuilder()
          ..add(_magic)
          ..addByte(_version)
          ..add(lengthBytes.buffer.asUint8List())
          ..add(headerBytes)
          ..add(box.nonce)
          ..add(box.mac.bytes)
          ..add(box.cipherText))
        .toBytes();
  }

  /// Reads the plaintext header; needs no key. Its values are untrusted until
  /// [decode] succeeds, because only decode authenticates the header.
  static ManifestHeader readHeader(Uint8List bytes) => _parse(bytes).header;

  static Future<BackupManifest> decode(Uint8List bytes, Uint8List manifestKey) async {
    final parsed = _parse(bytes);
    final rest = bytes.sublist(parsed.bodyOffset);
    if (rest.length < _nonceLength + _macLength) {
      throw const BackupDecryptException('truncated manifest');
    }
    try {
      final box = SecretBox(
        rest.sublist(_nonceLength + _macLength),
        nonce: rest.sublist(0, _nonceLength),
        mac: Mac(rest.sublist(_nonceLength, _nonceLength + _macLength)),
      );
      final clear = await _aes.decrypt(
        box,
        secretKey: SecretKey(manifestKey),
        aad: bytes.sublist(9, parsed.bodyOffset),
      );
      final body = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      return BackupManifest(
        header: parsed.header,
        accounts: (body['accounts'] as List).map((a) => ManifestAccount.fromJson(a as Map<String, dynamic>)).toList(),
        generations:
            (body['generations'] as List).map((g) => ManifestGeneration.fromJson(g as Map<String, dynamic>)).toList(),
      );
      // Wrong key / tampering surface as SecretBoxAuthenticationError; bad JSON
      // as FormatException / TypeError.
    } catch (e) {
      throw BackupDecryptException(e.toString());
    }
  }

  static ({ManifestHeader header, int bodyOffset}) _parse(Uint8List bytes) {
    const prefix = 4 + 1 + 4;
    if (bytes.length < prefix) throw const BackupDecryptException('truncated manifest');
    if (!List.generate(4, (i) => bytes[i] == _magic[i]).every((ok) => ok)) {
      throw const BackupDecryptException('bad magic');
    }
    if (bytes[4] != _version) throw const BackupDecryptException('unsupported version');
    final headerLen = ByteData.sublistView(bytes, 5, prefix).getUint32(0);
    final bodyOffset = prefix + headerLen;
    if (bytes.length < bodyOffset) throw const BackupDecryptException('truncated manifest');
    try {
      final json = jsonDecode(utf8.decode(bytes.sublist(prefix, bodyOffset)));
      return (
        header: ManifestHeader.fromJson(json as Map<String, dynamic>),
        bodyOffset: bodyOffset,
      );
    } on BackupDecryptException {
      rethrow;
    } catch (e) {
      throw BackupDecryptException('malformed header: $e');
    }
  }
}
