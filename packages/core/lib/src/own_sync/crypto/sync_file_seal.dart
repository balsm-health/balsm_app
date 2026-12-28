import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import 'sync_envelope.dart';
import 'sync_exceptions.dart';
import 'sync_keys.dart';

/// One file (a scan, a PDF) as it lies in the patient's cloud: a format byte,
/// then the content in parts of [partLength], each encrypted by itself.
///
/// In the clear it is the content's length, the content, and zeros up to a
/// size that says little. The key is of this one object ([SyncKeys.objectKey]),
/// whose name is never used twice, so the parts are simply counted in the
/// nonce, and the last one says that it is the last. Sealing the same content
/// under the same name again gives the same bytes: an upload that broke off
/// goes on where it stopped.
class SyncFileSeal {
  const SyncFileSeal(this._keys);

  final SyncKeys _keys;

  static const int _format = 1;
  static const int partLength = 1024 * 1024;
  static const _lengthBytes = 8;
  static const _macLength = 16;

  /// Below this the work is too short to be worth handing over.
  static const int _besideFrom = 256 * 1024;

  /// How long the sealed file is for content of [length] bytes.
  static int sealedLength(int length) {
    final padded = SyncEnvelope.paddedLength(_lengthBytes + length);
    return 1 + padded + (padded / partLength).ceil() * _macLength;
  }

  Future<void> seal(
    Uint8List content, {
    required String setId,
    required String name,
    required String tag,
    required File into,
  }) async {
    final job = (
      content: content,
      path: into.path,
      key: await _keys.objectKey(name),
      place: _place(setId, name, tag),
    );
    await (content.length < _besideFrom ? _seal(job) : compute(_seal, job));
  }

  /// Throws [SyncObjectException] when it is damaged, cut short or not what
  /// it is taken for.
  Future<Uint8List> open(File sealed, {required String setId, required String name, required String tag}) async {
    final job = (path: sealed.path, key: await _keys.objectKey(name), place: _place(setId, name, tag));
    return sealed.lengthSync() < _besideFrom ? _open(job) : compute(_open, job);
  }

  static List<int> _place(String setId, String name, String tag) => utf8.encode('file|$_format|$setId|$name|$tag');

  static List<int> _nonce(int index, {required bool isLast}) => (ByteData(12)
        ..setUint32(4, index)
        ..setUint8(11, isLast ? 1 : 0))
      .buffer
      .asUint8List();

  static Future<void> _seal(({Uint8List content, String path, Uint8List key, List<int> place}) job) async {
    final aes = AesGcm.with256bits();
    final key = SecretKey(job.key);
    final total = SyncEnvelope.paddedLength(_lengthBytes + job.content.length);
    final parts = (total / partLength).ceil();
    final file = await File(job.path).open(mode: FileMode.write);
    try {
      await file.writeByte(_format);
      await Future.forEach(Iterable<int>.generate(parts), (i) async {
        final start = i * partLength;
        final part = Uint8List(min(partLength, total - start));
        if (i == 0) ByteData.sublistView(part).setUint64(0, job.content.length);
        final skip = i == 0 ? _lengthBytes : 0;
        final from = max(0, start - _lengthBytes);
        final to = min(job.content.length, start + part.length - _lengthBytes);
        if (to > from) part.setRange(skip, skip + to - from, job.content, from);
        final box = await aes.encrypt(part, secretKey: key, nonce: _nonce(i, isLast: i == parts - 1), aad: job.place);
        await file.writeFrom(box.cipherText);
        await file.writeFrom(box.mac.bytes);
      });
      await file.flush();
    } finally {
      await file.close();
    }
  }

  static Future<Uint8List> _open(({String path, Uint8List key, List<int> place}) job) async {
    final file = await File(job.path).open();
    try {
      if (await file.length() < 1 + _macLength + _lengthBytes) throw const SyncObjectException();
      if (await file.readByte() > _format) throw const SyncTooNewException();
      final sealed = await file.length() - 1;
      final parts = (sealed / (partLength + _macLength)).ceil();
      final aes = AesGcm.with256bits();
      final key = SecretKey(job.key);
      final clear = Uint8List(sealed - parts * _macLength);
      await Future.forEach(Iterable<int>.generate(parts), (i) async {
        final part = await file.read(partLength + _macLength);
        final end = part.length - _macLength;
        final opened = await aes.decrypt(
          SecretBox(
            Uint8List.sublistView(part, 0, end),
            nonce: _nonce(i, isLast: i == parts - 1),
            mac: Mac(Uint8List.sublistView(part, end)),
          ),
          secretKey: key,
          aad: job.place,
        );
        clear.setAll(i * partLength, opened);
      });
      final length = ByteData.sublistView(clear).getUint64(0);
      return Uint8List.sublistView(clear, _lengthBytes, _lengthBytes + length);
    } on SyncTooNewException {
      rethrow;
    } on Object {
      throw const SyncObjectException();
    } finally {
      await file.close();
    }
  }
}
