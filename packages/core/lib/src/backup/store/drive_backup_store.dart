import 'dart:async';
import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import '../google_sign_in_gate.dart';
import '../storage_usage.dart';
import 'backup_store.dart';
import 'drive_errors.dart';

/// [BackupStore] in the user's private Google Drive `appDataFolder`. The path
/// is the Drive file name, verbatim.
///
/// One HTTP client per store, opened on first use and released by [close]
/// once the calls in flight are done. Deletes (the erasure path) run at most
/// [_deleteConcurrency] at a time and retry Drive's rate limiting (429, or
/// 403 `rateLimitExceeded` / `userRateLimitExceeded`) with exponential
/// backoff.
class DriveBackupStore implements BackupStore {
  DriveBackupStore({
    required Future<http.Client?> Function() clientFactory,
    Future<void> Function(Duration)? delay,
  })  : _clientFactory = clientFactory,
        _delay = delay ?? Future<void>.delayed;

  final Future<http.Client?> Function() _clientFactory;
  final Future<void> Function(Duration) _delay;

  static const _folder = 'appDataFolder';
  static const _deleteConcurrency = 8;
  static const _deleteAttempts = 6;
  static const _firstBackoff = Duration(seconds: 1);

  Future<_Lease>? _lease;

  /// Runs [op] against this store's client, opening it if needed. Throws
  /// [BackupUnavailableException] when there is no Google Drive session.
  Future<T> _withApi<T>(Future<T> Function(drive.DriveApi api) op) async {
    final lease = await (_lease ??= _open());
    // Released by close() while this call waited for it: use a fresh one.
    if (lease.closing) return _withApi(op);
    lease.active++;
    try {
      return await op(lease.api);
    } finally {
      lease.release();
    }
  }

  Future<_Lease> _open() async {
    try {
      final client = await _clientFactory();
      if (client == null) throw const BackupUnavailableException('No Google Drive session');
      return _Lease(client);
    } on Object {
      _lease = null;
      rethrow;
    }
  }

  @override
  Future<void> close() async {
    final pending = _lease;
    _lease = null;
    if (pending == null) return;
    try {
      (await pending).close();
    } on Object {
      // It never opened: nothing to release.
    }
  }

  @override
  Future<void> put(String path, Uint8List bytes) => _withApi((api) => _put(api, path, bytes));

  Future<void> _put(drive.DriveApi api, String path, Uint8List bytes) async {
    try {
      final media = drive.Media(Stream.value(bytes), bytes.length);
      final existing = await _findId(api, path);
      if (existing != null) {
        await api.files.update(drive.File(), existing, uploadMedia: media);
      } else {
        await api.files.create(
          drive.File()
            ..name = path
            ..parents = [_folder],
          uploadMedia: media,
        );
      }
    } on drive.DetailedApiRequestError catch (e) {
      if (e.isStorageFull) throw const BackupStoreQuotaException();
      rethrow;
    }
  }

  @override
  Future<Uint8List?> get(String path) => _withApi((api) async {
        final id = await _findId(api, path);
        if (id == null) return null;
        final media = await api.files.get(id, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
        final bytes = BytesBuilder(copy: false);
        await media.stream.forEach(bytes.add);
        return bytes.takeBytes();
      });

  @override
  Future<Set<String>> list(String prefix) => _withApi((api) async => (await _listFiles(api, prefix)).keys.toSet());

  @override
  Future<void> delete(String path) => _withApi((api) async {
        final id = await _findId(api, path);
        if (id != null) await _deleteId(api, id);
      });

  @override
  Future<void> deletePrefix(String prefix) => _withApi((api) async {
        final ids = (await _listFiles(api, prefix)).values.iterator;
        var failed = false;
        // Workers share one iterator, so at most _deleteConcurrency deletes
        // are in flight; after a failure no worker picks another file.
        Future<void> worker() async {
          if (failed || !ids.moveNext()) return;
          try {
            await _deleteId(api, ids.current);
          } on Object {
            failed = true;
            rethrow;
          }
          return worker();
        }

        await Future.wait(List.generate(_deleteConcurrency, (_) => worker()));
      });

  /// Deletes file [id], retrying rate limiting with exponential backoff. A
  /// file that is already gone counts as deleted.
  Future<void> _deleteId(drive.DriveApi api, String id, [int attempt = 1]) async {
    try {
      await api.files.delete(id);
    } on drive.DetailedApiRequestError catch (e) {
      if (e.status == 404) return;
      if (!e.isRateLimited || attempt >= _deleteAttempts) rethrow;
      await _delay(_firstBackoff * (1 << (attempt - 1)));
      return _deleteId(api, id, attempt + 1);
    }
  }

  /// The Google account's storage (shared by Drive, Photos and Gmail); null
  /// when Drive does not report it. A missing `limit` means unlimited.
  Future<CloudQuota?> quota() => _withApi((api) async {
        final about = await api.about.get($fields: 'storageQuota');
        final q = about.storageQuota;
        final used = int.tryParse(q?.usage ?? '');
        if (used == null) return null;
        return CloudQuota(usedBytes: used, limitBytes: int.tryParse(q?.limit ?? ''));
      });

  /// The email address of the Google account the backup is in, as Drive itself
  /// says; the permission for the app's own folder covers it.
  Future<String?> accountEmail() =>
      _withApi((api) async => (await api.about.get($fields: 'user(emailAddress)')).user?.emailAddress);

  Future<String?> _findId(drive.DriveApi api, String path) async {
    final list = await api.files.list(
      q: "name = '${_escape(path)}' and '$_folder' in parents",
      spaces: _folder,
      $fields: 'files(id)',
    );
    return list.files?.firstOrNull?.id;
  }

  /// name -> id for every file whose name starts with [prefix].
  Future<Map<String, String>> _listFiles(drive.DriveApi api, String prefix) async {
    final found = <String, String>{};
    String? pageToken;
    do {
      final page = await api.files.list(
        // No name filter: Drive's `name contains` matches word prefixes, not
        // substrings, so filter by prefix client-side instead.
        q: "'$_folder' in parents and trashed = false",
        spaces: _folder,
        pageSize: 1000,
        pageToken: pageToken,
        $fields: 'nextPageToken, files(id, name)',
      );
      found.addEntries(
        (page.files ?? const <drive.File>[])
            .where((f) => f.id != null && (f.name ?? '').startsWith(prefix))
            .map((f) => MapEntry(f.name!, f.id!)),
      );
      pageToken = page.nextPageToken;
    } while (pageToken != null && pageToken.isNotEmpty);
    return found;
  }

  static String _escape(String s) => s.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
}

/// The store's client and how many calls are using it; closed once released
/// by [close] and no call is left.
class _Lease {
  _Lease(this._client) : api = drive.DriveApi(_client);

