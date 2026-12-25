import 'dart:convert';
import 'dart:typed_data';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

BackupManifest sample({WrappedKey? wrappedKey, List<String>? ownerTags}) => BackupManifest(
      header: ManifestHeader(
        createdAt: DateTime.utc(2026, 12, 6, 10, 30),
        deviceInstallId: 'install-1',
        deviceModel: 'Pixel 9',
        platform: 'android',
        appVersion: '1.2.3',
        wrappedKey: wrappedKey,
        ownerTags: ownerTags,
      ),
      accounts: const [
        ManifestAccount(
          id: 'a1',
          type: 'server',
          displayName: 'Hossam',
          email: 'h@example.com',
          provider: 'google',
        ),
        ManifestAccount(id: 'a2', type: 'device_only', displayName: 'Local'),
      ],
      generations: const [
        ManifestGeneration(
          generation: 2,
          dbObject: 'db-2',
          dbBytes: 100,
          schemaVersion: 7,
          files: {
            'a1/x.png': FileRef(owner: 'a1', fileName: 'x.png', bytes: 5, objectName: 'obj-x'),
            'a2/y.pdf': FileRef(owner: 'a2', fileName: 'y.pdf', bytes: 9, objectName: 'obj-y'),
          },
        ),
        ManifestGeneration(
          generation: 1,
          dbObject: 'db-1',
          dbBytes: 90,
          schemaVersion: 6,
          files: {
            'a1/x.png': FileRef(owner: 'a1', fileName: 'x.png', bytes: 5, objectName: 'obj-x'),
            'a1/z.png': FileRef(owner: 'a1', fileName: 'z.png', bytes: 3, objectName: 'obj-z'),
          },
        ),
      ],
    );

Future<WrappedKey> wrapped() => wrapMaster(BackupKeys.generate().master, 'correct horse');

