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
    expect(() => unwrapMaster(w, 'wrong pass'), throwsA(isA<BackupDecryptException>()));
  });

  test('object names are deterministic per key and differ across keys', () async {
    final data = Uint8List.fromList(utf8.encode('x-ray.pdf bytes'));
    final a = await objectNameFor(Uint8List(32), data);
    expect(a, await objectNameFor(Uint8List(32), data));
    expect(a, isNot(await objectNameFor(Uint8List(32)..[0] = 1, data)));
    expect(a, matches(RegExp(r'^[0-9a-f]{64}$')));
  });
}
