import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import '../../backup/store/drive_errors.dart';
import '../../data_source/phone_full.dart';
import '../crypto/sync_set_header.dart';
import 'sync_store.dart';

/// [SyncStore] in the patient's private Google Drive `appDataFolder`, beside
/// the backup and apart from it: only files marked with [_setKey] are ever
/// read, listed or deleted.
///
/// An object's name is its Drive file id, taken from Drive beforehand
/// ([newName]). Drive says of a removed file nothing but its id, and an upload
/// repeated under the same id is refused instead of stored twice.
///
/// One HTTP client per store, opened on first use; [close] releases it.
/// Drive's rate limits and its own faults are tried again a few times, each
/// time after a longer, slightly random wait.
class DriveSyncStore implements SyncStore {
  DriveSyncStore({
    required Future<http.Client?> Function() clientFactory,
    Future<void> Function(Duration)? delay,
    Random? random,
  })  : _clientFactory = clientFactory,
        _delay = delay ?? Future<void>.delayed,
        _random = random ?? Random();

  final Future<http.Client?> Function() _clientFactory;
  final Future<void> Function(Duration) _delay;
  final Random _random;

  static const _folder = 'appDataFolder';

  /// The private file property that says which synced copy a file belongs to.
  static const _setKey = 'balsmSyncSet';
  static const _tagKey = 'balsmSyncTag';
  static const _pageSize = 1000;
  static const _namesAtOnce = 50;
  static const _attempts = 5;
  static const _firstWait = Duration(seconds: 1);
  static const _fileFields = 'id, appProperties, createdTime, trashed';

  Future<_DatedClient>? _client;
  final List<String> _names = [];

  /// Releases the connection. The store can be used again afterwards.
  Future<void> close() async {
    final client = _client;
    _client = null;
    try {
      (await client)?.close();
    } on Object {
      // It never opened: nothing to release.
    }
  }

  @override
  Future<List<FoundHeader>> headers() async {
    final files = await _list('${_has(_tagKey, SyncSetHeader.tag)} and trashed = false');
    final found = await Future.wait(
      files.map((f) async {
        final bytes = await get(f.setId, f.object.name);
        return bytes == null ? null : FoundHeader(setId: f.setId, object: f.object, bytes: bytes);
      }),
    );
    return found.nonNulls.toList();
  }

  @override
  Future<String> newName() async {
    if (_names.isEmpty) {
      final made = await _call((api) => api.files.generateIds(count: _namesAtOnce, space: _folder, type: 'files'));
      _names.addAll(made.ids ?? const []);
    }
    return _names.isEmpty ? throw const SyncStoreFailedException() : _names.removeLast();
  }

  /// Drive gives a full listing and the feed of changes separately. The place
  /// in the feed is taken first, so what is stored in between is seen twice
  /// rather than never.
  @override
  Future<SyncChanges> changes(String setId, String? cursor) async {
    if (cursor != null) return _changesSince(setId, cursor);
    final start = (await _call((api) => api.changes.getStartPageToken())).startPageToken;
    if (start == null) throw const SyncStoreFailedException();
    final files = await _list('${_has(_setKey, setId)} and trashed = false');
    return SyncChanges(
      present: files.where((f) => f.setId == setId).map((f) => f.object).toList(),
      removed: const [],
      cursor: start,
      isFull: true,
    );
  }

  Future<SyncChanges> _changesSince(String setId, String cursor) async {
    // A file that changed twice is listed twice: the last one counts.
    final latest = <String, drive.File?>{};
    Future<String> read(String token) async {
      final page = await _changesPage(token);
      latest.addEntries(
        (page.changes ?? const <drive.Change>[])
            .where((c) => c.fileId != null)
            .map((c) => MapEntry(c.fileId!, (c.removed ?? false) || (c.file?.trashed ?? false) ? null : c.file)),
      );
      return page.nextPageToken == null ? page.newStartPageToken ?? token : read(page.nextPageToken!);
    }

    final next = await read(cursor);
    return SyncChanges(
      present: latest.values.map(_objectOf).nonNulls.where((f) => f.setId == setId).map((f) => f.object).toList(),
      removed: latest.entries.where((e) => e.value == null).map((e) => e.key).toList(),
      cursor: next,
      isFull: false,
    );
  }

  Future<drive.ChangeList> _changesPage(String token) => _call(
        (api) => api.changes.list(
          token,
          spaces: _folder,
          includeRemoved: true,
          pageSize: _pageSize,
          $fields: 'nextPageToken, newStartPageToken, changes(fileId, removed, file($_fileFields))',
        ),
        // The token is all that can be wrong with this request.
        onRefused: (status) => const {400, 404, 410}.contains(status) ? const SyncCursorExpiredException() : null,
      );

