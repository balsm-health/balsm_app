import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final a = Uint8List.fromList(List.generate(32, (i) => i));
  final b = Uint8List.fromList(List.generate(32, (i) => 255 - i));

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('each backup has its own synced item; one never overwrites another', () async {
    final phoneA = ICloudKeychainKeyStore();
    final phoneB = ICloudKeychainKeyStore();
    await phoneA.put(VaultedKey('backup-a', a));
    await phoneB.put(VaultedKey('backup-b', b));

    expect((await phoneB.get('backup-a'))!.master, a);
    expect((await phoneA.get('backup-b'))!.master, b);
    expect(await phoneA.get('backup-c'), isNull);
  });

  test("delete removes only the named backup's item", () async {
    final store = ICloudKeychainKeyStore();
    await store.put(VaultedKey('backup-a', a));
    await store.put(VaultedKey('backup-b', b));

    await store.delete('backup-a');

    expect(await store.get('backup-a'), isNull);
    expect((await store.get('backup-b'))!.master, b);
  });

  test('items are named by backup id', () async {
    await ICloudKeychainKeyStore().put(VaultedKey('backup-a', a));
    expect(await const FlutterSecureStorage().readAll(), contains('balsm.backup.sync.bmk.backup-a'));
  });

  test('a malformed backup id is refused', () async {
    expect(() => ICloudKeychainKeyStore().get('a/b'), throwsArgumentError);
  });
}
