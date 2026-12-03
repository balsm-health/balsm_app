import 'package:flutter_test/flutter_test.dart';

import '../../tool/output_layout.dart';

String path(String key, String platform, String? ext, {String flavor = 'prod'}) =>
    collectedPath(brand: 'balsm', version: '1.2.3+4', flavor: flavor, artifactKey: key, platform: platform, ext: ext);

void main() {
  test('apk and aab share the version folder and differ by extension', () {
    expect(path('apk', 'android', 'apk'), 'balsm/1.2.3+4/balsm-v1.2.3+4-prod.apk');
    expect(path('aab', 'android', 'aab'), 'balsm/1.2.3+4/balsm-v1.2.3+4-prod.aab');
  });

  test('ad-hoc ipa takes the bare name; the other ipa kinds get a suffix', () {
    expect(path('ipa', 'ios', 'ipa', flavor: 'dev'), 'balsm/1.2.3+4/balsm-v1.2.3+4-dev.ipa');
    expect(path('ipa-appstore', 'ios', 'ipa'), 'balsm/1.2.3+4/balsm-v1.2.3+4-prod-appstore.ipa');
    expect(path('ipa-archive', 'ios', 'ipa', flavor: 'staging'), 'balsm/1.2.3+4/balsm-v1.2.3+4-staging-archive.ipa');
  });

  test('directory artifacts append the platform; a macOS .app does not', () {
    expect(path('web', 'web', null), 'balsm/1.2.3+4/balsm-v1.2.3+4-prod-web');
    expect(path('windows', 'windows', null), 'balsm/1.2.3+4/balsm-v1.2.3+4-prod-windows');
    expect(path('macos', 'macos', 'app', flavor: 'dev'), 'balsm/1.2.3+4/balsm-v1.2.3+4-dev.app');
  });

  test('symbols live in a symbols/ folder inside the version folder', () {
    expect(
      collectedSymbolsPath(brand: 'balsm', version: '1.2.3+4', flavor: 'prod', platform: 'android'),
      'balsm/1.2.3+4/symbols/balsm-v1.2.3+4-prod-android',
    );
  });

  group('resolveVersion', () {
    test('falls back to the pubspec version', () {
      expect(resolveVersion(['--release'], '0.8.0+1'), '0.8.0+1');
    });
    test('build number override keeps the pubspec name', () {
      expect(resolveVersion(['--build-number=263371530'], '0.8.0+1'), '0.8.0+263371530');
    });
    test('build name override keeps the pubspec number', () {
      expect(resolveVersion(['--build-name=1.0.0'], '0.8.0+7'), '1.0.0+7');
    });
    test('both overrides, in space-separated form too', () {
      expect(resolveVersion(['--build-name', '2.0.0', '--build-number=5'], '0.8.0+1'), '2.0.0+5');
    });
    test('pubspec without a build number', () {
      expect(resolveVersion([], '0.8.0'), '0.8.0');
      expect(resolveVersion(['--build-number=9'], '0.8.0'), '0.8.0+9');
    });
  });
}