  @override
  Future<Uint8List?> get(String setId, String name) async {
    try {
      return await _call(
        (api) async {
          final media = await api.files.get(name, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
          final bytes = await media.stream.fold(BytesBuilder(copy: false), (all, chunk) => all..add(chunk));
          return bytes.takeBytes();
        },
        onRefused: (status) => status == 404 ? const _NotThere() : null,
      );
    } on _NotThere {
      return null;
    }
  }

  @override
  Future<bool> has(String setId, String name) async {
    try {
      final file = await _call(
        (api) async => await api.files.get(name, $fields: _fileFields) as drive.File,
        onRefused: (status) => status == 404 ? const _NotThere() : null,
      );
      return !(file.trashed ?? false);
    } on _NotThere {
      return false;
    }
  }

  // Files.

  static const _host = 'www.googleapis.com';
  static const _files = '/drive/v3/files';

  /// Google's own advice: below this, one request.
  static const int resumableFrom = 5 * 1024 * 1024;

  /// Google takes parts of a multiple of 256 KB.
  static const int partLength = 2 * 1024 * 1024;

  /// In parts, each of which may be sent again. The session Drive gives for it
  /// is good for a week; once Drive has forgotten it, the upload starts over.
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
    final length = file.lengthSync();
    await onAlive?.call();
    if (length < resumableFrom) return putNew(setId, name: name, tag: tag, bytes: await file.readAsBytes());
    try {
      final known = session == null ? null : await _progressOf(session, length);
      if (known?.stored case final stored?) return _infoOf(stored);
      final going = known?.next == null ? null : session;
      final place = going ?? await _begin(setId, name: name, tag: tag, length: length);
      if (going == null) await onSession?.call(place);
      return await _sendParts(file, place, from: known?.next ?? 0, length: length, onAlive: onAlive);
    } on _AlreadyThere {
      return _infoOf(await _call((api) async => await api.files.get(name, $fields: _fileFields) as drive.File));
    }
  }

  static SyncObjectInfo _infoOf(drive.File file) => _objectOf(file)?.object ?? (throw const SyncStoreFailedException());

  Future<String> _begin(String setId, {required String name, required String tag, required int length}) async {
    final answer = await _ask(
      () => http.Request(
        'POST',
        Uri.https(_host, '/upload$_files', {'uploadType': 'resumable', 'fields': _fileFields}),
      )
        ..headers.addAll({
          'Content-Type': 'application/json; charset=UTF-8',
          'X-Upload-Content-Type': 'application/octet-stream',
          'X-Upload-Content-Length': '$length',
        })
        ..body = jsonEncode({
          'id': name,
          'name': 'sync/$setId/$name',
          'parents': const [_folder],
          'appProperties': {_setKey: setId, _tagKey: tag},
        }),
      isTaken: (status) => status == 200,
      onRefused: (status) => status == 409 ? const _AlreadyThere() : null,
    );
    await answer.stream.drain<void>();
    return answer.headers['location'] ?? (throw const SyncStoreFailedException());
  }

  /// Where the upload stands: the file once it is whole, else the next byte.
  /// Neither when Drive has forgotten the session.
  Future<({drive.File? stored, int? next})> _progressOf(String session, int length) async {
    try {
      return await _put(session, 'bytes */$length', const []);
    } on _NotThere {
      return (stored: null, next: null);
    }
  }

  Future<({drive.File? stored, int? next})> _put(String session, String range, List<int> bytes) async {
    final answer = await _ask(
      () => http.Request('PUT', Uri.parse(session))
        ..headers['Content-Range'] = range
        ..bodyBytes = bytes,
      isTaken: (status) => const {200, 201, 308}.contains(status),
      onRefused: (status) => switch (status) {
        404 || 410 => const _NotThere(),
        409 => const _AlreadyThere(),
        _ => null,
      },
    );
    final body = await answer.stream.bytesToString();
    if (answer.statusCode != 308) {
      return (stored: drive.File.fromJson(jsonDecode(body) as Map<String, Object?>), next: null);
    }
    final last = answer.headers['range']?.split('-').last;
    return (stored: null, next: last == null ? 0 : int.parse(last) + 1);
  }

