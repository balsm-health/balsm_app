import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../backup/keys/backup_keys.dart';

/// The key of one synced copy, and the keys worked out from it. Its own
/// random key, never the backup's: deleting a backup must not break sync.
/// Never log or persist [master] in the clear.
class SyncKeys {
  SyncKeys(this.master);

  factory SyncKeys.generate() => SyncKeys(BackupKeys.generate().master);

  final Uint8List master;

  /// A separate key for the object called [name].
  Future<Uint8List> objectKey(String name) => _derive('balsm.sync.object.v1|$name');

  /// What names a bucket in the cloud: a keyed hash, meaningless without the
  /// key.
  Future<String> tagOf(String bucket) async {
    final mac = await Hmac.sha256().calculateMac(
      utf8.encode(bucket),
      secretKey: SecretKey(await _tagKey),
    );
    return _hex(mac.bytes.take(16));
  }

  late final Future<Uint8List> _tagKey = _derive('balsm.sync.tag.v1');

  /// Proves a key belongs to a synced copy without opening anything.
  Future<String> check() => _derive('balsm.sync.check.v1').then(_hex);

  Future<Uint8List> _derive(String info) async {
    final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: SecretKey(master),
      info: utf8.encode(info),
    );
    return Uint8List.fromList(await key.extractBytes());
  }

  static String _hex(Iterable<int> bytes) => bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  @override
  String toString() => 'SyncKeys(hidden)';
}
