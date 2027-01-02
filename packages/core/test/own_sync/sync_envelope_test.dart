import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:core/core.dart' show RecoveryKey;
import 'package:core/src/own_sync/crypto/sync_envelope.dart';
import 'package:core/src/own_sync/crypto/sync_exceptions.dart';
import 'package:core/src/own_sync/crypto/sync_keys.dart';
import 'package:core/src/own_sync/crypto/sync_set_header.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final keys = SyncKeys(Uint8List.fromList(List.generate(32, (i) => i)));
  final envelope = SyncEnvelope(keys);
  const content = <String, Object?>{'note': 'an invented note'};

  Future<Uint8List> sealed() => envelope.seal(content, setId: 's', name: 'n', tag: 't');
  final refused = throwsA(isA<SyncObjectException>());

  test('opens what it sealed', () async {
    expect(await envelope.open(await sealed(), setId: 's', name: 'n', tag: 't'), content);
  });

  test('refuses an object under another name', () async {
    await expectLater(envelope.open(await sealed(), setId: 's', name: 'other', tag: 't'), refused);
  });

  test('refuses an object under another tag', () async {
    await expectLater(envelope.open(await sealed(), setId: 's', name: 'n', tag: 'other'), refused);
  });

  test('refuses an object of another copy', () async {
    await expectLater(envelope.open(await sealed(), setId: 'other', name: 'n', tag: 't'), refused);
  });

  test('refuses a damaged object', () async {
    final bytes = await sealed();
    bytes[40] ^= 1;
    await expectLater(envelope.open(bytes, setId: 's', name: 'n', tag: 't'), refused);
  });

  test('refuses a cut-off object', () async {
    await expectLater(envelope.open(Uint8List.fromList([1, 2, 3]), setId: 's', name: 'n', tag: 't'), refused);
  });

  test('refuses another key', () async {
    final other = SyncEnvelope(SyncKeys.generate());
    await expectLater(other.open(await sealed(), setId: 's', name: 'n', tag: 't'), refused);
  });

  test('stops at a later format', () async {
    final bytes = await sealed();
    bytes[0] = 2;
    await expectLater(envelope.open(bytes, setId: 's', name: 'n', tag: 't'), throwsA(isA<SyncTooNewException>()));
  });

  test('nothing of the content can be read in the object', () async {
    expect(latin1.decode(await sealed()), isNot(contains('invented')));
  });

  test('the same content never looks the same twice', () async {
    expect(await sealed(), isNot(await sealed()));
  });

  group('size', () {
    test('a small object is padded to one size', () async {
      final longer = await envelope.seal({'note': 'x' * 300}, setId: 's', name: 'n', tag: 't');
      expect((await sealed()).length, longer.length);
    });
    test('padding adds at most an eighth', () {
      final sizes = List.generate(500, (i) => 1025 + i * 997);
      expect(sizes.map((n) => SyncEnvelope.paddedLength(n) / n).reduce(max), lessThanOrEqualTo(1.125));
    });
    test('padding never cuts', () {
      final sizes = List.generate(5000, (i) => i);
      expect(sizes.where((n) => SyncEnvelope.paddedLength(n) < n), isEmpty);
    });
    test('a padded body reads back the same', () {
      final body = Uint8List.fromList(List.generate(3000, (i) => i % 251));
      expect(SyncEnvelope.unpad(SyncEnvelope.pad(body)), body);
    });
  });

  group('tag', () {
    test('is the same for the same bucket', () async => expect(await keys.tagOf('b1'), await keys.tagOf('b1')));
    test('differs between buckets', () async => expect(await keys.tagOf('b1'), isNot(await keys.tagOf('b2'))));
    test('differs between keys', () async {
      expect(await SyncKeys.generate().tagOf('b1'), isNot(await keys.tagOf('b1')));
    });
  });

  test('each object has its own key', () async {
    expect(await keys.objectKey('n1'), isNot(await keys.objectKey('n2')));
  });

  test('the key is hidden when printed', () => expect('$keys', 'SyncKeys(hidden)'));

  group('header', () {
    test('opens with the password', () async {
      final header = await SyncSetHeader.create(keys, ownerTag: 'o', password: 'made up pass');
      final opened = await SyncSetHeader.decode(header.encode()).openWithPassword('made up pass');
      expect(opened.master, keys.master);
    });

    test('refuses a wrong password', () async {
      final header = await SyncSetHeader.create(keys, ownerTag: 'o', password: 'made up pass');
      await expectLater(header.openWithPassword('another pass'), throwsA(isA<SyncWrongKeyException>()));
    });

    test('opens with the recovery key', () async {
      final key = RecoveryKey.generate();
      final header = await SyncSetHeader.create(keys, ownerTag: 'o', recovery: key);
      expect((await SyncSetHeader.decode(header.encode()).openWithRecoveryKey(key)).master, keys.master);
    });

    test('without a password no password opens it', () async {
      final header = await SyncSetHeader.create(keys, ownerTag: 'o');
      await expectLater(header.openWithPassword('made up pass'), throwsA(isA<SyncWrongKeyException>()));
    });

    test('knows its own key', () async {
      expect(await (await SyncSetHeader.create(keys, ownerTag: 'o')).isOpenedBy(keys), isTrue);
    });

    test('knows another key is not its own', () async {
      expect(await (await SyncSetHeader.create(keys, ownerTag: 'o')).isOpenedBy(SyncKeys.generate()), isFalse);
    });

    test('stops at a later format', () {
      expect(() => SyncSetHeader.decode(utf8.encode('{"r":2}')), throwsA(isA<SyncTooNewException>()));
    });

    test('refuses garbage', () {
      expect(() => SyncSetHeader.decode(utf8.encode('nonsense')), throwsA(isA<SyncObjectException>()));
    });
  });
}