  Future<SyncObjectInfo> _sendParts(
    File file,
    String session, {
    required int from,
    required int length,
    required Future<void> Function()? onAlive,
  }) async {
    await onAlive?.call();
    final to = min(from + partLength, length);
    final part = await file.openRead(from, to).fold(BytesBuilder(copy: false), (all, chunk) => all..add(chunk));
    final ({drive.File? stored, int? next}) sent;
    try {
      sent = await _put(session, 'bytes $from-${to - 1}/$length', part.takeBytes());
    } on _NotThere {
      // Forgotten under way: the next run starts over.
      throw const SyncStoreFailedException();
    }
    if (sent.stored case final stored?) return _infoOf(stored);
    if (sent.next! <= from) throw const SyncOfflineException();
    return _sendParts(file, session, from: sent.next!, length: length, onAlive: onAlive);
  }

  @override
  Future<bool> getFile(String setId, String name, {required File into, Future<void> Function()? onAlive}) async {
    await onAlive?.call();
    final from = into.existsSync() ? into.lengthSync() : 0;
    final http.StreamedResponse answer;
    try {
      answer = await _ask(
        () => http.Request('GET', Uri.https(_host, '$_files/$name', {'alt': 'media'}))
          ..headers.addAll({if (from > 0) 'Range': 'bytes=$from-'}),
        isTaken: (status) => const {200, 206}.contains(status),
        onRefused: (status) => switch (status) {
          404 => const _NotThere(),
          416 => const _AlreadyThere(),
          _ => null,
        },
      );
    } on _NotThere {
      return false;
    } on _AlreadyThere {
      // There is nothing after what is here.
      return true;
    }
    final file = await into.open(mode: answer.statusCode == 206 ? FileMode.append : FileMode.write);
    try {
      await for (final chunk in answer.stream) {
        await file.writeFrom(chunk);
        await onAlive?.call();
      }
      return true;
    } on http.ClientException {
      throw const SyncOfflineException();
    } on TimeoutException {
      throw const SyncOfflineException();
    } finally {
      await file.close();
    }
  }

  /// A request the generated client has no way to make, with the same meaning
  /// of what can go wrong and the same patience.
  Future<http.StreamedResponse> _ask(
    http.BaseRequest Function() request, {
    required bool Function(int status) isTaken,
    Exception? Function(int? status)? onRefused,
  }) =>
      _call(
        (_) async {
          final answer = await (await _open()).send(request()..followRedirects = false);
          if (isTaken(answer.statusCode)) return answer;
          throw _refusal(answer.statusCode, await answer.stream.bytesToString());
        },
        onRefused: onRefused,
      );

  static _Refusal _refusal(int status, String body) => _Refusal(
        status,
        switch (_jsonOf(body)) {
          {'error': {'errors': final List<Object?> errors}} =>
            errors.whereType<Map<String, Object?>>().map((e) => e['reason']).whereType<String>().toSet(),
          _ => const {},
        },
      );

