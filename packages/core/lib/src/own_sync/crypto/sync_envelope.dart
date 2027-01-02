import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'sync_exceptions.dart';
import 'sync_keys.dart';

/// Seals what goes into the cloud: compressed, padded, AES-256-GCM with a key
/// per object. The copy, name and tag are authenticated with it, so one
/// object cannot be passed off as another.
class SyncEnvelope {
  const SyncEnvelope(this._keys);

  static const _format = 1;
  static const _nonceLength = 12;
  static const _macLength = 16;
  static const _lengthBytes = 4;

  final SyncKeys _keys;

  static final _aes = AesGcm.with256bits();

  Future<Uint8List> seal(
    Map<String, Object?> content, {
    required String setId,
    required String name,
    required String tag,
  }) async {
    final body = pad(Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode(content)))));
    final box = await _aes.encrypt(
      body,
      secretKey: SecretKey(await _keys.objectKey(name)),
      aad: _place(setId, name, tag),
    );
    return Uint8List.fromList([_format, ...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  /// Throws [SyncObjectException] when [bytes] is not what [seal] wrote for
  /// this place, and [SyncTooNewException] for a later format.
  Future<Map<String, Object?>> open(
    Uint8List bytes, {
    required String setId,
    required String name,
    required String tag,
  }) async {
    if (bytes.isEmpty) throw const SyncObjectException();
    if (bytes.first > _format) throw const SyncTooNewException();
    try {
      final clear = await _aes.decrypt(
        SecretBox(
          bytes.sublist(1 + _nonceLength, bytes.length - _macLength),
          nonce: bytes.sublist(1, 1 + _nonceLength),
          mac: Mac(bytes.sublist(bytes.length - _macLength)),
        ),
        secretKey: SecretKey(await _keys.objectKey(name)),
        aad: _place(setId, name, tag),
      );
      return jsonDecode(utf8.decode(gzip.decode(unpad(Uint8List.fromList(clear))))) as Map<String, Object?>;
    } on Object {
      throw const SyncObjectException();
    }
  }

  static List<int> _place(String setId, String name, String tag) => utf8.encode('$_format|$setId|$name|$tag');

  /// [body] with its length in front, filled with zeros to a size that says
  /// little: at least 1 KB, then steps of at most an eighth.
  static Uint8List pad(Uint8List body) {
    final padded = Uint8List(paddedLength(_lengthBytes + body.length))..setAll(_lengthBytes, body);
    ByteData.sublistView(padded).setUint32(0, body.length);
    return padded;
  }

  static Uint8List unpad(Uint8List padded) =>
      Uint8List.sublistView(padded, _lengthBytes, _lengthBytes + ByteData.sublistView(padded).getUint32(0));

  static int paddedLength(int length) {
    const smallest = 1024;
    if (length <= smallest) return smallest;
    final step = 1 << max(0, (length - 1).bitLength - 4);
    return (length + step - 1) ~/ step * step;
  }
}
