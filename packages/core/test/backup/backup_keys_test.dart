import 'dart:convert';
import 'dart:typed_data';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('sub-keys are 32 bytes, distinct, and stable for one master', () async {
    final k = BackupKeys(Uint8List(32)..fillRange(0, 32, 7));
    final s = await k.snapshotKey();
    final f = await k.fileKey();
    final n = await k.namingKey();
    final m = await k.manifestKey();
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
    await expectLater(unwrapMaster(w, 'wrong pass'), throwsA(isA<BackupDecryptException>()));
  });

  test('tampered cipherText fails to unwrap', () async {
    final w = await wrapMaster(BackupKeys.generate().master, 'correct horse');
    final tampered = WrappedKey(
      salt: w.salt,
      nonce: w.nonce,
      mac: w.mac,
      cipherText: Uint8List.fromList(w.cipherText)..[0] ^= 1,
    );
    await expectLater(unwrapMaster(tampered, 'correct horse'), throwsA(isA<BackupDecryptException>()));
  });

  test('fromJson rejects missing fields and unknown kdf', () async {
    final json = (await wrapMaster(Uint8List(32), 'correct horse')).toJson();
    expect(json['kdf'], 'argon2id-m65536-t3-p1');
    expect(
      () => WrappedKey.fromJson(Map<String, dynamic>.of(json)..remove('mac')),
      throwsA(isA<BackupDecryptException>()),
    );
    expect(
      () => WrappedKey.fromJson(Map<String, dynamic>.of(json)..['salt'] = '***'),
      throwsA(isA<BackupDecryptException>()),
    );
    expect(
      () => WrappedKey.fromJson(Map<String, dynamic>.of(json)..remove('kdf')),
      throwsA(isA<BackupDecryptException>()),
    );
    final other = WrappedKey.fromJson(Map<String, dynamic>.of(json)..['kdf'] = 'other');
    await expectLater(unwrapMaster(other, 'correct horse'), throwsA(isA<BackupDecryptException>()));
  });

  test('known-answer vectors are stable', () async {
    expect(
      hex(await BackupKeys(Uint8List(32)).snapshotKey()),
      '1ba292c53643b9423a3545f87f5b0364615817677a3311e2387b57e46425d316',
    );
    expect(
      await objectNameFor(Uint8List(32), Uint8List.fromList(utf8.encode('balsm'))),
      '84bbc4e3a05e87c2a2eca26ca2ff909d5f29f2e8a2a232de98962fdb9183a732',
    );
  });

  test('object names are deterministic per key and differ across keys', () async {
    final data = Uint8List.fromList(utf8.encode('x-ray.pdf bytes'));
    final a = await objectNameFor(Uint8List(32), data);
    expect(a, await objectNameFor(Uint8List(32), data));
    expect(a, isNot(await objectNameFor(Uint8List(32)..[0] = 1, data)));
    expect(a, matches(RegExp(r'^[0-9a-f]{64}$')));
  });
}
