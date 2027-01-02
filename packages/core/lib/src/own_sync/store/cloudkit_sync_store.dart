import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

import '../../extensions/awake_timeout.dart';
import '../clock/sync_stamp.dart';
import '../crypto/sync_file_seal.dart';
import '../crypto/sync_set_header.dart';
import 'sync_store.dart';

/// [SyncStore] in the patient's private iCloud database, through the iOS
/// `CloudKitSyncPlugin`: a zone of its own, apart from the backup's records.
///
/// A record is named `<set>/<name>`, so what iCloud says of a removed one is
/// enough to tell which copy it was in. A cursor is iCloud's change token.
///
/// An error is never taken for "not there": only iCloud's own answer that a
/// record or the zone does not exist is.
class CloudKitSyncStore implements ReplacingSyncStore {
  CloudKitSyncStore({MethodChannel? channel, Future<void> Function(Duration)? delay, Random? random})
      : _channel = channel ?? const MethodChannel('balsm/cloudkit_sync'),
        _delay = delay ?? Future<void>.delayed,
        _random = random ?? Random();

  final MethodChannel _channel;
  final Future<void> Function(Duration) _delay;
  final Random _random;

  /// Apple allows 1 MB for a record without its files. What is larger than
  /// this goes up as a file.
  static const int maxInRecord = 700 * 1024;

  /// Apple allows 400 changes in one request, and at times fewer.
  static const _maxAtOnce = 200;
  static const _attempts = 5;
  static const _firstWait = Duration(seconds: 1);

  /// A longer wait than this is left to the next run.
  static const _longestWait = Duration(seconds: 30);

  /// How long the plugin may wait for iCloud. While iOS wants the password of
  /// the Apple Account a call is never answered, and sync holds up a restore.
  static const _Limit _accountLimit = (quiet: Duration(seconds: 30), atMost: Duration(seconds: 30));
  static const _Limit _limit = (quiet: Duration(minutes: 1), atMost: Duration(minutes: 2));
  static const _Limit _listingLimit = (quiet: Duration(minutes: 1), atMost: Duration(minutes: 10));

  /// Bytes kept in the record itself come and go without a sign of life.
  static final _Limit _readingLimit = (
    quiet: _limit.quiet + _timeFor(maxInRecord),
    atMost: const Duration(minutes: 20),
  );

  static _Limit _writingLimit(int bytes, {required bool isAsset}) => (
        quiet: _limit.quiet + (isAsset ? Duration.zero : _timeFor(bytes)),
        atMost: _limit.atMost + _timeFor(bytes),
      );

  /// On a slow mobile network.
  static Duration _timeFor(int bytes) => Duration(seconds: bytes ~/ (8 * 1024));

  /// The plugin keeps the limits itself. When not even it answers, this much
  /// later the call is over all the same.
  static const _grace = Duration(seconds: 15);

  /// The cursor of a cloud that has never had anything.
  static const _fromStart = 'start';

  Future<_Account>? _account;

  @override
  Future<String> accountId() async => (await _open()).id;

  @override
  Future<String> newName() async => SyncStamp.newObjectName();

  @override
  Future<List<FoundHeader>> headers() async {
    final headers = (await _read(null)).present.where((o) => o.object.tag == SyncSetHeader.tag);
    final found = await Future.wait(
      headers.map((h) async {
        final bytes = await get(h.setId, h.object.name);
        return bytes == null ? null : FoundHeader(setId: h.setId, object: h.object, bytes: bytes);
      }),
    );
    return found.nonNulls.toList();
  }

  @override
  Future<SyncChanges> changes(String setId, String? cursor) async {
    final read = await _read(cursor);
    return SyncChanges(
      present: read.present.where((o) => o.setId == setId).map((o) => o.object).toList(),
      removed: read.removed.where((r) => r.setId == setId).map((r) => r.name).toList(),
      cursor: read.cursor,
      // Without a zone there is nothing, and that is everything.
      isFull: cursor == null || read.cursor == _fromStart,
    );
  }

  Future<_Listing> _read(String? cursor) async {
    final isFromStart = cursor == null || cursor == _fromStart;
    try {
      final answer = await _call<Map<Object?, Object?>>(
        'changes',
        {
          if (!isFromStart) 'cursor': base64Decode(cursor),
        },
        _listingLimit,
      );
      return (
        present: (answer['present']! as List<Object?>).map((o) => _storedOf(o! as Map<Object?, Object?>)).toList(),
        // From the start there is nothing it could have been removed from.
        removed: isFromStart
            ? const <_RecordName>[]
            : (answer['removed']! as List<Object?>).map((n) => _nameOf(n! as String)).toList(),
        cursor: base64Encode(answer['cursor']! as Uint8List),
      );
    } on _Refused catch (e) {
      if (e.isNoZone && isFromStart) {
        return (present: const <_Stored>[], removed: const <_RecordName>[], cursor: _fromStart);
      }
      // The zone of this cursor is gone: only a full look can say what is left.
      if (e.isNoZone || e.code == 'cursorExpired') throw const SyncCursorExpiredException();
      throw e.failure;
    }
  }

