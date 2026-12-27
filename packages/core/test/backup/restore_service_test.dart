import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

class _Snapshot implements SnapshotPort {
  @override
  Future<Map<String, dynamic>> export() async => {};
  @override
  Future<void> import(Map<String, dynamic> snapshot) async => fail('nothing to import');
}

class _EmptyCloud implements BackupAdapter {
  @override
  Future<void> upload(Uint8List blob, String key) async {}
  @override
  Future<Uint8List?> download(String key) async => null;
  @override
  Future<bool> hasBackup(String key) async => false;
}

void main() {
  test('restore with no backup in the cloud throws and stores no credentials', () async {
    final storage = FakeSecureStorage();
    final restore = RestoreService(adapter: _EmptyCloud(), snapshot: _Snapshot(), storage: storage, userId: 'u1');
    expect(await restore.hasBackup(), isFalse);
    await expectLater(restore.restore('AAAAA'), throwsStateError);
    expect(await storage.readToken('balsm.backup.recovery'), isNull);
  });
}
