import 'dart:async';

import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../i18n/strings.i69n.dart' show CareStrings;
import 'infrastructure/api_care_directory_data_source.dart';
import 'infrastructure/caching_care_directory_repository.dart';
import 'infrastructure/drift_care_directory_data_source.dart';
import 'ports/care_directory_data_source.dart';
import 'ports/care_directory_repository.dart';

/// A bilingual label carried by directory data (names/addresses come from the
/// care-directory API, not the i69n bundle). Resolve with [pick].
typedef L10nText = ({String en, String ar});

/// Resolves a bilingual label, falling back to the other language when the
/// requested one is absent.
///
/// Directory data carries ONE name per place — Overture has no bilingual pair —
/// so an Arabic-only pharmacy must still render in the English UI under its real
/// name. Showing the name we have beats showing a blank row.
String pick(L10nText t, {required bool ar}) {
  final want = ar ? t.ar : t.en;
  if (want.isNotEmpty) return want;
  return ar ? t.en : t.ar;
}

/// Where the map card's Directions button sends the patient: Google Maps'
/// documented `api=1` directions URL, routed to the facility's own coordinates.
///
/// Coordinates, not the name. Directory data carries ONE name per place (see
/// [pick]) — `name.en` is empty for every entry the directory knows only in
/// Arabic, which is most of them — so a URL built from `name.en` searched for
/// an empty string and Maps opened on nothing. [CareEntity.position] is always
/// a real lat/lng and needs no language.
///
/// `/dir/` rather than `/search/`: the button says Directions, and this is the
/// endpoint that actually plots a route rather than just finding the place.
String careDirectionsUrl(CareEntity e) =>
    'https://www.google.com/maps/dir/?api=1&destination=${e.position.latitude},${e.position.longitude}';

/// Kind of nearby health place. Icon/colour/label are presentation config that
/// mirrors the design's `ENTITY_TYPES`. [wire] is the API `type` value.
enum CareEntityType {
  hospital('hospital', LucideIcons.building2, AppColors.danger, AppColors.dangerBackground),
  clinic('clinic', LucideIcons.stethoscope, AppColors.hueBlue, AppColors.hueBlue50),
  // Mint is the one brand hue no other care type claims, and the 600 shade
  // (not the base #55D77F) because the pin puts a white glyph on this colour
  // when selected — the design system itself sets dark text on base mint.
  // Icon: the DS iconography card is Lucide at stroke 1.75 and has no tooth
  // glyph, nor does lucide_icons 0.257.0; `smile` is the documented stand-in.
  dentist('dentist', LucideIcons.smile, AppColors.hueMint600, AppColors.hueMint50),
  pharmacy('pharmacy', LucideIcons.pill, AppColors.hueEmerald, AppColors.hueEmerald50),
  lab('lab', LucideIcons.flaskConical, AppColors.hueViolet, AppColors.hueViolet50),
  scan('scan', LucideIcons.scanLine, AppColors.hueAqua, AppColors.hueAqua50),
  store('store', LucideIcons.shoppingBag, AppColors.expiring, AppColors.expiringBackground);

  const CareEntityType(this.wire, this.icon, this.color, this.bg);

  final String wire;
  final IconData icon;
  final Color color;
  final Color bg;

  /// The plural label of this kind in the active language (`care.type_*`).
  String label(CareStrings c) => switch (this) {
        CareEntityType.hospital => c.type_hospital,
        CareEntityType.clinic => c.type_clinic,
        CareEntityType.dentist => c.type_dentist,
        CareEntityType.pharmacy => c.type_pharmacy,
        CareEntityType.lab => c.type_lab,
        CareEntityType.scan => c.type_scan,
        CareEntityType.store => c.type_store,
      };

  /// [label] as a screen reader says it: the visible label may be shortened
  /// ("Med. stores"), and an abbreviation is read letter by letter.
  String spokenLabel(CareStrings c) => switch (this) {
        CareEntityType.store => c.type_store_a11y,
        _ => label(c),
      };