void main() {
  final key = Uint8List(32)..fillRange(0, 32, 3);

  test('round-trips', () async {
    final m = sample(wrappedKey: await wrapped());
    final back = await ManifestCodec.decode(await ManifestCodec.encode(m, key), key);
    expect(back.toJson(), m.toJson());
    expect(back.header.createdAt.isUtc, isTrue);
    expect(back.header.formatVersion, 2);
  });

  test('readHeader works without key and exposes wrappedKey', () async {
    final w = await wrapped();
    final bytes = await ManifestCodec.encode(sample(wrappedKey: w), key);
    final h = ManifestCodec.readHeader(bytes);
    expect(h.deviceModel, 'Pixel 9');
    expect(h.platform, 'android');
    expect(h.wrappedKey!.toJson(), w.toJson());
  });

  test('readHeader exposes the backup size; a header without one reads back as null', () async {
    final m = sample();
    final sized = BackupManifest(
      header: ManifestHeader(
        createdAt: m.header.createdAt,
        deviceInstallId: m.header.deviceInstallId,
        deviceModel: m.header.deviceModel,
        platform: m.header.platform,
        appVersion: m.header.appVersion,
        sizeBytes: 4096,
      ),
      accounts: m.accounts,
      generations: m.generations,
    );
    expect(ManifestCodec.readHeader(await ManifestCodec.encode(sized, key)).sizeBytes, 4096);
    expect(ManifestCodec.readHeader(await ManifestCodec.encode(m, key)).sizeBytes, isNull);
  });

  test('absent wrappedKey reads back as null', () async {
    final bytes = await ManifestCodec.encode(sample(), key);
    expect(ManifestCodec.readHeader(bytes).wrappedKey, isNull);
    expect((await ManifestCodec.decode(bytes, key)).header.wrappedKey, isNull);
  });

  test('wrong key throws', () async {
    final bytes = await ManifestCodec.encode(sample(), key);
    await expectLater(
      ManifestCodec.decode(bytes, Uint8List(32)),
      throwsA(isA<BackupDecryptException>()),
    );
  });

  test('flipped ciphertext byte throws', () async {
    final bytes = await ManifestCodec.encode(sample(), key);
    bytes[bytes.length - 1] ^= 1;
    await expectLater(ManifestCodec.decode(bytes, key), throwsA(isA<BackupDecryptException>()));
  });

  test('version 1 blob throws unsupported version', () async {
    // The retired recovery-code blob layout: same magic, version byte 1.
    final v1 = Uint8List.fromList([0x42, 0x4C, 0x53, 0x4D, 1, ...List.filled(48, 0)]);
    expect(
      () => ManifestCodec.readHeader(v1),
      throwsA(isA<BackupDecryptException>().having((e) => e.message, 'message', 'unsupported version')),
    );
    await expectLater(
      ManifestCodec.decode(v1, key),
      throwsA(isA<BackupDecryptException>().having((e) => e.message, 'message', 'unsupported version')),
    );
  });

  test('bad magic and truncated input throw', () async {
    final bytes = await ManifestCodec.encode(sample(), key);
    final badMagic = Uint8List.fromList(bytes)..[0] = 0;
    expect(() => ManifestCodec.readHeader(badMagic), throwsA(isA<BackupDecryptException>()));
    expect(() => ManifestCodec.readHeader(bytes.sublist(0, 6)), throwsA(isA<BackupDecryptException>()));
    expect(() => ManifestCodec.readHeader(bytes.sublist(0, 20)), throwsA(isA<BackupDecryptException>()));
    await expectLater(
      ManifestCodec.decode(bytes.sublist(0, bytes.length - 40), key),
      throwsA(isA<BackupDecryptException>()),
    );
  });

  test('tampered header throws on decode but readHeader still returns', () async {
    final bytes = await ManifestCodec.encode(sample(), key);
    final text = utf8.decode(bytes.sublist(9, 9 + 200), allowMalformed: true);
    final at = 9 + text.indexOf('Pixel 9');
    bytes[at] = 'Q'.codeUnitAt(0);
    expect(ManifestCodec.readHeader(bytes).deviceModel, 'Qixel 9');
    await expectLater(ManifestCodec.decode(bytes, key), throwsA(isA<BackupDecryptException>()));
  });

  test('encoded bytes do not leak email or object names', () async {
    final bytes = await ManifestCodec.encode(sample(), key);
    final haystack = latin1.decode(bytes);
    expect(haystack, isNot(contains('h@example.com')));
    expect(haystack, isNot(contains('obj-x')));
  });

  test('body shorter than nonce + mac throws', () async {
    final bytes = await ManifestCodec.encode(sample(), key);
    final headerLen = ByteData.sublistView(bytes, 5, 9).getUint32(0);
    final cut = bytes.sublist(0, 9 + headerLen + 10);
    await expectLater(ManifestCodec.decode(cut, key), throwsA(isA<BackupDecryptException>()));
  });

  test('referencedObjects is the union of file and db objects', () {
    expect(sample().referencedObjects, {'db-1', 'db-2', 'obj-x', 'obj-y', 'obj-z'});
  });

  group('owner tags', () {
    test('are the truncated HMAC-SHA256 of the id, base64url without padding', () async {
      // Reference: base64url(HMAC-SHA256(key "balsm.backup.owner.v1", msg "u1")[:16]).
      expect(await backupOwnerTag('u1'), 'V5XBbWC7BSXRTNlz440D3Q');
      expect(await backupOwnerTag('a1'), 'StCfjSahMpv7cJrXN8I8ew');
      expect(base64Url.decode('${await backupOwnerTag('u1')}=='), hasLength(16));
    });

    test('one per account, without repeats, in order', () async {
      final tags = await backupOwnerTags(sample().accounts);
      expect(tags, [await backupOwnerTag('a1'), await backupOwnerTag('a2')]);
      expect(
        await backupOwnerTags(const [
          ManifestAccount(id: 'a1', type: 'server', displayName: 'x'),
          ManifestAccount(id: 'a1', type: 'server', displayName: 'y'),
        ]),
        hasLength(1),
      );
    });

    test('round-trip and readHeader exposes them without a key', () async {
      final tags = await backupOwnerTags(sample().accounts);
      final m = sample(ownerTags: tags);
      final bytes = await ManifestCodec.encode(m, key);
      expect(ManifestCodec.readHeader(bytes).ownerTags, tags);
      final back = await ManifestCodec.decode(bytes, key);
      expect(back.header.ownerTags, tags);
      expect(back.toJson(), m.toJson());
      expect(back.header.formatVersion, 2, reason: 'an optional header key does not change the container');
    });

    test('the plaintext header never holds the raw id, the email or the name', () async {
      final bytes = await ManifestCodec.encode(sample(ownerTags: await backupOwnerTags(sample().accounts)), key);
      final headerLen = ByteData.sublistView(bytes, 5, 9).getUint32(0);
      final header = utf8.decode(bytes.sublist(9, 9 + headerLen));
      expect(header, contains('ownerTags'));
      expect(header, isNot(contains('"a1"')));
      expect(header, isNot(contains('h@example.com')));
      expect(header, isNot(contains('Hossam')));
    });

    test('a legacy header without them decodes, reading them back as null', () async {
      // A header written before owner tags: the same container, no key.
      final bytes = await ManifestCodec.encode(sample(), key);
      expect(utf8.decode(bytes, allowMalformed: true), isNot(contains('ownerTags')));
      expect(ManifestCodec.readHeader(bytes).ownerTags, isNull);
      expect((await ManifestCodec.decode(bytes, key)).header.ownerTags, isNull);
    });

    test('a hand-written legacy header JSON reads as unknown owner', () {
      final h = ManifestHeader.fromJson({
        'formatVersion': 2,
        'createdAt': '2026-01-01T00:00:00.000Z',
        'deviceInstallId': 'i',
        'deviceModel': 'm',
        'platform': 'ios',
        'appVersion': '1.0',
      });
      expect(h.ownerTags, isNull);
      expect(h.toJson(), isNot(contains('ownerTags')));
    });

    test('non-string entries are dropped, a non-list is ignored', () {
      Map<String, dynamic> json(Object? tags) => {
            'createdAt': '2026-01-01T00:00:00.000Z',
            'deviceInstallId': 'i',
            'deviceModel': 'm',
            'platform': 'ios',
            'appVersion': '1.0',
            'ownerTags': tags,
          };
      expect(ManifestHeader.fromJson(json(['a', 3, null, 'b'])).ownerTags, ['a', 'b']);
      expect(ManifestHeader.fromJson(json('a')).ownerTags, isNull);
    });

    test('are bound to the body: swapping or stripping a tag fails decode (AAD)', () async {
      final tag = await backupOwnerTag('a1');
      final bytes = await ManifestCodec.encode(sample(ownerTags: [tag]), key);
      final headerLen = ByteData.sublistView(bytes, 5, 9).getUint32(0);
      final at = 9 + utf8.decode(bytes.sublist(9, 9 + headerLen)).indexOf(tag);

      // Another account's tag in place (same length): readable, never authentic.
      final swapped = Uint8List.fromList(bytes);
      final other = utf8.encode(await backupOwnerTag('intruder'));
      swapped.setRange(at, at + other.length, other);
      expect(ManifestCodec.readHeader(swapped).ownerTags, [await backupOwnerTag('intruder')]);
      await expectLater(ManifestCodec.decode(swapped, key), throwsA(isA<BackupDecryptException>()));

      // The key renamed so the tags vanish: a "legacy" header that is not.
      final stripped = Uint8List.fromList(bytes);
      final name = 9 + utf8.decode(bytes.sublist(9, 9 + headerLen)).indexOf('ownerTags');
      stripped[name] = 'x'.codeUnitAt(0);
      expect(ManifestCodec.readHeader(stripped).ownerTags, isNull);
      await expectLater(ManifestCodec.decode(stripped, key), throwsA(isA<BackupDecryptException>()));
    });
  });
}
