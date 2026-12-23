import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('brand and flavor strings map with safe defaults', () {
    expect(FlavorConfig.brandFromString('balsm_pro'), AppBrand.balsm_pro);
    expect(FlavorConfig.brandFromString(null), AppBrand.balsm);
    expect(FlavorConfig.flavorFromString('prod'), Flavor.prod);
    expect(FlavorConfig.flavorFromString('stg'), Flavor.staging);
    expect(FlavorConfig.flavorFromString('staging'), Flavor.staging);
    expect(FlavorConfig.flavorFromString('anything'), Flavor.dev);
  });

  test('a build with no defines is the dev patient app on the local server', () {
    FlavorConfig.initFromEnvironment();
    expect(FlavorConfig.current.brand, AppBrand.balsm);
    expect(FlavorConfig.current.flavor, Flavor.dev);
    expect(FlavorConfig.current.isPro, isFalse);
    expect(FlavorConfig.currentOrNull, same(FlavorConfig.current));
    expect(FlavorConfig.current.defaultServer.apiBaseUrl, isNotEmpty);
    expect(FlavorConfig.current.sentryDsn, isNull);
  });

  test('only dev and staging can switch servers, and prod has no name suffix', () {
    FlavorConfig.init(brand: AppBrand.balsm_pro, flavor: Flavor.prod);
    expect(FlavorConfig.current.isPro, isTrue);
    expect(FlavorConfig.current.serverSwitchingEnabled, isFalse);
    expect(FlavorConfig.current.appNameSuffix, '');
    FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.staging);
    expect(FlavorConfig.current.serverSwitchingEnabled, isTrue);
    expect(FlavorConfig.current.appName, endsWith(' Staging'));
  });

  test('the ENVS define, as Flutter stringifies it, becomes the server list', () {
    final servers = FlavorConfig.parseServers(
      '[{name: Local, url: http://localhost:5000}, {url: https://b.example}, {name: none}, {name: blank, url: }]',
    );
    expect(servers.map((s) => ('$s', s.apiBaseUrl)), [
      ('Local', 'http://localhost:5000'),
      ('https://b.example', 'https://b.example'),
    ]);
    expect(FlavorConfig.parseServers('junk').single.label, 'Local');
  });

  test('envHost appends the suffix to the first label', () {
    expect(envHost('api'), 'api.balsm.health');
    expect(envHost('api', suffix: 'stg'), 'api-stg.balsm.health');
  });
}
