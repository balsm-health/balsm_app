import 'dart:async';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Snapshot implements SnapshotPort {
  @override
  Future<Map<String, dynamic>> export() async => {'tables': <String, dynamic>{}};
  @override
  Future<void> import(Map<String, dynamic> snapshot) async {}
}

/// Holds each upload until [release] is called.
class _GatedAdapter implements BackupAdapter {
  final uploads = <Uint8List>[];
  final _gate = Completer<void>();
  final started = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<void> upload(Uint8List blob, String key) async {
    if (!started.isCompleted) started.complete();
    await _gate.future;
    uploads.add(blob);
  }

  @override
  Future<Uint8List?> download(String key) async => uploads.lastOrNull;
  @override
  Future<bool> hasBackup(String key) async => uploads.isNotEmpty;
}

void main() {
  late _GatedAdapter adapter;
  late FakeSecureStorage storage;
  late SyncStatusNotifier status;
  late BackupService service;

  setUp(() {
    adapter = _GatedAdapter();
    storage = FakeSecureStorage();
    status = SyncStatusNotifier();
    service = BackupService(
      bus: EventBus(),
      snapshot: _Snapshot(),
      adapter: adapter,
      storage: storage,
      status: status,
      userId: 'u1',
    );
    addTearDown(service.dispose);
  });

  test('nothing is uploaded before a recovery code exists', () async {
    adapter.release();
    await service.backUpNow();
    expect(adapter.uploads, isEmpty);
    expect(status.state.state, SyncState.idle);
  });

  test('a second backup request joins the running one and sees its outcome', () async {
    await service.provisionIfNeeded();
    final first = service.backUpNow();
    await adapter.started.future;
    var joined = false;
    final second = service.backUpNow().then((_) => joined = true);
    await pumpEventQueue();
    expect(joined, isFalse, reason: 'still uploading');

    adapter.release();
    await Future.wait([first, second]);
    expect(adapter.uploads, hasLength(1));
    expect(status.state.state, SyncState.synced);
  });

  test('rotating during a running backup still uploads under the new code', () async {
    final old = (await service.provisionIfNeeded())!;
    final running = service.flush();
    await adapter.started.future;
    final rotating = service.rotate();
    adapter.release();
    await running;
    final rotated = await rotating;

    expect(rotated, isNot(old));
    final clear = await BackupCodec.decrypt(adapter.uploads.last, RecoveryCode.normalize(rotated));
    expect(clear, isNotEmpty);
  });

  test('hydrate reports idle, synced with its time, or offline when dirty', () async {
    await service.hydrateStatus();
    expect(status.state.state, SyncState.idle);
    expect(status.state.lastSyncedAt, isNull);

    await storage.writeToken('balsm.backup.last', '2026-01-02T03:04:05.000');
    await service.hydrateStatus();
    expect(status.state.state, SyncState.synced);
    expect(status.state.lastSyncedAt, DateTime(2026, 1, 2, 3, 4, 5));

    await storage.writeToken('balsm.backup.dirty', '1');
    await service.hydrateStatus();
    expect(status.state.state, SyncState.offline);
  });

  test('providers must be overridden in bootstrap', () {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    expect(() => container.read(backupServiceProvider), throwsA(anything));
    expect(() => container.read(restoreServiceProvider), throwsA(anything));
    expect(container.read(syncStatusProvider).state, SyncState.idle);
  });
}