  /// Maps the API `type` string to a type; unknown values fall back to clinic.
  static CareEntityType fromWire(String value) =>
      values.firstWhere((t) => t.wire == value, orElse: () => CareEntityType.clinic);
}

/// A nearby health place shown on the care map. Backed by the care-directory
/// API; [position] is a real lat/lng.
class CareEntity {
  const CareEntity({
    required this.id,
    required this.type,
    required this.position,
    required this.name,
    required this.addr,
    required this.hours,
    required this.distance,
    required this.rating,
    required this.phone,
  });

  factory CareEntity.fromResponse(CareEntityResponse r) => CareEntity(
        id: r.id,
        type: CareEntityType.fromWire(r.type),
        position: LatLng(r.lat, r.lng),
        name: (en: r.nameEn ?? '', ar: r.nameAr ?? ''),
        addr: (en: r.addressEn ?? '', ar: r.addressAr ?? ''),
        hours: r.hours ?? '',
        distance: r.distanceKm == null ? '' : '${r.distanceKm!.toStringAsFixed(1)} km',
        rating: switch (r.rating) { final rating? => rating.toStringAsFixed(1), _ => '' },
        phone: r.phone ?? '',
      );

  factory CareEntity.fromJson(Map<String, dynamic> j) => CareEntity(
        id: j['id'] as String,
        type: CareEntityType.fromWire(j['type'] as String),
        position: LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble()),
        name: (en: j['name_en'] as String? ?? '', ar: j['name_ar'] as String? ?? ''),
        addr: (en: j['addr_en'] as String? ?? '', ar: j['addr_ar'] as String? ?? ''),
        hours: j['hours'] as String? ?? '',
        distance: j['distance'] as String? ?? '',
        rating: j['rating'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
      );

  final String id;
  final CareEntityType type;
  final LatLng position;
  final L10nText name;
  final L10nText addr;
  final String hours;

  /// Human-readable distance (e.g. "0.8 km"); empty when the server omitted it.
  final String distance;

  /// Rating out of 5 (e.g. "4.2"); empty when unrated.
  final String rating;
  final String phone;

  /// Round-trip for the retained-results cache. Every field the UI reads is
  /// carried; a field omitted here would come back empty after a relaunch,
  /// which is worse than not retaining at all.
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.wire,
        'lat': position.latitude,
        'lng': position.longitude,
        'name_en': name.en,
        'name_ar': name.ar,
        'addr_en': addr.en,
        'addr_ar': addr.ar,
        'hours': hours,
        'distance': distance,
        'rating': rating,
        'phone': phone,
      };
}

/// A map pin: a place reduced to what a dot on the map needs.
///
/// The directory is far too dense to ship whole rows for a whole viewport —
/// ~99 bytes a pin against ~340 a row — so the map plots these and fetches the
/// full [CareEntity] only when one is tapped.
class CarePin {
  const CarePin({required this.id, required this.type, required this.position});

  factory CarePin.fromResponse(CarePinResponse r) => CarePin(
        id: r.id,
        type: CareEntityType.fromWire(r.type),
        position: LatLng(r.lat, r.lng),
      );

  /// A pin for an already-loaded place, so the list and the map agree without a
  /// second fetch.
  factory CarePin.of(CareEntity e) => CarePin(id: e.id, type: e.type, position: e.position);

  factory CarePin.fromJson(Map<String, dynamic> j) => CarePin(
        id: j['id'] as String,
        type: CareEntityType.fromWire(j['type'] as String),
        position: LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble()),
      );

  final String id;
  final CareEntityType type;
  final LatLng position;

  /// Round-trip for the retained-pins cache.
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.wire,
        'lat': position.latitude,
        'lng': position.longitude,
      };
}

