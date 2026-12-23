// Constructed without const, so that the constructors run.
// ignore_for_file: prefer_const_constructors
import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => LocalizationUtil.setLocale(Locale('en')));

  test('switching to a deferred locale after build shows the fallback, then the bundle', () async {
    final gate = Completer<void>();
    final provider = LocalizationUtil.getProvider(
      LocalizedStrings.defaultLangs(
        en: LocaleFactory.sync(() => 'en'),
        ar: LocaleFactory.deferred(() => gate.future, () => 'ar'),
      ),
    );
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    container.listen(provider, (_, __) {});
    expect(container.read(provider), 'en');
    LocalizationUtil.setLocale(Locale('ar'));
    expect(container.read(provider), 'en');
    gate.complete();
    await pumpEventQueue();
    expect(container.read(provider), 'ar');
  });

  test('a lookup through a leaf falls back to the key', () async {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    final catalog = container.read(translationCatalogProvider);
    await catalog.load(['en']);
    expect(catalog.translate('common.continue.deeper.still'), 'common.continue.deeper.still');
    expect(catalog.hasTranslation('common.continue.deeper.still', 'en'), isFalse);
  });

  test('the country registry lists its launch countries and names their authority', () {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    final registry = container.read(countryRegistryProvider);
    expect(registry.all.map((c) => c.isoCode), ['EG', 'SA', 'AE']);
    expect(registry.lookup('eg')!.defaultTimezone, 'Africa/Cairo');
    expect(registry.supervisoryAuthority('ae'), 'UAE Data Office');
    expect(registry.supervisoryAuthority('XX'), 'Local Data Protection Authority');
    final meta = CountryMeta(
      isoCode: 'X'.substring(0),
      defaultTimezone: 'UTC',
      firstClassTags: [],
      supervisoryAuthority: 'a',
    );
    expect(meta.gregorianOnly, isTrue);
  });
}
