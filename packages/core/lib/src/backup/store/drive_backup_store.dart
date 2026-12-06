import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import '../google_sign_in_gate.dart';
import 'backup_store.dart';

/// [BackupStore] in the user's private Google Drive `appDataFolder`. The path
/// is the Drive file name, verbatim.
class DriveBackupStore implements BackupStore {
  DriveBackupStore({required Future<http.Client?> Function() clientFactory}) : _clientFactory = clientFactory;

  final Future<http.Client?> Function() _clientFactory;

  static const _folder = 'appDataFolder';

  Future<drive.DriveApi> _api() async {
    final client = await _clientFactory();
    if (client == null) throw const BackupUnavailableException('No Google Drive session');
    return drive.DriveApi(client);
  }

  @override
  Future<void> put(String path, Uint8List bytes) async {
    final api = await _api();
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
      if (_isQuota(e)) throw const BackupStoreQuotaException();
      rethrow;
    }
  }

  @override
  Future<Uint8List?> get(String path) async {
    final api = await _api();
    final id = await _findId(api, path);
    if (id == null) return null;
    final media = await api.files.get(id, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
    final chunks = await media.stream.toList();
    return Uint8List.fromList(chunks.expand((c) => c).toList());
  }

  @override
  Future<Set<String>> list(String prefix) async => (await _listFiles(await _api(), prefix)).keys.toSet();

  @override
  Future<void> delete(String path) async {
    final api = await _api();
    final id = await _findId(api, path);
    if (id != null) await api.files.delete(id);
  }

  @override
  Future<void> deletePrefix(String prefix) async {
    final api = await _api();
    final files = await _listFiles(api, prefix);
    await Future.wait(files.values.map(api.files.delete));
  }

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
        q: "name contains '${_escape(prefix)}' and '$_folder' in parents",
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

  static bool _isQuota(drive.DetailedApiRequestError e) =>
      e.status == 403 && e.errors.any((x) => x.reason == 'storageQuotaExceeded');
}

/// Authorizes only the `drive.appdata` scope, independent of how the user
/// signed in to Balsm. Silent unless [interactive]; returns null when not
/// authorized (or the user cancels).
Future<http.Client?> driveAppDataClient({bool interactive = false}) async {
  const scopes = [drive.DriveApi.driveAppdataScope];
  try {
    await GoogleSignInGate.ensureInitialized();
    final authz = GoogleSignIn.instance.authorizationClient;
    var auth = await authz.authorizationForScopes(scopes);
    if (auth == null && interactive) {
      auth = await authz.authorizeScopes(scopes);
    }
    return auth == null ? null : _BearerClient(auth.accessToken);
  } on GoogleSignInException {
    return null;
  }
}

class _BearerClient extends http.BaseClient {
  _BearerClient(this._token);
  final String _token;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_token';
    return _inner.send(request);
  }
}