/// The area the directory covers.
///
/// The map is constrained to this rather than left free to roam: the directory
/// holds Egyptian places only, so panning beyond it can only ever produce an
/// empty map. A user in Dubai or London would otherwise see a Cairo-looking
/// basemap with no pins and nothing explaining why.
///
/// It is a RECTANGLE, not the border. Egypt's land boundary is not axis-aligned,
/// so any box that covers Rafah in the north-east and Halayib in the south-east
/// necessarily also covers Gaza, part of southern Israel and a sliver of
/// north-west Saudi. That is acceptable for the purpose — the point is to keep a
/// user from wandering to another continent and finding nothing, not to assert a
/// border. The north edge sits at Egypt's northernmost land rather than being
/// rounded up, which keeps Jerusalem and Amman out for free.
final LatLngBounds kCareCoverage = LatLngBounds(
  const LatLng(21.5, 24.5), // south-west, below Halayib
  const LatLng(31.72, 37), // north-east: Egypt's northern coast, past Halayib
);

/// Home market fallback center (Cairo) when the device location is unavailable
/// or permission is denied — the directory still returns nearby-to-Cairo data.
const kCareFallbackCenter = LatLng(30.0444, 31.2357);

/// Why the device position is missing.
enum DeviceLocationIssue {
  /// Location is switched off for the whole phone.
  serviceOff,

  /// Balsm was refused; asking again may still show the prompt.
  denied,

  /// Refused for good — only the system settings can change it.
  deniedForever,

  /// Permitted, but no fix came back in time.
  unavailable,
}

/// Where the device is, or why that is unknown. Exactly one is set.
typedef DeviceLocation = ({LatLng? position, DeviceLocationIssue? issue});

/// Whether looking the position up may raise the system's location prompt.
///
/// Off until the patient opens Nearby, which is where the location is for.
/// Home also counts the places around, and a prompt there came out of nowhere,
/// on top of whatever a new account was being asked first.
class LocationPromptNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Nearby was opened. True the first time in this run of the app.
  bool allow() {
    if (state) return false;
    return state = true;
  }
}

final NotifierProvider<LocationPromptNotifier, bool> locationPromptProvider =
    NotifierProvider<LocationPromptNotifier, bool>(LocationPromptNotifier.new);

/// The device's real position. Never a stand-in: the map's "you are here" dot
/// and the recenter button read this, and drawing the Cairo fallback as the
/// user's position put them somewhere they were not. Never throws.
///
/// Kept for the session once found, so leaving the map tab and coming back
/// does not wait on a fresh GPS fix; the recenter button invalidates it to ask
/// again. A miss is not kept, so the next visit retries.
///
/// Asks for permission only once [locationPromptProvider] allows it. Read, not
/// watched: a position already found is not looked up again for that.
final FutureProvider<DeviceLocation> deviceLocationProvider = FutureProvider.autoDispose<DeviceLocation>((ref) async {
  final found = await _locate(mayAsk: ref.read(locationPromptProvider));
  if (found.position != null) ref.keepAlive();
  return found;
});

Future<DeviceLocation> _locate({required bool mayAsk}) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return (position: null, issue: DeviceLocationIssue.serviceOff);
    var perm = await Geolocator.checkPermission();
    if (mayAsk && perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.deniedForever) return (position: null, issue: DeviceLocationIssue.deniedForever);
    if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) {
      return (position: null, issue: DeviceLocationIssue.denied);
    }
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      return (position: LatLng(pos.latitude, pos.longitude), issue: null);
    } on Object catch (_) {
      // No fresh fix (indoors, GPS cold): the last known one beats nothing.
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return (position: LatLng(last.latitude, last.longitude), issue: null);
    }
  } on Object catch (_) {
    // Fall through.
  }
  return (position: null, issue: DeviceLocationIssue.unavailable);
}

/// The center for directory queries: the device position, or
/// [kCareFallbackCenter] when it is unknown so the directory still returns
/// something. A search center only — never show it as the user's position.
final FutureProvider<LatLng> userLatLngProvider = FutureProvider.autoDispose<LatLng>((ref) async {
  final position = (await ref.watch(deviceLocationProvider.future)).position;
  // Kept alive with the position it follows, so the queries built on it are too.
  if (position != null) ref.keepAlive();
  return position ?? kCareFallbackCenter;
});

