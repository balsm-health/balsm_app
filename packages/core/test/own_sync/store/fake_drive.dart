import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef FakeFile = ({Map<String, Object?> meta, Uint8List content});

/// The part of Drive v3 that sync uses, as its discovery document describes
/// it: pre-generated ids, uploads, listings by private property in pages, and
/// a feed of changes that says of a removed file nothing but its id.
class FakeDrive {
  static const account = '00112233';

  DateTime now = DateTime.utc(2020, 6);
  final Map<String, FakeFile> files = {};
  final List<String> _feed = [];
  final List<http.Request> requests = [];

  /// Listed, but not readable just now.
  final Set<String> unreadable = {};

  /// Answers given instead of the real ones, in order, to requests that
  /// [failOn] picks.
  final List<http.Response> failures = [];
  bool Function(http.Request request) failOn = (_) => true;

  /// The upload arrives, and its answer is lost.
  bool losesUploadAnswer = false;

  /// Uploads in parts that were begun, by the end of their address.
  final Map<String, ({Map<String, Object?> meta, List<int> content})> sessions = {};

  /// How much of a part arrives before the connection breaks.
  int? breaksAfter;

  /// Bytes of parts that arrived, each time they did.
  int partBytes = 0;
  int pageSize = 1000;
  int _ids = 0;
  int clients = 0;
  int closed = 0;

  http.Client client() {
    clients++;
    return _Closing(MockClient(_handle), () => closed++);
  }

  /// A file that is not sync's, such as the backup's.
  void addOther(String id) => _store(
        id,
        {
          'name': 'backup/x',
          'parents': const ['appDataFolder'],
        },
        Uint8List(1),
      );

  void trash(String id) {
    files[id] = (meta: {...files[id]!.meta, 'trashed': true}, content: files[id]!.content);
    _feed.add(id);
  }

  void _store(String id, Map<String, Object?> meta, Uint8List content) {
    files[id] = (meta: {...meta, 'id': id, 'trashed': false, 'createdTime': now.toIso8601String()}, content: content);
    _feed.add(id);
  }

  Future<http.Response> _handle(http.Request r) async {
    requests.add(r);
    if (failures.isNotEmpty && failOn(r)) return failures.removeAt(0);
    final path = r.url.path;
    final query = r.url.queryParameters;
    final id = path.split('/').last;
    return switch ((r.method, path)) {
      ('POST', '/upload/drive/v3/files') when query['uploadType'] == 'resumable' => _begin(r),
      ('POST', '/upload/drive/v3/files') => _upload(r),
      ('PUT', _) => _part(r, id),
      ('DELETE', _) => _delete(id),
      (_, '/drive/v3/about') => _json({
          'user': {'permissionId': account},
        }),
      (_, '/drive/v3/files/generateIds') =>
        _json({'ids': List.generate(int.parse(query['count']!), (_) => 'drive-id-${_ids++}')}),
      (_, '/drive/v3/files') => _list(query),
      (_, '/drive/v3/changes/startPageToken') => _json({'startPageToken': '${_feed.length}'}),
      (_, '/drive/v3/changes') => _changes(query),
      _ when files[id] == null || (query['alt'] == 'media' && unreadable.contains(id)) => driveError(404, 'notFound'),
      _ when query['alt'] == 'media' => _content(files[id]!.content, r.headers['range'] ?? r.headers['Range']),
      _ => _json(files[id]!.meta),
    };
  }

  http.Response _begin(http.Request r) {
    final meta = jsonDecode(r.body) as Map<String, Object?>;
    if (files.containsKey(meta['id'])) return driveError(409, 'fileIdInUse');
    final session = 'session-${sessions.length}';
    sessions[session] = (meta: meta, content: []);
    return http.Response(
      '',
      200,
      headers: {..._date, 'location': 'https://www.googleapis.com/upload/drive/v3/files/$session'},
    );
  }

