import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body);

  /// Null is a connection failure.
  String? body;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? __) async =>
      ResponseBody.fromString(body!, 200);

  @override
  void close({bool force = false}) {}
}

const _manifest = '{"versions":{"2.0.0":{"force":true,"platforms":["ios","android","macos"]}}}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppUpdatePrefs prefs;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = AppUpdatePrefs(await SharedPrefsKVDataSource.create());
    adapter = _Adapter(_manifest);
    dio = Dio(BaseOptions(responseType: ResponseType.plain))..httpClientAdapter = adapter;
    PackageInfo.setMockInitialValues(
      appName: 'a',
      packageName: 'p',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  AppUpdateChecker checker() =>
      AppUpdateChecker(prefs: prefs, brand: AppBrand.balsm, dio: dio, url: 'https://x.test/v');

  test('a forced update is remembered, so it holds offline and against a captive portal', () async {
    expect((await checker().cached(lang: 'en')).status, UpdateStatus.none);
    expect((await checker().check(lang: 'en')).status, UpdateStatus.required);
    expect(await prefs.manifest(), _manifest);

    adapter.body = '<html>portal</html>';
    expect((await checker().check(lang: 'en')).status, UpdateStatus.required);
    adapter.body = null;
    expect((await checker().check(lang: 'en')).status, UpdateStatus.required);
    expect((await checker().cached(lang: 'en')).status, UpdateStatus.required);
    expect(await prefs.manifest(), _manifest);
  });

  test('a skipped version is remembered', () async {
    await prefs.setSkipped('2.0.0');
    expect(await prefs.skipped(), '2.0.0');
  });

  test('the default checker reads the brand manifest URL', () {
    expect(AppUpdateChecker(prefs: prefs, brand: AppBrand.balsm), isNotNull);
    expect(appVersionUrl(AppBrand.balsm), endsWith('/version/balsm.json'));
    expect(updatePlatformKey(), isNotNull);
  });

  test('a maintenance notice is read from the manifest, and any failure is no answer', () async {
    final source = ManifestMaintenanceSource(url: 'https://x.test/v', dio: dio);
    expect((await source.read())!.mode, 'off');
    adapter.body = null;
    expect(await source.read(), isNull);
    expect(ManifestMaintenanceSource(url: 'https://x.test/v'), isNotNull);
    expect(MaintenanceNotice(mode: 'x'.substring(0)).message, isNull);
  });
}