/// Default search radius. The directory holds ~19k Egyptian places, so an
/// unbounded query would return the entire country distance-sorted — the server
/// applies no default cutoff of its own.
const double kCareDefaultRadiusKm = 10;

/// Cap on places fetched per query, matching the server default.
///
/// Nearest-N, because a wide radius around Cairo matches thousands and fetching
/// those whole is megabytes on mobile data. But too tight a cap becomes the
/// thing users notice: at 200 it bound at ~1.4 km in central Cairo, so a 25 km
/// search drew a dense knot ringed by empty map, and smaller cities with real
/// coverage looked deserted. 500 costs ~166 KB and returns everything most
/// cities have.
const int kCareResultLimit = 500;

/// Cap on map pins per query, matching the server default.
///
/// Three times the row cap for fewer bytes: 1,500 pins measure ~145 KB against
/// ~166 KB for 500 full rows. That is what lets the map cover a viewport rather
/// than a dense knot around its centre.
const int kCarePinLimit = 1500;

/// The server's pin ceiling, used only when a debug build lifts the zoom floor.
const int kCarePinLimitMax = 3000;

/// Radius that covers Egypt end to end, for the same debug case.
const double kCareMaxRadiusKm = 1200;

/// Below this zoom the directory is not queried at all.
///
/// Two caps fight the viewport when zoomed out: the radius is clamped to 50 km
/// while a country-wide view spans ~1,000 km, and nearest-200 then collapses the
/// result into a knot a kilometre or two across. The map ends up showing one
/// cluster over Cairo and an empty Egypt — which reads as "Alexandria and Aswan
/// have no pharmacies" rather than "you are zoomed too far out". Saying nothing
/// is better than saying something false.
///
/// At this zoom a phone viewport is roughly 50 km across, which is the widest
/// the clamped radius can honestly cover.
const double kCareMinQueryZoom = 10;

/// What the directory is currently being asked for.
///
/// [focus] is the map's centre once the user pans; until then it is null and the
/// query centres on the device position. That is the difference between "near
/// me" and "near what I am looking at", and both have to work.
///
/// A value: Riverpod 3 filters provider updates with `==`, so an unchanged
/// search does not refetch and a changed one always does.
@immutable
class CareSearch {
  const CareSearch({
    this.text = '',
    this.types = const {},
    this.focus,
    this.radiusKm = kCareDefaultRadiusKm,
    this.tooZoomedOut = false,
  });

  final String text;
  final Set<CareEntityType> types;
  final LatLng? focus;
  final double radiusKm;

  /// Set when the map is zoomed out past [kCareMinQueryZoom]. The query is
  /// skipped entirely rather than returning a result that misrepresents the
  /// country.
  final bool tooZoomedOut;

  CareSearch copyWith({
    String? text,
    Set<CareEntityType>? types,
    LatLng? focus,
    double? radiusKm,
    bool? tooZoomedOut,
    bool clearFocus = false,
  }) =>
      CareSearch(
        text: text ?? this.text,
        types: types == null ? this.types : Set.unmodifiable(types),
        focus: clearFocus ? null : (focus ?? this.focus),
        radiusKm: radiusKm ?? this.radiusKm,
        tooZoomedOut: tooZoomedOut ?? this.tooZoomedOut,
      );

  /// The single type to push server-side. Only sent when exactly one is ticked —
  /// the API filters on one type, and an empty set means "all".
  String? get wireType => types.length == 1 ? types.first.wire : null;

  @override
  bool operator ==(Object other) =>
      other is CareSearch &&
      other.text == text &&
      setEquals(other.types, types) &&
      other.focus == focus &&
      other.radiusKm == radiusKm &&
      other.tooZoomedOut == tooZoomedOut;

