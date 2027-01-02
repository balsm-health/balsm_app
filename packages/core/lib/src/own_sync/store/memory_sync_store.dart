import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../clock/sync_stamp.dart';
import '../crypto/sync_set_header.dart';
import 'sync_store.dart';

/// A pretend cloud, for tests and for building sync before a real one is
/// connected. Never sends anything anywhere. Its faults are switches.
class MemorySyncStore implements SyncStore {
  MemorySyncStore({required this.now, this.account = 'account'});

  /// The cloud's clock.
  DateTime Function() now;

  final String account;

  final Map<String, Map<String, ({SyncObjectInfo info, Uint8List bytes})>> _sets = {};
  final List<({String setId, String name, SyncObjectInfo? added})> _log = [];

  /// Called with every call's name, before and after it is done; throw to
  /// fail it, or take time to let another phone in between.
  FutureOr<void> Function(String call, {required bool done})? onCall;

  /// Objects written but not listed yet: a cloud whose listing lags.
  final Set<String> unlisted = {};

  /// Objects listed but not readable just now.
  final Set<String> unreadable = {};

  /// Cursors made before this many changes are refused as expired.
  int expiredBefore = 0;

  int calls = 0;

  /// Every object of [setId]: name to bytes.
  Map<String, Uint8List> objectsOf(String setId) => (_sets[setId] ?? const {}).map((k, v) => MapEntry(k, v.bytes));

  List<SyncObjectInfo> infosOf(String setId) => (_sets[setId] ?? const {}).values.map((o) => o.info).toList();

  /// Damages or replaces the stored bytes of [name].
  void overwrite(String setId, String name, Uint8List bytes) =>
      _sets[setId]![name] = (info: _sets[setId]![name]!.info, bytes: bytes);

  /// The copy disappears, as when it is deleted in the provider's settings.
  void vanish(String setId) => _sets.remove(setId)?.keys.map((n) => (setId: setId, name: n, added: null)).forEach(
        _log.add,
      );

  Future<T> _call<T>(String name, T Function() body) async {
    calls++;
    await onCall?.call(name, done: false);
    final result = body();
    await onCall?.call(name, done: true);
    return result;
  }

  @override
  Future<List<FoundHeader>> headers() => _call(
        'headers',
        () => _sets.entries
            .expand((s) => s.value.values.map((o) => FoundHeader(setId: s.key, object: o.info, bytes: o.bytes)))
            .where((h) => h.object.tag == SyncSetHeader.tag && !unlisted.contains(h.object.name))
            .toList(),
      );

  @override
  Future<String> newName() async => SyncStamp.newObjectName();

  @override
  Future<SyncChanges> changes(String setId, String? cursor) => _call('changes', () {
        final from = cursor == null ? 0 : int.parse(cursor);
        if (cursor != null && from < expiredBefore) throw const SyncCursorExpiredException();
        final present = infosOf(setId).where((i) => !unlisted.contains(i.name));
        final since = _log.skip(from).where((e) => e.setId == setId);
        final added = since.map((e) => e.added?.name).nonNulls.toSet();
        return SyncChanges(
          present: (cursor == null ? present : present.where((i) => added.contains(i.name))).toList(),
          removed: cursor == null ? const [] : since.where((e) => e.added == null).map((e) => e.name).toList(),
          // A lagging object is listed again next time.
          cursor: '${_log.indexWhere((e) => unlisted.contains(e.name)).let((i) => i < 0 ? _log.length : i)}',
          isFull: cursor == null,
        );
      });

  @override
  Future<Uint8List?> get(String setId, String name) =>
      _call('get', () => unreadable.contains(name) ? null : _sets[setId]?[name]?.bytes);

  @override
  Future<bool> has(String setId, String name) =>
      _call('has', () => !unreadable.contains(name) && (_sets[setId]?.containsKey(name) ?? false));

  /// How much of a file goes through in one call before the connection breaks.
  int? breaksAfter;

  /// Bytes of files that were sent and received, each time they were.
  int sentBytes = 0;
  int receivedBytes = 0;

  /// The names of what was stored as a file.
  final Set<String> files = {};
  final Map<String, Uint8List> _begun = {};

  @override
  Future<SyncObjectInfo> putFile(
    String setId, {
    required String name,
    required String tag,
    required File file,
    String? session,
    Future<void> Function(String session)? onSession,
    Future<void> Function()? onAlive,
  }) async {
    await onAlive?.call();
    if (_sets[setId]?[name] case final stored?) return stored.info;
    final bytes = file.readAsBytesSync();
    final done = _begun[session] ?? Uint8List(0);
    final part = min(bytes.length - done.length, breaksAfter ?? bytes.length);
    await _call('putFile', () {
      sentBytes += part;
      _begun[name] = Uint8List.fromList([...done, ...bytes.skip(done.length).take(part)]);
    });
    await onSession?.call(name);
    if (_begun[name]!.length < bytes.length) throw const SyncOfflineException();
    files.add(name);
    return putNew(setId, name: name, tag: tag, bytes: _begun.remove(name)!);
  }

  @override
  Future<bool> getFile(String setId, String name, {required File into, Future<void> Function()? onAlive}) async {
    await onAlive?.call();
    final bytes = await _call('getFile', () => unreadable.contains(name) ? null : _sets[setId]?[name]?.bytes);
    if (bytes == null) return false;
    final done = into.existsSync() ? into.lengthSync() : 0;
    final part = min(bytes.length - done, breaksAfter ?? bytes.length);
    receivedBytes += part;
    into.writeAsBytesSync(bytes.skip(done).take(part).toList(), mode: FileMode.append);
    if (done + part < bytes.length) throw const SyncOfflineException();
    return true;
  }

  @override
  Future<SyncObjectInfo> putNew(
    String setId, {
    required String name,
    required String tag,
    required Uint8List bytes,
  }) =>
      _call('put', () {
        final objects = _sets.putIfAbsent(setId, () => {});
        if (objects.containsKey(name)) throw StateError('objects are never replaced');
        final info = SyncObjectInfo(name: name, tag: tag, createdAt: now());
        objects[name] = (info: info, bytes: Uint8List.fromList(bytes));
        _log.add((setId: setId, name: name, added: info));
        return info;
      });

  @override
  Future<void> delete(String setId, String name) => _call('delete', () {
        if (_sets[setId]?.remove(name) != null) _log.add((setId: setId, name: name, added: null));
      });

  @override
  Future<DateTime> serverTime() => _call('time', now);

  @override
  Future<String> accountId() => _call('account', () => account);
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
