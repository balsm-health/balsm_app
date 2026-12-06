import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import '../backup_key_derivation.dart';
import '../backup_exceptions.dart';

/// Minimum length of the user-chosen backup password.
const kMinBackupPasswordLength = 8;

/// The random 32-byte master key plus its HKDF-derived purpose-bound sub-keys.
/// Never log or persist [master] in the clear.
class BackupKeys {
  BackupKeys(this.master);

  final Uint8List master;

  /// A fresh random master key from a secure RNG.
  // ignore: prefer_constructors_over_static_methods
  static BackupKeys generate() {
    return BackupKeys(_randomBytes(32));
  }

  Future<Uint8List> snapshotKey() => _sub('balsm.backup.snapshot.v1');
  Future<Uint8List> fileKey() => _sub('balsm.backup.file.v1');
  Future<Uint8List> namingKey() => _sub('balsm.backup.naming.v1');
  Future<Uint8List> manifestKey() => _sub('balsm.backup.manifest.v1');

  Future<Uint8List> _sub(String info) async {
    final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: SecretKey(master),
      info: utf8.encode(info),
    );
    return Uint8List.fromList(await key.extractBytes());
  }
}

/// KDF/format identifier written into every [WrappedKey].
const kWrappedKeyKdf = 'argon2id-m65536-t3-p1';

/// A master key encrypted under a password-derived key (AES-256-GCM).
class WrappedKey {
  const WrappedKey({
    required this.salt,
    required this.nonce,
    required this.mac,
    required this.cipherText,
    this.kdf = kWrappedKeyKdf,
  });

  /// Throws [BackupDecryptException] if any field is missing or malformed.
  factory WrappedKey.fromJson(Map<String, dynamic> json) {
    try {
      return WrappedKey(
        salt: base64Decode(json['salt'] as String),
        nonce: base64Decode(json['nonce'] as String),
        mac: base64Decode(json['mac'] as String),
        cipherText: base64Decode(json['cipherText'] as String),
        kdf: json['kdf'] as String,
      );
    } on FormatException {
      throw const BackupDecryptException('malformed wrapped key');
      // Missing/mistyped JSON fields surface as TypeError from the casts.
      // ignore: avoid_catching_errors
    } on TypeError {
      throw const BackupDecryptException('malformed wrapped key');
    }
  }

  final Uint8List salt;
  final Uint8List nonce;
  final Uint8List mac;
  final Uint8List cipherText;
  final String kdf;

  Map<String, String> toJson() => {
        'salt': base64Encode(salt),
        'nonce': base64Encode(nonce),
        'mac': base64Encode(mac),
        'cipherText': base64Encode(cipherText),
        'kdf': kdf,
      };
}

final _aes = AesGcm.with256bits();

Uint8List _randomBytes(int length) {
  final rng = Random.secure();
  return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
}

/// Encrypts [master] under a key derived from [password] with a fresh salt.
Future<WrappedKey> wrapMaster(Uint8List master, String password) async {
  final salt = _randomBytes(16);
  final key = await deriveKey(password, salt);
  final box = await _aes.encrypt(master, secretKey: SecretKey(key));
  return WrappedKey(
    salt: salt,
    nonce: Uint8List.fromList(box.nonce),
    mac: Uint8List.fromList(box.mac.bytes),
    cipherText: Uint8List.fromList(box.cipherText),
  );
}

/// Recovers the master key; throws [BackupDecryptException] on a wrong
/// password or corrupt data.
Future<Uint8List> unwrapMaster(WrappedKey w, String password) async {
  if (w.kdf != kWrappedKeyKdf) {
    throw const BackupDecryptException('unsupported kdf');
  }
  try {
    final key = await deriveKey(password, w.salt);
    final clear = await _aes.decrypt(
      SecretBox(w.cipherText, nonce: w.nonce, mac: Mac(w.mac)),
      secretKey: SecretKey(key),
    );
    return Uint8List.fromList(clear);
  } on Object {
    throw const BackupDecryptException('wrong password or corrupt key');
  }
}

/// Deterministic, content-keyed object name: lowercase hex of
/// HMAC-SHA256(namingKey, SHA-256(plaintext)).
Future<String> objectNameFor(Uint8List namingKey, Uint8List plaintext) async {
  final digest = await Sha256().hash(plaintext);
  final mac = await Hmac.sha256().calculateMac(
    digest.bytes,
    secretKey: SecretKey(namingKey),
  );
  return mac.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
