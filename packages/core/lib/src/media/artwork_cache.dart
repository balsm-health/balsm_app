import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// The on-disk cache for `MediaView` pictures (the pregnancy week artwork).
///
/// Why a manager of our own, not the package default (20 files, 7 days):
/// `precacheMedia` asks the CDN for every week's artwork at once so that no
/// single request reveals how far along the patient is. If the cache evicted
/// some files and kept others, the files fetched again later would hint at the
/// week. The limit is therefore far above the number of files (weeks 4–40 in
/// light and dark, with thumbnails: a few hundred at most, a few MB), so
/// nothing is evicted selectively; unused files go after [stalePeriod].
/// Freshness itself follows the CDN's `Cache-Control` (`max-age=86400`), so
/// replaced artwork shows within a day, and a stale copy is used offline.
///
/// This is public content, never patient data (see `Media`), so it is not
/// cleared on sign-out or account deletion. One trace remains on the device: the
/// cache index stores when each file was last used, so someone with access to
/// the unlocked phone's app files could see which week was opened last. Every
/// week is fetched, so the set of files says nothing; do not add per-week
/// logic here that would make the files differ.
class ArtworkCacheManager extends CacheManager {
  ArtworkCacheManager._()
      : super(
          Config(
            cacheKey,
            stalePeriod: stalePeriod,
            maxNrOfCacheObjects: maxObjects,
          ),
        );

  static const cacheKey = 'balsmMediaArtwork';
  static const stalePeriod = Duration(days: 30);
  static const maxObjects = 500;

  /// Created on first use, so tests that never load a default image never open it.
  static final ArtworkCacheManager instance = ArtworkCacheManager._();
}

/// [url] as a disk-cached image. [manager] is for tests; the app uses
/// [ArtworkCacheManager.instance].
ImageProvider cachedMediaImage(String url, {BaseCacheManager? manager}) =>
    CachedNetworkImageProvider(url, cacheManager: manager ?? ArtworkCacheManager.instance);