  @override
  int get hashCode => Object.hash(text, Object.hashAllUnordered(types), focus, radiusKm, tooZoomedOut);
}

/// The one place the care map's search lives: the text, the ticked types and
/// the area. The map screen and the directory providers all read it, and it
/// outlives the route, so the map comes back showing the search its results
/// answer.
class CareSearchNotifier extends Notifier<CareSearch> {
  /// Typing fires continuously; without this pause every keystroke would hit
  /// the directory.
  static const typingPause = Duration(milliseconds: 400);

  Timer? _typing;
  String? _typedText;

  /// Serial of the last deep-link filter applied, so the same request is not
  /// applied again over a filter the patient has since changed by hand.
  int? _appliedFilterSerial;

  @override
  CareSearch build() {
    // Per account: the search text and filters are reset when the signed-in
    // user changes, like the other per-account state the sign-out sweep clears,
    // so they never show to whoever signs in next on this device.
    ref.watch(currentUserIdProvider);
    _typedText = null;
    ref.onDispose(() => _typing?.cancel());
    return const CareSearch();
  }

  /// Text as typed: searched once typing pauses.
  void typeText(String text) {
    _typedText = text;
    _typing?.cancel();
    _typing = Timer(typingPause, () {
      if (ref.mounted) _set(state);
    });
  }

  /// Applies [next] with any text still waiting for the typing pause, so a
  /// discrete action (ticking a type) never drops what was just typed.
  void _set(CareSearch next) {
    _typing?.cancel();
    final typed = _typedText;
    _typedText = null;
    state = typed == null ? next : next.copyWith(text: typed);
  }

  /// Null is the "All" row: it clears the set rather than ticking every box,
  /// so "All" and all-ticked stay one state.
  void toggleType(CareEntityType? type) {
    final types = {...state.types};
    if (type == null) {
      types.clear();
    } else if (!types.remove(type)) {
      types.add(type);
    }
    _set(state.copyWith(types: types));
  }

  /// Selects exactly [types] for a deep-link request, once per [serial].
  void applyFilterRequest({required Set<CareEntityType> types, required int serial}) {
    if (serial == _appliedFilterSerial) return;
    _appliedFilterSerial = serial;
    _set(state.copyWith(types: types));
  }

  void clearText() {
    _typedText = null;
    _set(state.copyWith(text: ''));
  }

  /// Clears the text and the type filter; the area stays.
  void clearFilters() {
    _typedText = null;
    _set(state.copyWith(text: '', types: const {}));
  }

  /// Searches around [focus] within [radiusKm].
  void searchAround(LatLng focus, {required double radiusKm, required bool tooZoomedOut}) =>
      _set(state.copyWith(focus: focus, radiusKm: radiusKm, tooZoomedOut: tooZoomedOut));
}

final NotifierProvider<CareSearchNotifier, CareSearch> careSearchProvider =
    NotifierProvider<CareSearchNotifier, CareSearch>(CareSearchNotifier.new);

/// Nearby health places from the care-directory API.
///
/// Text and radius are applied SERVER-side: the directory is far too large to
/// ship whole and filter on the device, and the server's Arabic search folds
/// hamza spellings (أشعة/اشعة) that a naive client `contains` would miss.
/// Multi-type selection stays client-side because the endpoint takes one type.
/// Decimal places the query centre is rounded to before it is sent.
///
/// Three places is ~110m — far below the radius the directory is searched with,
/// so rounding changes no result a user could notice. It makes small pans reuse
/// the same cache entry, on the device AND in the server's output cache, which
/// varies by query string. Without it every pixel of drift is a fresh key and
/// neither cache ever hits.
const int kCareCenterPrecision = 3;

/// Falls back to the market centre for a position outside the covered area.
///
/// A device abroad — a traveller, a diaspora user, anyone testing from another
/// country — would otherwise query a point the directory has nothing near and
/// get a blank map. Showing Cairo is a truthful answer to "where does this app
/// have data", and the map's own constraint keeps them there.
LatLng _withinCoverage(LatLng c) => kCareCoverage.contains(c) ? c : kCareFallbackCenter;

