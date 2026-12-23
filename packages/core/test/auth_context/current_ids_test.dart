import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('with nobody signed in there is no user, entity or profile', () async {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    expect(container.read(currentUserIdProvider), isNull);
    expect(container.read(currentEntityIdProvider), isNull);
    expect(container.read(currentProfileIdProvider), isNull);
    expect(await container.read(selfProfileIdProvider.future), isNull);
    final switcher = container.read(activeProfileSwitcherProvider);
    expect(await switcher.select(HealthProfileId.uuid()), isFalse);
    await switcher.selectSelf();
    switcher.refresh();
    expect(await container.read(activeProfileProvider.future), isNull);
  });
}
