import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers the channel as `CloudKitSyncPlugin.swift` does, over a pretend
/// iCloud: one account's private database, with zones that have to be made
/// first. Its faults are switches.
class FakeCloudKit {
  static const account = '_invented';

  /// iCloud's clock.
  DateTime now = DateTime.utc(2020, 6, 1, 12);

  final Map<String, ({String tag, Uint8List bytes, bool isAsset, DateTime at})> records = {};
  final List<({String name, bool isRemoval})> _log = [];
  final Set<bool> _zones = {};
  bool _isDeletedByUser = false;

  /// Tokens older than this many changes are refused.
  int expiredBefore = 0;

  /// Thrown by the next calls, one each; null lets one through.
  final List<PlatformException?> failures = [];

  /// Thrown after the next saves were stored: the answer is lost.
  final List<PlatformException> lostAnswers = [];
  final Set<String> unreadable = {};

  /// Calls, by name, that are done and then never answered: iOS waits for the
  /// password of the Apple Account.
  final Set<String> silent = {};

  /// More changes than this in one request are too many.
  int limit = 400;

  /// Every call, by its name and what it was given.
  final List<MethodCall> calls = [];
  int _phones = 0;

  /// The channel of one more phone (or app start) of this account.
  FakeCloudKitChannel connect() => FakeCloudKitChannel._(this, 'balsm/cloudkit_sync_${_phones++}');

  static PlatformException error(String code, [Object? details]) => PlatformException(code: code, details: details);

  /// The patient deletes Balsm's data in the iPhone's settings.
  void deleteInSettings() {
    records.clear();
    _log.clear();
    _zones.clear();
    _isDeletedByUser = true;
  }

  void _needsZone({bool isClock = false}) {
    if (_zones.contains(isClock)) return;
    throw error(_isDeletedByUser && !isClock ? 'zoneDeleted' : 'zoneMissing');
  }

  void fail() {
    final failure = failures.isEmpty ? null : failures.removeAt(0);
    if (failure != null) throw failure;
  }

  Object? _answer(MethodCall call) {
    calls.add(call);
    fail();
    final args = (call.arguments as Map<Object?, Object?>?) ?? const {};
    now = now.add(const Duration(milliseconds: 1));
    return switch (call.method) {
      'createZone' => _createZone(isClock: args['isClock']! as bool),
      'changes' => _changes(args['cursor'] as Uint8List?),
      'get' => _get(args['name']! as String),
      'has' => _has(args['name']! as String),
      'getFile' => _getFile(args['name']! as String, File(args['path']! as String)),
      'put' => _put(args),
      'delete' => _delete((args['names']! as List<Object?>).cast()),
      'time' => _time(),
      final other => throw StateError(other),
    };
  }

  Object? _createZone({required bool isClock}) {
    _zones.add(isClock);
    _isDeletedByUser = _isDeletedByUser && isClock;
    return null;
  }

  int _time() {
    _needsZone(isClock: true);
    return now.millisecondsSinceEpoch;
  }

  Map<String, Object?> _changes(Uint8List? cursor) {
    _needsZone();
    final from = cursor == null ? 0 : int.parse(String.fromCharCodes(cursor));
    if (cursor != null && (from < expiredBefore || from > _log.length)) throw error('cursorExpired');
    final names = _log.skip(from).map((e) => e.name).toSet();
    return {
      'present': names
          .where(records.containsKey)
          .map((n) => {'name': n, 'tag': records[n]!.tag, 'at': records[n]!.at.millisecondsSinceEpoch})
          .toList(),
      'removed': names.where((n) => !records.containsKey(n)).toList(),
      'cursor': Uint8List.fromList('${_log.length}'.codeUnits),
    };
  }

  Uint8List? _get(String name) {
    _needsZone();
    final record = records[name] ?? (throw error('missing'));
    return unreadable.contains(name) ? null : record.bytes;
  }

  bool _has(String name) {
    _get(name);
    return !unreadable.contains(name);
  }

  /// In place of what is there, as the plugin does.
  bool _getFile(String name, File into) {
    final bytes = _get(name);
    if (bytes != null) into.writeAsBytesSync(bytes);
    return bytes != null;
  }

  int _put(Map<Object?, Object?> args) {
    _needsZone();
    final name = args['name']! as String;
    final removing = (args['removing']! as List<Object?>).cast<String>();
    final path = args['path'] as String?;
    final bytes = path == null ? args['bytes']! as Uint8List : File(path).readAsBytesSync();
    final isAsset = args['asAsset']! as bool;
    if (removing.length + 1 > limit || (!isAsset && bytes.length > 1000 * 1000)) throw error('limit');
    if (records[name] case final there?) throw error('exists', there.at.millisecondsSinceEpoch);
    records[name] = (tag: args['tag']! as String, bytes: bytes, isAsset: isAsset, at: now);
    _log.add((name: name, isRemoval: false));
    removing.forEach(_remove);
    if (lostAnswers.isNotEmpty) throw lostAnswers.removeAt(0);
    return now.millisecondsSinceEpoch;
  }

  Object? _delete(List<String> names) {
    _needsZone();
    if (names.length > limit) throw error('limit');
    names.forEach(_remove);
    return null;
  }

  void _remove(String name) {
    if (records.remove(name) != null) _log.add((name: name, isRemoval: true));
  }
}

/// One phone's side of the channel. It counts the changes of account.
class FakeCloudKitChannel {
  FakeCloudKitChannel._(this._cloud, String name) : channel = MethodChannel(name) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, _handle);
  }

  final FakeCloudKit _cloud;
  final MethodChannel channel;
  String account = FakeCloudKit.account;
  int _session = 0;

  void changeAccount(String id) {
    account = id;
    _session++;
  }

  Future<Object?> _handle(MethodCall call) async {
    if (!_cloud.silent.contains(call.method)) return _answerTo(call);
    try {
      _answerTo(call);
    } on PlatformException {
      // Not said either.
    }
    return Completer<Object?>().future;
  }

  Object? _answerTo(MethodCall call) {
    if (call.method == 'account') {
      _cloud.calls.add(call);
      _cloud.fail();
      return {'id': account, 'session': _session};
    }
    final session = (call.arguments as Map<Object?, Object?>)['session'];
    return session == _session ? _cloud._answer(call) : throw FakeCloudKit.error('accountChanged');
  }
}