  static Object? _jsonOf(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<SyncObjectInfo> putNew(
    String setId, {
    required String name,
    required String tag,
    required Uint8List bytes,
  }) async {
    final stored = await _storedOnce(setId, name: name, tag: tag, bytes: bytes);
    final object = _objectOf(stored)?.object;
    return object ?? (throw const SyncStoreFailedException());
  }

  Future<drive.File> _storedOnce(
    String setId, {
    required String name,
    required String tag,
    required Uint8List bytes,
  }) async {
    try {
      return await _call(
        (api) => api.files.create(
          drive.File(
            id: name,
            name: 'sync/$setId/$name',
            parents: const [_folder],
            appProperties: {_setKey: setId, _tagKey: tag},
          ),
          uploadMedia: drive.Media(Stream.value(bytes), bytes.length),
          $fields: _fileFields,
        ),
        onRefused: (status) => status == 409 ? const _AlreadyThere() : null,
      );
    } on _AlreadyThere {
      // An earlier try arrived, and only its answer was lost.
      return _call((api) async => await api.files.get(name, $fields: _fileFields) as drive.File);
    }
  }

  @override
  Future<void> delete(String setId, String name) async {
    try {
      await _call(
        (api) => api.files.delete(name),
        onRefused: (status) => status == 404 ? const _NotThere() : null,
      );
    } on _NotThere {
      // Deleted already.
    }
  }

  /// Every answer of Drive carries its time. The request that asks for it
  /// also says whose Drive this is.
  @override
  Future<DateTime> serverTime() async {
    final client = await _open();
    await _askWho(client);
    return client.lastDate ?? (throw const SyncStoreFailedException());
  }

  /// Google's own id of the account in Drive: not the address, nor the name.
  /// The client stays with one account, so it is asked for once.
  @override
  Future<String> accountId() async {
    final client = await _open();
    return client.account ?? await _askWho(client);
  }

  Future<String> _askWho(_DatedClient client) async {
    final id = (await _call((api) => api.about.get($fields: 'user/permissionId'))).user?.permissionId;
    return client.account = id == null || id.isEmpty ? throw const SyncStoreFailedException() : id;
  }

  Future<List<({String setId, SyncObjectInfo object})>> _list(String query) async {
    final found = <({String setId, SyncObjectInfo object})>[];
    Future<void> read(String? token) async {
      final page = await _call(
        (api) => api.files.list(
          q: query,
          spaces: _folder,
          pageSize: _pageSize,
          pageToken: token,
          $fields: 'nextPageToken, files($_fileFields)',
        ),
      );
      found.addAll((page.files ?? const <drive.File>[]).map(_objectOf).nonNulls);
      if (page.nextPageToken case final next? when next.isNotEmpty) await read(next);
    }

    await read(null);
    return found;
  }

  static String _has(String key, String value) => "appProperties has { key='$key' and value='$value' }";

  /// Null for a file that is not sync's, such as the backup's.
  static ({String setId, SyncObjectInfo object})? _objectOf(drive.File? file) {
    final setId = file?.appProperties?[_setKey];
    final tag = file?.appProperties?[_tagKey];
    final id = file?.id;
    final createdAt = file?.createdTime;
    return setId == null || tag == null || id == null || createdAt == null
        ? null
        : (setId: setId, object: SyncObjectInfo(name: id, tag: tag, createdAt: createdAt.toUtc()));
  }

  Future<_DatedClient> _open() async {
    try {
      return await (_client ??= _connect());
    } on Object {
      _client = null;
      rethrow;
    }
  }

  Future<_DatedClient> _connect() async {
    final client = await _clientFactory();
    return client == null ? throw const SyncSignedOutException() : _DatedClient(client);
  }

  /// Runs [op] and turns what can go wrong into what sync knows. [onRefused]
  /// gives the meaning of an answer's status where a call has its own.
  Future<T> _call<T>(
    Future<T> Function(drive.DriveApi api) op, {
    Exception? Function(int? status)? onRefused,
    int attempt = 1,
  }) async {
    try {
      return await op(drive.DriveApi(await _open()));
    } on drive.DetailedApiRequestError catch (e) {
      _mayTryAgain(_Refusal.of(e), onRefused: onRefused, attempt: attempt);
    } on _Refusal catch (e) {
      _mayTryAgain(e, onRefused: onRefused, attempt: attempt);
    } on TimeoutException {
      throw const SyncOfflineException();
    } on http.ClientException {
      throw const SyncOfflineException();
    } on IOException catch (e) {
      if (isPhoneFull(e)) rethrow;
      throw const SyncOfflineException();
    }
    await _delay(_firstWait * (1 << (attempt - 1)) + Duration(milliseconds: _random.nextInt(1000)));
    return _call(op, onRefused: onRefused, attempt: attempt + 1);
  }

  /// Returns only when trying again may help.
  static void _mayTryAgain(_Refusal e, {required Exception? Function(int? status)? onRefused, required int attempt}) {
    final known = onRefused?.call(e.status);
    if (known != null) throw known;
    if (e.status == 401) throw const SyncSignedOutException();
    if (e.isStorageFull) throw const SyncStoreFullException();
    final isPassing = e.isRateLimited || (e.status ?? 0) >= 500;
    if (!isPassing || attempt >= _attempts) throw const SyncStoreFailedException();
  }
}

/// What Drive answered instead of doing what it was asked.
class _Refusal implements Exception {
  const _Refusal(this.status, this.reasons);

  _Refusal.of(drive.DetailedApiRequestError e) : this(e.status, e.errors.map((d) => d.reason).nonNulls.toSet());

  final int? status;
  final Set<String> reasons;

  bool get isStorageFull => isDriveFull(status, reasons);
  bool get isRateLimited => isDriveBusy(status, reasons);
}

class _NotThere implements Exception {
  const _NotThere();
}

class _AlreadyThere implements Exception {
  const _AlreadyThere();
}

/// Remembers the time the server gave with its last answer, and whose Drive
/// it is once that was asked.
class _DatedClient extends http.BaseClient {
  _DatedClient(this._inner);

  final http.Client _inner;
  DateTime? lastDate;
  String? account;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    if (response.headers['date'] case final date?) lastDate = _parsed(date) ?? lastDate;
    return response;
  }

  static DateTime? _parsed(String date) {
    try {
      return HttpDate.parse(date);
    } on Object {
      return null;
    }
  }

  @override
  void close() => _inner.close();
}