  final http.Client _client;
  final drive.DriveApi api;
  int active = 0;
  bool _closing = false;
  bool _closed = false;

  bool get closing => _closing;

  void release() {
    active--;
    _closeIfIdle();
  }

  void close() {
    _closing = true;
    _closeIfIdle();
  }

  void _closeIfIdle() {
    if (!_closing || active > 0 || _closed) return;
    _closed = true;
    _client.close();
  }
}

/// Authorizes only the `drive.appdata` scope, independent of how the user
/// signed in to Balsm. Silent unless [interactive]; returns null when not
/// authorized (or the user cancels).
Future<http.Client?> driveAppDataClient({bool interactive = false}) async {
  const scopes = [drive.DriveApi.driveAppdataScope];
  try {
    await GoogleSignInGate.ensureInitialized();
    final authz = GoogleSignIn.instance.authorizationClient;
    final token = await resolveDriveAppDataToken(
      interactive: interactive,
      silent: () async => (await authz.authorizationForScopes(scopes))?.accessToken,
      signIn: () => GoogleSignIn.instance.authenticate(scopeHint: scopes),
      authorize: () async => (await authz.authorizeScopes(scopes)).accessToken,
    );
    return token == null ? null : _BearerClient(token);
  } on GoogleSignInException {
    return null;
  }
}

/// Like [driveAppDataClient], after the patient has chosen the Google account
/// again: the one in use is not the one that has their data.
Future<http.Client?> driveAppDataClientOfChosenAccount() async {
  const scopes = [drive.DriveApi.driveAppdataScope];
  try {
    await GoogleSignInGate.ensureInitialized();
    final account = await GoogleSignIn.instance.authenticate(scopeHint: scopes);
    return _BearerClient((await account.authorizationClient.authorizeScopes(scopes)).accessToken);
  } on GoogleSignInException {
    return null;
  }
}

/// Decision logic of [driveAppDataClient], with the platform calls injected.
/// Silent first; only when [interactive] does it sign in (iOS ties scope
/// authorization to a signed-in user, so the account picker must come first)
/// and then request the scope.
Future<String?> resolveDriveAppDataToken({
  required bool interactive,
  required Future<String?> Function() silent,
  required Future<void> Function() signIn,
  required Future<String?> Function() authorize,
}) async {
  final existing = await silent();
  if (existing != null || !interactive) return existing;
  await signIn();
  return authorize();
}

class _BearerClient extends http.BaseClient {
  _BearerClient(this._token);
  final String _token;
  final http.Client _inner = IdleTimeoutClient(http.Client());

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_token';
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

/// Ends a request that stops making progress: no request bytes taken, no
/// response, or no response bytes for [idle] throws [TimeoutException]
/// (a network failure: the backup is owed and retried). Without it a Drive
/// call whose connection stalls never completes, and the backup stays
/// "Backing up…" holding its lock. A slow transfer that keeps moving is
/// never cut off, however long it takes.
class IdleTimeoutClient extends http.BaseClient {
  IdleTimeoutClient(this._inner, {this.idle = const Duration(seconds: 60)});

  final http.Client _inner;
  final Duration idle;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    var last = DateTime.now();
    final out = http.StreamedRequest(request.method, request.url)
      ..headers.addAll(request.headers)
      ..contentLength = request.contentLength
      ..followRedirects = request.followRedirects
      ..maxRedirects = request.maxRedirects
      ..persistentConnection = request.persistentConnection;
    request.finalize().listen(
          (chunk) {
            last = DateTime.now();
            out.sink.add(chunk);
          },
          onError: out.sink.addError,
          onDone: () {
            last = DateTime.now();
            unawaited(out.sink.close());
          },
        );
    final stalled = Completer<http.StreamedResponse>();
    final watchdog = Timer.periodic(idle ~/ 4, (_) {
      if (DateTime.now().difference(last) >= idle && !stalled.isCompleted) {
        stalled.completeError(TimeoutException('no progress', idle));
      }
    });
    try {
      final response = await Future.any([_inner.send(out), stalled.future]);
      return http.StreamedResponse(
        response.stream.timeout(
          idle,
          onTimeout: (sink) => sink
            ..addError(TimeoutException('no progress', idle))
            ..close(),
        ),
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } finally {
      watchdog.cancel();
    }
  }

  @override
  void close() => _inner.close();
}
