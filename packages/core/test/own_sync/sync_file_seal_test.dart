import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/src/own_sync/crypto/sync_exceptions.dart';
import 'package:core/src/own_sync/crypto/sync_file_seal.dart';
import 'package:core/src/own_sync/crypto/sync_keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;
  late File sealed;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('sync_seal');
    sealed = File('${folder.path}/sealed');
  });
  tearDown(() => folder.delete(recursive: true));

  final keys = SyncKeys(Uint8List.fromList(List.filled(32, 7)));
  Uint8List invented(int length) => Uint8List.fromList(List.generate(length, (i) => i % 251));
  Future<void> seal(Uint8List content, {String name = 'n'}) =>
      SyncFileSeal(keys).seal(content, setId: 's', name: name, tag: 't', into: sealed);
  Future<Uint8List> open({SyncKeys? using, String name = 'n', String tag = 't', String setId = 's'}) =>
      SyncFileSeal(using ?? keys).open(sealed, setId: setId, name: name, tag: tag);
  final isRefused = throwsA(isA<SyncObjectException>());

  const mib = SyncFileSeal.partLength;
  for (final length in [0, 1, 1000, mib - 9, mib - 8, mib - 7, mib, 2 * mib - 8, 2 * mib + 5]) {
    test('$length bytes come back as they were', () async {
      await seal(invented(length));
      expect(await open(), invented(length));
    });

    test('$length bytes are as long as was said', () async {
      await seal(invented(length));
      expect(sealed.lengthSync(), SyncFileSeal.sealedLength(length));
    });
  }

  test('nothing of it can be read', () async {
    await seal(utf8.encode('invented words'));
    expect(latin1.decode(sealed.readAsBytesSync()), isNot(contains('invented')));
  });

  test('files of about the same size are the same size', () {
    expect(SyncFileSeal.sealedLength(300100), SyncFileSeal.sealedLength(300900));
  });

  test('sealed again under the same name it is the same, so an upload can go on', () async {
    await seal(invented(5000));
    final first = sealed.readAsBytesSync();
    await seal(invented(5000));
    expect(sealed.readAsBytesSync(), first);
  });

  test('under another name it is another', () async {
    await seal(invented(5000));
    final first = sealed.readAsBytesSync();
    await seal(invented(5000), name: 'm');
    expect(sealed.readAsBytesSync(), isNot(first));
  });

  group('is refused', () {
    setUp(() => seal(invented(2 * mib + 5)));

    test('with one bit changed', () async {
      final bytes = sealed.readAsBytesSync();
      bytes[mib + 100] ^= 1;
      sealed.writeAsBytesSync(bytes);
      await expectLater(open(), isRefused);
    });

    test('cut short by a whole part', () async {
      sealed.writeAsBytesSync(sealed.readAsBytesSync().sublist(0, 1 + mib + 16));
      await expectLater(open(), isRefused);
    });

    test('with its parts in another order', () async {
      final bytes = sealed.readAsBytesSync();
      const part = mib + 16;
      sealed.writeAsBytesSync([
        bytes.first,
        ...bytes.sublist(1 + part, 1 + 2 * part),
        ...bytes.sublist(1, 1 + part),
        ...bytes.sublist(1 + 2 * part),
      ]);
      await expectLater(open(), isRefused);
    });

    test('as another object', () => expectLater(open(name: 'm'), isRefused));
    test('under another tag', () => expectLater(open(tag: 'u'), isRefused));
    test('in another copy', () => expectLater(open(setId: 'r'), isRefused));
    test(
      'with another key',
      () => expectLater(open(using: SyncKeys(Uint8List.fromList(List.filled(32, 8)))), isRefused),
    );
    test('when it is empty', () async {
      sealed.writeAsBytesSync([]);
      await expectLater(open(), isRefused);
    });
  });

  test('of a newer form it asks for an update, not called damaged', () async {
    await seal(invented(5000));
    sealed.writeAsBytesSync(sealed.readAsBytesSync()..[0] = 2);
    await expectLater(open(), throwsA(isA<SyncTooNewException>()));
  });
}
