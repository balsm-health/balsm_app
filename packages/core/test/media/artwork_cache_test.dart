import 'package:cached_network_image/cached_network_image.dart';
import 'package:core/src/media/artwork_cache.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeManager extends Fake implements BaseCacheManager {}

void main() {
  test('the default media image is disk-cached', () {
    expect(cachedMediaImage('https://cdn.example/a.jpg', manager: _FakeManager()), isA<CachedNetworkImageProvider>());
  });

  // MediaView builds a provider on every build, and _ShownWhenLoaded hides
  // the picture again when `old.image != widget.image`: providers for the same
  // url must be equal or every rebuild would flicker.
  test('providers for the same url are equal; other urls are not', () {
    final manager = _FakeManager();
    expect(
      cachedMediaImage('https://cdn.example/a.jpg', manager: manager),
      cachedMediaImage('https://cdn.example/a.jpg', manager: manager),
    );
    expect(
      cachedMediaImage('https://cdn.example/a.jpg', manager: manager),
      isNot(cachedMediaImage('https://cdn.example/b.jpg', manager: manager)),
    );
  });

  test('the shared manager keeps every artwork file, evicting none selectively', () {
    expect(ArtworkCacheManager.maxObjects, greaterThanOrEqualTo(300));
    expect(ArtworkCacheManager.stalePeriod, greaterThanOrEqualTo(const Duration(days: 1)));
  });
}