LatLng _roundCenter(LatLng c) => LatLng(
      double.parse(c.latitude.toStringAsFixed(kCareCenterPrecision)),
      double.parse(c.longitude.toStringAsFixed(kCareCenterPrecision)),
    );

final remoteCareDirectoryDataSourceProvider = Provider<RemoteCareDirectoryDataSource>(
  (ref) => ApiCareDirectoryDataSource(ref.watch(careDirectoryApiProvider)),
);

final careDirectoryRepositoryProvider = Provider<CareDirectoryRepository>(
  (ref) => CachingCareDirectoryRepository(
    remote: ref.watch(remoteCareDirectoryDataSourceProvider),
    local: ref.watch(localCareDirectoryDataSourceProvider),
  ),
);

/// Nearby health places for the current search.
///
/// Deliberately thin: it resolves the query centre, hands off to the
/// repository, and cancels on rebuild. Where the answer comes from — retained
/// locally or fetched — is the repository's decision, so the map screen stays
/// ignorant of caching entirely.
final FutureProvider<CareResults> careDirectoryProvider = FutureProvider.autoDispose<CareResults>((ref) async {
  final search = ref.watch(careSearchProvider);
  // Zoomed too far out to answer honestly — see kCareMinQueryZoom.
  if (search.tooZoomedOut) return const CareResults.fresh([]);

  // "Near me" until the user pans the map, "near what I am looking at" after.
  final focus = search.focus;
  final center = _roundCenter(focus ?? (await ref.watch(userLatLngProvider.future)));

  // Panning fires a query per settled gesture, so a slow response is routinely
  // superseded before it lands. onDispose fires on rebuild as well as teardown.
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);

  final results = await ref.watch(careDirectoryRepositoryProvider).nearby(center, search, cancelToken: cancel);
  // Kept once answered, so switching tabs and back shows the same places
  // instead of reloading them. A new search still rebuilds it; a failure is
  // not kept, so the next visit retries.
  ref.keepAlive();
  return results;
});

/// Map pins for the current search.
///
/// Separate from [careDirectoryProvider] because the map and the list want
/// different things: the map wants everything in view and needs only
/// coordinates, the list wants names and details for the nearest handful.
final FutureProvider<CarePinResults> carePinsProvider = FutureProvider.autoDispose<CarePinResults>((ref) async {
  final search = ref.watch(careSearchProvider);

  // Lifting the floor also lifts the radius and pin caps to their ceilings:
  // the point of inspecting coverage at country zoom is to see everything the
  // API will return, not a nearest-N slice of it. It is part of the cache key
  // for the same reason.
  final noFloor = ref.watch(devFlagProvider(kFlagMapNoZoomFloor));
  if (search.tooZoomedOut && !noFloor) return const CarePinResults.fresh([]);

  final focus = search.focus;
  final center = _roundCenter(_withinCoverage(focus ?? (await ref.watch(userLatLngProvider.future))));

  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);

  final pins =
      await ref.watch(careDirectoryRepositoryProvider).pins(center, search, noFloor: noFloor, cancelToken: cancel);
  // As careDirectoryProvider: kept once answered, so a tab switch does not
  // redraw the map from empty.
  ref.keepAlive();
  return pins;
});

/// Full detail for one place, fetched when its pin is tapped.
///
/// Pins carry no name or contact details, so this is where the detail sheet gets
/// them. Null means the place has left the directory since the pin was drawn.
final FutureProviderFamily<CareEntity?, String> careEntityProvider =
    FutureProvider.autoDispose.family<CareEntity?, String>((ref, id) async {
  final search = ref.watch(careSearchProvider);
  final focus = search.focus;
  final center = _roundCenter(focus ?? (await ref.watch(userLatLngProvider.future)));

  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);

  return ref.watch(careDirectoryRepositoryProvider).byId(id, center, cancelToken: cancel);
});