  /// A part, or a question how far the upload is (`bytes */total`).
  http.Response _part(http.Request r, String session) {
    final upload = sessions[session];
    if (upload == null) return driveError(404, 'notFound');
    final id = upload.meta['id']! as String;
    if (files.containsKey(id)) return _json(files[id]!.meta);
    final range = RegExp(r'bytes (\d+|\*)(?:-\d+)?/(\d+)').firstMatch(r.headers['content-range'] ?? '')!;
    if (range.group(1) != '*' && range.group(1) != '${upload.content.length}') return driveError(400, 'badRange');
    final arrives = r.bodyBytes.take(breaksAfter ?? r.bodyBytes.length);
    upload.content.addAll(arrives);
    partBytes += arrives.length;
    if (arrives.length < r.bodyBytes.length) throw http.ClientException('connection lost');
    if (upload.content.length < int.parse(range.group(2)!)) {
      return http.Response(
        '',
        308,
        headers: {..._date, if (upload.content.isNotEmpty) 'range': 'bytes=0-${upload.content.length - 1}'},
      );
    }
    _store(id, upload.meta, Uint8List.fromList(upload.content));
    if (losesUploadAnswer) throw http.ClientException('connection lost');
    return _json(files[id]!.meta);
  }

  http.Response _content(Uint8List content, String? range) {
    final from = int.parse(RegExp(r'\d+').firstMatch(range ?? '0')!.group(0)!);
    if (range != null && from >= content.length) return http.Response('', 416, headers: _date);
    return http.Response.bytes(
      content.sublist(from),
      range == null ? 200 : 206,
      headers: {..._date, 'content-type': 'application/octet-stream'},
    );
  }

  http.Response _upload(http.Request r) {
    final parts = r.body.split('\r\n\r\n');
    final meta = jsonDecode(parts[1].split('\r\n--').first) as Map<String, Object?>;
    final id = meta['id']! as String;
    if (files.containsKey(id)) return driveError(409, 'fileIdInUse');
    _store(id, meta, base64Decode(parts[2].split('\r\n--').first));
    if (losesUploadAnswer) throw http.ClientException('connection lost');
    return _json(files[id]!.meta);
  }

  http.Response _delete(String id) {
    if (files.remove(id) == null) return driveError(404, 'notFound');
    _feed.add(id);
    return http.Response('', 204, headers: _date);
  }

  http.Response _list(Map<String, String> query) {
    final wanted = RegExp("key='([^']*)' and value='([^']*)'").firstMatch(query['q']!)!;
    final hits = files.values
        .map((f) => f.meta)
        .where((m) => (m['appProperties'] as Map<String, Object?>?)?[wanted.group(1)] == wanted.group(2))
        .where((m) => m['trashed'] == false)
        .toList();
    final from = int.parse(query['pageToken'] ?? '0');
    return _json({
      'files': hits.skip(from).take(pageSize).toList(),
      if (from + pageSize < hits.length) 'nextPageToken': '${from + pageSize}',
    });
  }

  http.Response _changes(Map<String, String> query) {
    final from = int.tryParse(query['pageToken']!);
    if (from == null || from > _feed.length) return driveError(400, 'invalid');
    final more = from + pageSize < _feed.length;
    return _json({
      'changes': _feed
          .skip(from)
          .take(pageSize)
          .map(
            (id) => {'fileId': id, 'removed': !files.containsKey(id), if (files[id] != null) 'file': files[id]!.meta},
          )
          .toList(),
      if (more) 'nextPageToken': '${from + pageSize}' else 'newStartPageToken': '${_feed.length}',
    });
  }

  Map<String, String> get _date => {
        // RFC 7231, as every answer of Google carries it.
        'date': 'Mon, 01 Jun 2020 '
            '${[now.hour, now.minute, now.second].map((n) => '$n'.padLeft(2, '0')).join(':')} GMT',
      };

  http.Response _json(Map<String, Object?> body) =>
      http.Response(jsonEncode(body), 200, headers: {..._date, 'content-type': 'application/json'});
}

http.Response driveError(int status, String reason) => http.Response(
      jsonEncode({
        'error': {
          'code': status,
          'message': reason,
          'errors': [
            {'reason': reason, 'message': reason},
          ],
        },
      }),
      status,
      headers: {'content-type': 'application/json'},
    );

class _Closing extends http.BaseClient {
  _Closing(this._inner, this._onClose);
  final http.Client _inner;
  final void Function() _onClose;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _inner.send(request);

  @override
  void close() => _onClose();
}