  @override
  Future<Uint8List?> get(String setId, String name) async {
    try {
      return await _call<Uint8List?>('get', {'name': '$setId/$name'}, _readingLimit);
    } on _Refused catch (e) {
      return e.isNoZone || e.code == 'missing' ? null : throw e.failure;
    }
  }

  @override
  Future<bool> has(String setId, String name) async {
    try {
      return await _call<bool>('has', {'name': '$setId/$name'});
    } on _Refused catch (e) {
      return e.isNoZone || e.code == 'missing' ? false : throw e.failure;
    }
  }

  /// iCloud reads the file from the phone's storage by itself. It cannot go
  /// on with an upload that broke off: that starts over.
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
    final length = file.lengthSync();
    if (length <= maxInRecord) return putNew(setId, name: name, tag: tag, bytes: await file.readAsBytes());
    return _put(setId, name: name, tag: tag, path: file.path, length: length, removing: const []);
  }

  /// iCloud gives a file whole or not at all: what was begun starts over.
  @override
  Future<bool> getFile(String setId, String name, {required File into, Future<void> Function()? onAlive}) async {
    await onAlive?.call();
    try {
      return await _call<bool>(
        'getFile',
        {'name': '$setId/$name', 'path': into.path},
        (quiet: _readingLimit.quiet, atMost: _limit.atMost + _timeFor(_largest)),
      );
    } on _Refused catch (e) {
      return e.isNoZone || e.code == 'missing' ? false : throw e.failure;
    }
  }

  /// What a sealed file may measure at most, for the time one may take:
  /// earlier versions of Balsm sent files of up to 100 MB.
  static final int _largest = SyncFileSeal.sealedLength(100 * 1024 * 1024);

  @override
  Future<SyncObjectInfo> putNew(
    String setId, {
    required String name,
    required String tag,
    required Uint8List bytes,
  }) =>
      _put(setId, name: name, tag: tag, bytes: bytes, removing: const []);

  /// The new object and the removals are one request, all or nothing. Where
  /// iCloud does not take them together, the new object goes first.
  @override
  Future<SyncObjectInfo> replace(
    String setId, {
    required String name,
    required String tag,
    required Uint8List bytes,
    required List<String> removing,
  }) async {
    if (removing.length < _maxAtOnce) {
      try {
        return await _put(setId, name: name, tag: tag, bytes: bytes, removing: removing);
      } on SyncStoreFailedException {
        // One after the other, below.
      }
    }
    final made = await _put(setId, name: name, tag: tag, bytes: bytes, removing: const []);
    await _remove(removing.map((n) => '$setId/$n').toList());
    return made;
  }

  Future<SyncObjectInfo> _put(
    String setId, {
    required String name,
    required String tag,
    required List<String> removing,
    Uint8List? bytes,
    String? path,
    int? length,
    bool? asAsset,
    bool mayMakeZone = true,
  }) async {
    final size = length ?? bytes!.length;
    final isAsset = asAsset ?? size > maxInRecord;
    try {
      final at = await _call<int>(
        'put',
        {
          'name': '$setId/$name',
          'tag': tag,
          if (path == null) 'bytes': bytes else 'path': path,
          'asAsset': isAsset,
          'removing': removing.map((n) => '$setId/$n').toList(),
        },
        _writingLimit(size, isAsset: isAsset),
      );
      return SyncObjectInfo(name: name, tag: tag, createdAt: _time(at));
    } on _Refused catch (e) {
      switch (e.code) {
        // An earlier try arrived, and only its answer was lost.
        case 'exists' when removing.isEmpty:
          return SyncObjectInfo(name: name, tag: tag, createdAt: _time(e.details as int? ?? 0));
        case 'limit' when !isAsset && removing.isEmpty:
          return _put(setId, name: name, tag: tag, bytes: bytes, removing: removing, asAsset: true);
        // Deleted in the iPhone's settings, the copy starts again only with a
        // new first object.
        case 'zoneMissing' || 'zoneDeleted' when mayMakeZone && (e.code == 'zoneMissing' || tag == SyncSetHeader.tag):
          await _createZone(isClock: false);
          return _put(
            setId,
            name: name,
            tag: tag,
            bytes: bytes,
            path: path,
            length: length,
            removing: removing,
            asAsset: asAsset,
            mayMakeZone: false,
          );
        default:
          throw e.failure;
      }
    }
  }

  @override
  Future<void> delete(String setId, String name) => _remove(['$setId/$name']);

  Future<void> _remove(List<String> names) async {
    if (names.isEmpty) return;
    if (names.length > _maxAtOnce) return _removeHalves(names);
    try {
      await _call<void>('delete', {'names': names});
    } on _Refused catch (e) {
      if (e.isNoZone || e.code == 'missing') return;
      if (e.code == 'limit' && names.length > 1) return _removeHalves(names);
      throw e.failure;
    }
  }

  Future<void> _removeHalves(List<String> names) async {
    final half = names.length ~/ 2;
    await _remove(names.sublist(0, half));
    await _remove(names.sublist(half));
  }

  /// iCloud tells its time only by what it stores. That record is in a zone of
  /// its own: it is not a change of the copy, and a zone the patient deleted
  /// is not made again by asking for the time.
  @override
  Future<DateTime> serverTime() async {
    try {
      return _time(await _call<int>('time'));
    } on _Refused catch (e) {
      if (!e.isNoZone) throw e.failure;
    }
    await _createZone(isClock: true);
    try {
      return _time(await _call<int>('time'));
    } on _Refused catch (e) {
      throw e.failure;
    }
  }

  Future<void> _createZone({required bool isClock}) async {
    try {
      await _call<void>('createZone', {'isClock': isClock});
    } on _Refused catch (e) {
      throw e.failure;
    }
  }

  static DateTime _time(int milliseconds) => milliseconds > 0
      ? DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true)
      : throw const SyncStoreFailedException();

  static _RecordName _nameOf(String record) {
    final slash = record.indexOf('/');
    return slash < 0
        ? (setId: '', name: record)
        : (setId: record.substring(0, slash), name: record.substring(slash + 1));
  }

  static _Stored _storedOf(Map<Object?, Object?> record) {
    final (:setId, :name) = _nameOf(record['name']! as String);
    return (
      setId: setId,
      object: SyncObjectInfo(name: name, tag: record['tag']! as String, createdAt: _time(record['at']! as int)),
    );
  }

  Future<_Account> _open() async {
    try {
      return await (_account ??= _askWho());
    } on Object {
      _account = null;
      rethrow;
    }
  }

  Future<_Account> _askWho() async {
    try {
      final answer = await _trying<Map<Object?, Object?>>('account', const {}, _accountLimit);
      return (id: answer['id']! as String, session: answer['session']! as int);
    } on _Refused catch (e) {
      throw e.failure;
    }
  }

  /// Every call names the account it is for: after a change of account the
  /// plugin refuses it, and this store is of no more use.
  Future<T> _call<T>(String method, [Map<String, Object?> args = const {}, _Limit limit = _limit]) async =>
      _trying(method, {...args, 'session': (await _open()).session}, limit);

  /// Waits and tries again when iCloud is busy, as long as it asks for. What
  /// it did not answer is not tried again: it may have arrived.
  Future<T> _trying<T>(String method, Map<String, Object?> args, _Limit limit, {int attempt = 1}) async {
    final Duration wait;
    try {
      final answer = _channel.invokeMethod<T>(method, {
        ...args,
        'quiet': limit.quiet.inSeconds,
        'atMost': limit.atMost.inSeconds,
      });
      return await answer.awakeTimeout(limit.atMost + _grace) as T;
    } on TimeoutException {
      throw const _Refused('silent', null);
    } on PlatformException catch (e) {
      final asked = e.details;
      wait = e.code == 'busy' && asked is num
          ? Duration(milliseconds: (asked * 1000).ceil())
          : _firstWait * (1 << (attempt - 1));
      if (e.code != 'busy' || attempt >= _attempts || wait > _longestWait) throw _Refused(e.code, e.details);
    } on MissingPluginException {
      throw const SyncStoreFailedException();
    }
    await _delay(wait + Duration(milliseconds: _random.nextInt(1000)));
    return _trying(method, args, limit, attempt: attempt + 1);
  }
}

/// Without a sign of life, and in all.
typedef _Limit = ({Duration quiet, Duration atMost});
typedef _Account = ({String id, int session});
typedef _RecordName = ({String setId, String name});
typedef _Listing = ({List<_Stored> present, List<_RecordName> removed, String cursor});
typedef _Stored = ({String setId, SyncObjectInfo object});

/// The plugin's answer to a call that did not work, by its kind.
class _Refused implements Exception {
  const _Refused(this.code, this.details);

  final String code;
  final Object? details;

  bool get isNoZone => code == 'zoneMissing' || code == 'zoneDeleted';

  SyncStoreException get failure => switch (code) {
        'quota' => const SyncStoreFullException(),
        'noAccount' => const SyncSignedOutException(),
        'network' => const SyncOfflineException(),
        'silent' => const SyncNotAnsweringException(),
        _ => const SyncStoreFailedException(),
      };
}
