import 'dart:async';

import 'package:core/core.dart';
import 'package:fluster/fluster.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../care/care_clustering.dart';
import '../care/care_entity.dart';
import '../kit.dart';
import '../responsive.dart';
import '../widgets/exit_confirm_scope.dart' show OpenMenus;
import 'map_packs_sheet.dart';
import 'map_view.dart';

export 'map_view.dart' show MapView, mapViewProvider;

/// Nearby health entities (map.jsx `MapScreen`): a stylized Cairo map with
/// entity pins, a searchable/filterable list, and a per-entity detail card.
/// Data comes from [careDirectoryProvider] (a placeholder until the
/// care-directory backend exists); no PHI is involved.
///
/// The search (text, types, area) lives in [careSearchProvider], the camera in
/// [mapViewProvider] and the "Search this area" offer in [mapPanProvider]; this
/// screen keeps only what it draws itself: the map/list toggle and the
/// selected pin.

/// Zoom the map opens at on the patient's own position, as the recenter
/// button does.
const double _kUserZoom = 14;

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key, this.filterRequest});

  /// A type filter to apply, from a deep link (`/map?type=pharmacy`). Applied on
  /// mount and again whenever a new request arrives while the map is showing.
  final MapFilterRequest? filterRequest;
  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  /// Opens on the search the results answer, so coming back to the tab never
  /// shows an empty field over results filtered by text.
  late final _searchCtrl = TextEditingController(text: ref.read(careSearchProvider).text);
  final _mapController = MapController();
  bool _mapView = true; // map | list
  /// Tapped pin's id. An id rather than an entity because the map now plots
  /// pins, which carry no details — the sheet fetches them.
  String? _selectedId;

  /// The FlutterMap has laid out, so [_mapController] can move it.
  bool _mapReady = false;

  /// The view to open at: the last one this session, else the patient's own
  /// position when already known. Null falls back to the map's own default.
  MapView? get _openingView {
    final saved = ref.read(mapViewProvider);
    if (saved != null && saved.placed) return saved;
    final me = ref.read(deviceLocationProvider).value?.position;
    if (me != null && kCareCoverage.contains(me)) return (center: me, zoom: _kUserZoom, placed: true);
    return saved;
  }

  /// Centres on the patient once both the map and their position are ready,
  /// unless the view is already placed (restored, or they have panned).
  void _focusUserIfUnplaced() {
    if (!_mapReady || (ref.read(mapViewProvider)?.placed ?? false)) return;
    final me = ref.read(deviceLocationProvider).value?.position;
    if (me == null || !kCareCoverage.contains(me)) return;
    _mapController.move(me, _kUserZoom);
    ref.read(mapViewProvider.notifier).remember(me, _kUserZoom, placed: true);
  }

  @override
  void initState() {
    super.initState();
    // The list tab reads the nearest places, but they load with the map so the
    // list is ready when the user switches to it (the auto-disposing provider
    // would otherwise only start fetching then).
    ref.listenManual(careDirectoryProvider, (_, __) {});
    final request = widget.filterRequest;
    if (request != null) _applyFilterRequest(request);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_askForLocation()));
  }

  /// Nearby is the one screen that asks for the location. Home may have looked
  /// it up before without asking; refused for that reason, it is looked up
  /// again, now with the prompt. After the frame: a provider must not change
  /// while the tree is building.
  Future<void> _askForLocation() async {
    if (!mounted || !ref.read(locationPromptProvider.notifier).allow()) return;
    final known = await ref.read(deviceLocationProvider.future);
    if (mounted && known.issue == DeviceLocationIssue.denied) ref.invalidate(deviceLocationProvider);
  }

  @override
  void didUpdateWidget(MapScreen old) {
    super.didUpdateWidget(old);
    final request = widget.filterRequest;
    if (request != null && request != old.filterRequest) _applyFilterRequest(request);
  }

  /// Selects exactly the requested types (empty = "All"). The notifier skips a
  /// request it has already applied. After the frame: a provider must not
  /// change while the tree is building.
  void _applyFilterRequest(MapFilterRequest request) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(careSearchProvider.notifier).applyFilterRequest(types: request.types, serial: request.serial);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  /// Where the patient has panned to. Panning does not re-query; it arms
  /// "Search this area" (see [MapPanNotifier]).
  void _onMapMoved(MapCamera camera, bool hasGesture) {
    ref
        .read(mapViewProvider.notifier)
        .remember(camera.center, camera.zoom, placed: hasGesture || (ref.read(mapViewProvider)?.placed ?? false));
    if (!hasGesture) return;
    ref.read(mapPanProvider.notifier).panned(
          CareArea(
            center: camera.center,
            radiusKm: _radiusForBounds(camera),
            tooZoomedOut: camera.zoom < kCareMinQueryZoom,
          ),
        );
  }

  /// "Nearby" has to mean the area being looked at, not only the device's own
  /// position. The radius follows the visible bounds so zooming out widens the
  /// search instead of showing a sparse patch in the middle.
  static double _radiusForBounds(MapCamera camera) {
    final bounds = camera.visibleBounds;
    final km = const Distance().as(LengthUnit.Kilometer, bounds.center, bounds.northEast);
    // Floor keeps a deep zoom from querying a radius so small it returns
    // nothing; the cap keeps a zoomed-out view from asking for the whole country.
    return km.clamp(1.0, 50.0);
  }

  /// Center the map on the user's current position (recenter button).
  ///
  /// Programmatic moves do not fire the gesture handler, so this searches
  /// directly — recentring on yourself and then being asked to press a button
  /// to see what is around you would be a strange thing to ask for.
  Future<void> _recenter() async {
    // Ask afresh: permission or the location switch may have changed since.
    ref.invalidate(deviceLocationProvider);
    final device = await ref.read(deviceLocationProvider.future);
    if (!mounted) return;
    final loc = device.position;
    ref.read(analyticsLoggerProvider).logEvent(
      ProductEvent.nearbyLocate,
      props: {
        'result': switch (device.issue) {
          null => ProductLocateResult.found,
          DeviceLocationIssue.serviceOff => ProductLocateResult.serviceOff,
          DeviceLocationIssue.denied => ProductLocateResult.denied,
          DeviceLocationIssue.deniedForever => ProductLocateResult.deniedForever,
          DeviceLocationIssue.unavailable => ProductLocateResult.unavailable,
        },
      },
    );
    if (loc == null) {
      _explainNoLocation(device.issue);
      return;
    }
    _mapController.move(loc, _kUserZoom);
    ref.read(mapViewProvider.notifier).remember(loc, _kUserZoom, placed: true);
    ref.read(mapPanProvider.notifier).searchAroundMe(loc);
  }

  /// Says why recentering found no position, with the setting that fixes it.
  void _explainNoLocation(DeviceLocationIssue? issue) {
    final c = AppScope.of(context).strings.care;
    final (message, settings) = switch (issue) {
      DeviceLocationIssue.serviceOff => (c.loc_off, Geolocator.openLocationSettings),
      DeviceLocationIssue.denied || DeviceLocationIssue.deniedForever => (c.loc_denied, Geolocator.openAppSettings),
      _ => (c.loc_unavailable(AppScope.of(context).gender), null),
    };
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(message),
        action: settings == null ? null : SnackBarAction(label: c.loc_settings, onPressed: settings),
      ),
    );
  }

  /// A list row only highlighted itself — the place's card lives on the map —
  /// so the list opens the map on that place with its card up.
  void _select(CareEntity e) {
    ref.read(mapViewProvider.notifier).remember(e.position, _kUserZoom, placed: true);
    setState(() {
      _selectedId = e.id;
      _mapView = true;
    });
  }

  void _selectPin(CarePin p) => setState(() => _selectedId = _selectedId == p.id ? null : p.id);

  void _dismissCard() => setState(() => _selectedId = null);

  void _typeText(String v) {
    ref.read(careSearchProvider.notifier).typeText(v);
    if (_selectedId != null) _dismissCard();
  }

  void _clearText() {
    _searchCtrl.clear();
    ref.read(careSearchProvider.notifier).clearText();
    if (_selectedId != null) _dismissCard();
  }

  /// A single ticked type is pushed server-side; several stay client-side
  /// because the endpoint filters on one type.
  void _toggleType(CareEntityType? t) {
    ref.read(careSearchProvider.notifier).toggleType(t);
    if (_selectedId != null) _dismissCard();
  }

  void _clearFilters() {
    _searchCtrl.clear();
    ref.read(careSearchProvider.notifier).clearFilters();
    ref.read(mapPanProvider.notifier).dismissOffer();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // The position can land after the map is up; centre on it then.
    ref.listen(deviceLocationProvider, (prev, next) => _focusUserIfUnplaced());
    final types = ref.watch(careSearchProvider.select((search) => search.types));
    final stale = ref.watch(carePinsProvider.select((pins) => pins.value?.stale ?? false));

    return Scaffold(
      backgroundColor: AppColors.white,
      body: Column(
        children: [
          const PadTop(),
          // Controls (title, search, filters) stay text-width even on tablet/desktop —
          // only the map/list body below goes edge-to-edge.
          ContentColumn(
            maxWidth: 720,
            child: Column(
              children: [
                // App bar — title + list/map toggle.
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 20, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          container: true,
                          header: true,
                          child: Text(
                            s.strings.care.map_nearby,
                            style: Typo.heading(ar: s.rtl).copyWith(fontSize: FontSizes.heading),
                          ),
                        ),
                      ),
                      // "Offline" badge — the design puts the state in the app bar,
                      // not only in the notice below it.
                      if (stale) ...[
                        Pill(
                          s.strings.common.offline_badge,
                          dot: false,
                          icon: LucideIcons.cloudOff,
                          ar: s.rtl,
                        ),
                        const SizedBox(width: 8),
                      ],
                      _SoftButton(
                        icon: _mapView ? LucideIcons.list : LucideIcons.map,
                        label: _mapView ? s.strings.care.map_list : s.strings.care.map_map,
                        onTap: () => setState(() {
                          _mapView = !_mapView;
                          _selectedId = null;
                        }),
                      ),
                    ],
                  ),
                ),
                // Search.
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 10),
                  child: _SearchField(controller: _searchCtrl, onChanged: _typeText, onClear: _clearText),
                ),
                // Category filter — a dropdown selector (the design replaced the
                // scrolling chip row with one, matching the Trends metrics
                // pattern): a single trigger showing the active category, opening
                // a checklist-style panel that closes on an outside tap.
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 12),
                    child: _TypeDropdown(active: types, onToggle: _toggleType),
                  ),
                ),
              ],
            ),
          ),
          // Retained results past their TTL, served because the refetch could not
          // reach the server. Driven by the result's own provenance, not by the
          // connectivity stream: connectivity reports whether an interface is up,
          // not whether these particular rows are old.
          if (stale) const _StaleNotice(),
          // The map itself stays full-bleed (real map UX never letterboxes); only
          // the list view — a column of cards — gets the same width cap as the
          // controls above.
          Expanded(
            child: _mapView
                // The map plots pins — cheap enough to cover the whole viewport —
                // while the list shows full rows for the nearest few. Client-side
                // type narrowing applies to both.
                ? _MapBody(
                    pinCount: _filterPins(ref.watch(carePinsProvider).value?.pins ?? const [], types).length,
                    selectedId: _selectedId,
                    onRecenter: _recenter,
                    onDismissCard: _dismissCard,
                    onClearFilters: _clearFilters,
                    map: _TileMap(
                      controller: _mapController,
                      initialView: _openingView,
                      onReady: () {
                        _mapReady = true;
                        // Ready fires mid-layout; move and rebuild after the frame.
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _focusUserIfUnplaced();
                        });
                      },
                      pins: _filterPins(ref.watch(carePinsProvider).value?.pins ?? const [], types),
                      selectedId: _selectedId,
                      onPin: _selectPin,
                      onMapTap: _dismissCard,
                      onMoved: _onMapMoved,
                      userLocation: ref.watch(deviceLocationProvider.select((d) => d.value?.position)),
                    ),
                  )
                : ContentColumn(
                    maxWidth: 720,
                    child: _CareList(query: _searchCtrl, selectedId: _selectedId, onSelect: _select),
                  ),
          ),
        ],
      ),
    );
  }

  /// Multi-type selection stays client-side (the endpoint filters on one type),
  /// so pins need the same narrowing the list gets. Free text is already applied
  /// server-side — a pin carries no name to match against here.
  static List<CarePin> _filterPins(List<CarePin> all, Set<CareEntityType> types) =>
      types.isEmpty ? all : all.where((p) => types.contains(p.type)).toList(growable: false);
}

/// The search box. The clear button follows the field's own text, so typing
/// rebuilds only this field.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged, required this.onClear});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => Semantics(
        label: s.strings.care.map_search_ph,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          style: Typo.body(ar: s.rtl).copyWith(fontSize: FontSizes.subhead, color: AppColors.textPrimary),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: AppColors.white,
            prefixIcon: Icon(LucideIcons.search, size: 18, color: ContrastPalette.of(context).textHint),
            suffixIcon: value.text.isEmpty
                ? null
                : Semantics(
                    container: true,
                    button: true,
                    label: s.strings.care.map_clear,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onClear,
                      // The 20dp circle, centred in a 48dp target.
                      child: SizedBox.square(
                        dimension: BalsmWindow.touchTarget,
                        child: Center(
                          child: Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(color: AppColors.ink200, shape: BoxShape.circle),
                            child: Icon(LucideIcons.x, size: 11, color: ContrastPalette.of(context).textSecondary),
                          ),
                        ),
                      ),
                    ),
                  ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
              borderSide: BorderSide(
                color: ContrastPalette.of(context).border,
                width: ContrastPalette.of(context).outline(1.5),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
              borderSide: BorderSide(color: ContrastPalette.of(context).accent(s.accent).main, width: 1.5),
            ),
          ).withUnspokenHint(s.strings.care.map_search_ph),
        ),
      ),
    );
  }
}

/// Retained places past their TTL. The design gives this its own ink-50 card
/// rather than a bare line, so the cached state reads as deliberate, not as an
/// error.
class _StaleNotice extends StatelessWidget {
  const _StaleNotice();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: AppColors.ink50, borderRadius: BorderRadius.circular(AppRadii.lg)),
        child: Row(
          children: [
            Icon(LucideIcons.database, size: 16, color: ContrastPalette.of(context).textTertiary),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                s.strings.common.offline_stale_places,
                style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Map view ──────────────────────────────────────────────

/// The live map with its overlays.
///
/// The map stays mounted even with no results. Replacing it with an empty
/// panel strands the user: [_TileMap] is what reports panning, so with it gone
/// they cannot move to an area that HAS results — the only way out is clearing
/// the search. The message overlays a live map instead.
class _MapBody extends StatelessWidget {
  const _MapBody({
    required this.map,
    required this.pinCount,
    required this.selectedId,
    required this.onRecenter,
    required this.onDismissCard,
    required this.onClearFilters,
  });

  /// The [_TileMap], built by the screen that owns its controller.
  final Widget map;
  final int pinCount;
  final String? selectedId;
  final VoidCallback onRecenter;
  final VoidCallback onDismissCard;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final selectedId = this.selectedId;
    final railBottom = selectedId != null ? 220.0 : 20.0;
    return Stack(
      children: [
        Positioned.fill(child: map),
        if (pinCount == 0) Positioned.fill(child: Center(child: _EmptyOverlay(onClear: onClearFilters))),
        const _SearchAreaButton(),
        // Count badge.
        PositionedDirectional(
          top: 12,
          end: 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.white94,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              boxShadow: AppShadows.sm,
            ),
            child: Text(
              s.strings.care.map_found_count(pinCount),
              style: Typo.num(
                size: FontSizes.meta,
                weight: FontWeight.w700,
                color: ContrastPalette.of(context).textSecondary,
              ),
            ),
          ),
        ),
        // Recenter on the device's position.
        PositionedDirectional(
          bottom: railBottom,
          end: 14,
          child: RoundBtn(
            icon: LucideIcons.locateFixed,
            semanticLabel: s.strings.common.a11y_locate,
            bg: AppColors.white,
            fg: s.accent.main,
            onTap: onRecenter,
          ),
        ),
        // Offline map packs — download a governorate's basemap + places for
        // use without a connection. Stacked above recenter, same horizontal
        // rail, so the two never collide as the selected-card offset shifts
        // recenter up.
        // Offline map packs are files on the device; a browser has nowhere to
        // keep them (see bootstrap), so the button is not offered there.
        if (!kIsWeb)
          PositionedDirectional(
            bottom: railBottom + 56,
            end: 14,
            child: RoundBtn(
              icon: LucideIcons.download,
              semanticLabel: s.strings.care.map_download_a11y,
              bg: AppColors.white,
              fg: ContrastPalette.of(context).textSecondary,
              onTap: () => showMapPacksSheet(context),
            ),
          ),
        if (selectedId != null) _SelectedCard(id: selectedId, onDismiss: onDismissCard),
      ],
    );
  }
}

/// Detail sheet for the tapped pin. Pins carry no name or contact details, so
/// this resolves them on demand — a spinner for the moment it takes, and a
/// quiet dismissal if the place has left the directory since the pin drew.
class _SelectedCard extends ConsumerWidget {
  const _SelectedCard({required this.id, required this.onDismiss});
  final String id;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(careEntityProvider(id)).when(
        data: (e) => e == null ? const SizedBox.shrink() : _EntityCard(entity: e, onDismiss: onDismiss),
        error: (_, __) => const SizedBox.shrink(),
        loading: () => PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: Container(
            height: 96,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
            ),
            child: const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2)),
          ),
        ),
      );
}

// ── List view ─────────────────────────────────────────────

/// The nearest places as cards, narrowed by the same search the map shows.
class _CareList extends ConsumerWidget {
  const _CareList({required this.query, required this.selectedId, required this.onSelect});

  /// The search field as typed. The list narrows on every keystroke; only the
  /// directory query waits for the typing pause.
  final ValueListenable<TextEditingValue> query;
  final String? selectedId;
  final ValueChanged<CareEntity> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final entities = ref.watch(careDirectoryProvider.select((r) => r.value?.entities ?? const <CareEntity>[]));
    final types = ref.watch(careSearchProvider.select((search) => search.types));
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: query,
      builder: (context, typed, _) => _list(s, filterCareEntities(entities, query: typed.text, types: types)),
    );
  }

  Widget _list(PatientAppState s, List<CareEntity> filtered) {
    if (filtered.isEmpty) return _EmptyList(s);
    return ListView.separated(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final e = filtered[i];
        return _CareListRow(entity: e, active: selectedId == e.id, onTap: () => onSelect(e));
      },
    );
  }
}

class _CareListRow extends StatelessWidget {
  const _CareListRow({required this.entity, required this.active, required this.onTap});
  final CareEntity entity;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final e = entity;
    return Semantics(
      container: true,
      button: true,
      selected: active,
      child: Pressable(
        onTap: onTap,
        scale: 0.99,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: active ? e.type.bg : AppColors.white,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(
              color: active ? e.type.color : ContrastPalette.of(context).border,
              width: ContrastPalette.of(context).outline(1.5),
            ),
            boxShadow: AppShadows.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TypeIcon(e.type, 46),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pick(e.name, ar: s.rtl),
                      style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pick(e.addr, ar: s.rtl),
                      style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                    ),
                    const SizedBox(height: 8),
                    // Directory data has real gaps: no source supplies opening
                    // hours or ratings, and ~8% of places have no phone. Omit the
                    // row rather than rendering an empty icon or a bare "/ 5".
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        if (e.distance.isNotEmpty) _MetaBit(LucideIcons.navigation, _ltr(e.distance), s),
                        if (e.hours.isNotEmpty) _MetaBit(LucideIcons.clock, e.hours, s),
                        if (e.rating.isNotEmpty) _MetaBit(LucideIcons.star, e.rating, s, star: true),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Entity detail card (bottom sheet look) ────────────────
/// What a screen reader hears when a pin's card opens: the place, its kind
/// and, when known, how far it is ("Sample Clinic, Pharmacy, 1.2 km away").
String mapPlaceSpoken(PatientAppState s, CareEntity e) {
  final c = s.strings.care;
  final name = pick(e.name, ar: s.rtl);
  final type = e.type.spokenLabel(c);
  return e.distance.isEmpty ? c.map_a11y_place(name, type) : c.map_a11y_place_far(name, type, e.distance);
}

class _EntityCard extends StatefulWidget {
  const _EntityCard({required this.entity, required this.onDismiss});
  final CareEntity entity;
  final VoidCallback onDismiss;

  @override
  State<_EntityCard> createState() => _EntityCardState();
}

class _EntityCardState extends State<_EntityCard> {
  /// The card's title node, where screen-reader focus moves when it opens.
  final GlobalKey _title = GlobalKey();

  @override
  void initState() {
    super.initState();
    _speak();
  }

  @override
  void didUpdateWidget(_EntityCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entity.id != widget.entity.id) _speak();
  }

  Timer? _focusTimer;

  @override
  void dispose() {
    _focusTimer?.cancel();
    super.dispose();
  }

  /// A pin knows only its kind; the card is where the place gets a name. Say
  /// it, then put the reader on the card's title once the card has risen in —
  /// while it fades in from nothing, the title is not yet on the reader's map.
  void _speak() {
    if (!ScreenReader.listening) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScreenReader.announce(context, mapPlaceSpoken(AppScope.of(context), widget.entity));
      _focusTimer?.cancel();
      _focusTimer = Timer(Motion.slow + const Duration(milliseconds: 50), () {
        if (_title.currentContext case final title?) ScreenReader.focus(title);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final e = widget.entity;
    final onDismiss = widget.onDismiss;
    return Positioned.fill(
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: RiseIn(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
                  boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 32, offset: Offset(0, -4))],
                ),
                padding: EdgeInsetsDirectional.fromSTEB(18, 10, 18, 24 + MediaQuery.paddingOf(context).bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(child: Padding(padding: EdgeInsets.only(bottom: 14), child: SheetGrab())),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TypeIcon(e.type, 50),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                key: _title,
                                container: true,
                                header: true,
                                child: Text(
                                  pick(e.name, ar: s.rtl),
                                  style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: e.type.bg,
                                  borderRadius: BorderRadius.circular(AppRadii.pill),
                                ),
                                child: Text(
                                  e.type.label(s.strings.care),
                                  semanticsLabel: e.type.spokenLabel(s.strings.care),
                                  // The hue is on the tint and the icon beside it; as
                                  // text on its own tint it read at 2:1.
                                  style: Typo.meta(ar: s.rtl)
                                      .copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        RoundBtn(
                          icon: LucideIcons.x,
                          semanticLabel: s.strings.common.a11y_close,
                          ghost: true,
                          iconSize: 16,
                          onTap: onDismiss,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (pick(e.addr, ar: s.rtl).isNotEmpty) _DetailRow(LucideIcons.mapPin, pick(e.addr, ar: s.rtl), s),
                    if (e.hours.isNotEmpty) _DetailRow(LucideIcons.clock, e.hours, s),
                    if (e.distance.isNotEmpty)
                      _DetailRow(LucideIcons.navigation, '${_ltr(e.distance)} ${s.strings.care.map_distance}', s),
                    if (e.rating.isNotEmpty) _DetailRow(LucideIcons.star, '${e.rating} / 5', s, star: true),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: PButton(
                            s.strings.care.map_call,
                            icon: LucideIcons.phone,
                            large: true,
                            block: true,
                            accent: s.accent,
                            ar: s.rtl,
                            onTap: () => _launch('tel:${e.phone.replaceAll(' ', '')}'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PButton(
                            s.strings.care.map_directions,
                            icon: LucideIcons.navigation,
                            variant: BtnVariant.secondary,
                            large: true,
                            block: true,
                            ar: s.rtl,
                            onTap: () => _launch(careDirectionsUrl(e)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Hands a facility's map link or number to whatever app handles it.
///
/// No `canLaunchUrl` gate. It asks Android which apps handle the link, and
/// from Android 11 the answer is filtered to apps the manifest declares in
/// `<queries>` — this one declares no `https:` handler, so the answer was
/// "none" and every Directions tap was dropped without a word (logcat:
/// `component name for https://… is null`). Launching is not filtered, only
/// asking, which is why the care-team screen, launching without asking, was
/// never affected. `launchUrl` returns false when nothing can open it.
Future<void> _launch(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } on PlatformException {
    // No handler on this phone. Nothing about the destination is logged.
  }
}

/// No-results card, floated over a still-live map.
///
/// Only the card itself takes hits — the map around it stays pannable, which
/// is the point: with server-side search an empty result is common, and the
/// user needs to be able to move somewhere that HAS results without first
/// clearing what they typed.
class _EmptyOverlay extends ConsumerWidget {
  const _EmptyOverlay({required this.onClear});
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    // "Nothing here" and "you are too far out to ask" are different answers, and
    // conflating them is what made a zoomed-out map read as an empty country.
    // With the dev flag on there is no floor, so "zoom in" would be a lie.
    final zoomedOut = ref.watch(mapViewProvider.select((v) => (v?.zoom ?? 13) < kCareMinQueryZoom)) &&
        !ref.watch(devFlagProvider(kFlagMapNoZoomFloor));
    return Container(
      margin: const EdgeInsets.all(24),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      decoration: BoxDecoration(
        color: AppColors.white94,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        boxShadow: AppShadows.sm,
      ),
      // Scrolls when large system text makes it taller than the map.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              zoomedOut ? LucideIcons.zoomIn : LucideIcons.mapPinOff,
              size: 40,
              color: ContrastPalette.of(context).textHint,
            ),
            const SizedBox(height: 12),
            Text(
              zoomedOut ? s.strings.care.map_zoomed_out : s.strings.care.map_no_results,
              style: Typo.body(ar: s.rtl)
                  .copyWith(fontWeight: FontWeight.w700, color: ContrastPalette.of(context).textSecondary),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 200,
              child: Text(
                zoomedOut ? s.strings.care.map_zoomed_out_h : s.strings.care.map_no_res_h,
                textAlign: TextAlign.center,
                style: Typo.meta(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
              ),
            ),
            // Clearing filters cannot fix being zoomed out, so do not offer it there.
            if (!zoomedOut) ...[
              const SizedBox(height: 16),
              _SoftButton(label: s.strings.care.map_clear, onTap: onClear),
            ],
          ],
        ),
      ),
    );
  }
}

/// Keeps "0.3 km" in its own left-to-right run inside Arabic text, where
/// it otherwise read "km 0.3".
String _ltr(String text) => '\u2066$text\u2069';

/// Real OpenStreetMap tile map with a marker per entity. Centers on the first
/// result (falls back to the market center); pins anchor at their lat/lng.
class _TileMap extends StatefulWidget {
  const _TileMap({
    required this.controller,
    required this.initialView,
    required this.onReady,
    required this.pins,
    required this.selectedId,
    required this.onPin,
    required this.onMapTap,
    required this.onMoved,
    this.userLocation,
  });
  final MapController controller;

  /// Where to open; null opens on the first pin, else the covered area's centre.
  final MapView? initialView;

  /// The map has laid out and [controller] can move it.
  final VoidCallback onReady;
  final List<CarePin> pins;
  final String? selectedId;
  final void Function(CarePin) onPin;

  /// A tap on the map itself, outside any pin: closes the open card.
  final VoidCallback onMapTap;

  /// Fired when the user pans or zooms, so the directory can be re-queried
  /// around wherever they are now looking.
  final void Function(MapCamera camera, bool hasGesture) onMoved;

  /// "You are here" — null until the location resolves.
  final LatLng? userLocation;

  @override
  State<_TileMap> createState() => _TileMapState();
}

class _TileMapState extends State<_TileMap> {
  late Fluster<CarePoint> _clusters;
  MapCamera? _camera;

  @override
  void initState() {
    super.initState();
    _clusters = buildCareClusters(widget.pins);
  }

  @override
  void didUpdateWidget(_TileMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Indexing is the expensive half; only redo it when the places change.
    if (!identical(oldWidget.pins, widget.pins)) {
      _clusters = buildCareClusters(widget.pins);
    }
  }

  void _handleMove(MapCamera camera, bool hasGesture) {
    setState(() => _camera = camera);
    widget.onMoved(camera, hasGesture);
  }

  List<CarePoint> get _visiblePoints {
    final camera = _camera;
    if (camera == null) {
      // Before the first frame reports a camera, cluster at the initial zoom
      // over everything rather than drawing 19k raw pins.
      final zoom = widget.initialView?.zoom ?? 13;
      return careClustersFor(_clusters, const LatLng(-90, -180), const LatLng(90, 180), zoom);
    }
    final bounds = camera.visibleBounds;
    return careClustersFor(_clusters, bounds.southWest, bounds.northEast, camera.zoom);
  }

  /// Zooming into a cluster is how a user drills down; tapping one should feel
  /// like opening it, not like a dead pin.
  void _expand(CarePoint cluster) {
    // The controller's camera, not the last move's: none has happened yet on a
    // map just opened.
    final target = widget.controller.camera.zoom + 2;
    widget.controller.move(cluster.position, target.clamp(3, 18));
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.pins.isNotEmpty ? widget.pins.first.position : kCareFallbackCenter;
    // A first pin outside the covered area would be rejected by the constraint
    // and land the map somewhere arbitrary.
    final center = widget.initialView?.center ?? (kCareCoverage.contains(first) ? first : kCareFallbackCenter);
    // A map has no reading direction. Under the app's RTL the marker layer
    // mis-placed every pin (Arabic showed "1500 places" over an empty map),
    // so the map lays out LTR; labels inside pins and the attribution keep
    // their own text direction.
    // The tiles say nothing to a screen reader, so the canvas is one labelled
    // region pointing to the list (the same places by name); only the pins
    // and clusters inside it are read, each as a button (nodes of their own).
    // The map's pan and zoom gestures merge into this node, so they carry its
    // label; they had taken the flutter_map logo's ("flutter_map, image").
    final care = AppScope.of(context).strings.care;
    return Semantics(
      container: true,
      label: care.map_a11y_canvas,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: FlutterMap(
          mapController: widget.controller,
          options: MapOptions(
            initialCenter: center,
            initialZoom: widget.initialView?.zoom ?? 13,
            onMapReady: widget.onReady,
            onTap: (_, __) => widget.onMapTap(),
            minZoom: 3,
            maxZoom: 18,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            // The directory covers Egypt only, so panning past it can only produce
            // an empty map. containCenter rather than contain: at a country-wide
            // zoom the viewport is legitimately wider than the country, and
            // constraining the EDGES would fight the user at exactly that zoom.
            cameraConstraint: CameraConstraint.containCenter(bounds: kCareCoverage),
            onPositionChanged: _handleMove,
          ),
          children: [
            ExcludeSemantics(
              child: TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'health.balsm.app',
              ),
            ),
            // ODbL requires attributing the tile source; place data is Overture's,
            // under CDLA-Permissive. Both notices are owed wherever the map renders.
            // No flutter_map logo: it was the first thing a screen reader
            // focused, read as "flutter_map, image". The open/close buttons
            // are ours so their names are translated (the package's say
            // "Attributions" in English only).
            RichAttributionWidget(
              alignment: AttributionAlignment.bottomLeft,
              showFlutterMapAttribution: false,
              openButton: (context, open) => _AttributionButton(
                icon: LucideIcons.info,
                label: AppScope.of(context).strings.care.map_credits_a11y,
                onTap: open,
              ),
              closeButton: (context, close) => _AttributionButton(
                icon: LucideIcons.x,
                label: AppScope.of(context).strings.common.a11y_close,
                onTap: close,
              ),
              attributions: const [
                TextSourceAttribution('OpenStreetMap contributors'),
                TextSourceAttribution('Overture Maps Foundation'),
              ],
            ),
            // Own-position dot sits under the entity pins, as in the design.
            if (widget.userLocation case final userLocation?)
              MarkerLayer(
                markers: [
                  Marker(
                    point: userLocation,
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    child: const ExcludeSemantics(child: _UserDot()),
                  ),
                ],
              ),
            MarkerLayer(
              markers: _visiblePoints.map((point) {
                if (point.isCluster == true) {
                  return Marker(
                    point: point.position,
                    width: BalsmWindow.touchTarget,
                    height: BalsmWindow.touchTarget,
                    alignment: Alignment.center,
                    child: Semantics(
                      container: true,
                      button: true,
                      label: care.map_a11y_cluster(point.count),
                      onTapHint: care.map_a11y_zoom,
                      excludeSemantics: true,
                      onTap: () => _expand(point),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _expand(point),
                        child: Center(child: _ClusterPin(count: point.count)),
                      ),
                    ),
                  );
                }

                final e = point.pin!;
                final sel = e.id == widget.selectedId;
                final pinW = sel ? 40.0 : 32.0;
                // A 48dp target around the drawn pin; the tail tip stays at the
                // bottom centre, on the coordinate. A pin carries no name, so it
                // is read by its kind ("Map pin: Pharmacies").
                return Marker(
                  point: e.position,
                  width: BalsmWindow.touchTarget,
                  height: BalsmWindow.touchTarget,
                  alignment: Alignment.topCenter, // tail tip sits on the coordinate
                  child: Semantics(
                    container: true,
                    button: true,
                    selected: sel,
                    label: care.map_a11y_pin(e.type.spokenLabel(care)),
                    excludeSemantics: true,
                    onTap: () => widget.onPin(e),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onPin(e),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: _Pin(type: e.type, selected: sel, size: pinW),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

/// A cluster marker: one dot standing in for several places, labelled with how
/// many. Tapping zooms in rather than opening anything — the count is a promise
/// that there is more underneath.
class _ClusterPin extends StatelessWidget {
  const _ClusterPin({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    // Large clusters read as denser; the step keeps the scale legible without
    // letting a 5,000-place cluster dwarf the map.
    final size = count >= 1000 ? 48.0 : (count >= 100 ? 44.0 : 38.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.hueBlue,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.white, width: 2.5),
        boxShadow: AppShadows.sm,
      ),
      alignment: Alignment.center,
      child: Text(
        count >= 1000 ? '${(count / 1000).toStringAsFixed(count >= 10000 ? 0 : 1)}k' : '$count',
        style: const TextStyle(
          color: AppColors.white,
          fontWeight: FontWeight.w800,
          fontSize: FontSizes.meta,
          height: 1,
        ),
      ),
    );
  }
}

class _UserDot extends StatelessWidget {
  const _UserDot();

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: AppColors.hueBlueHalo, shape: BoxShape.circle),
          child: Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.hueBlueGlow, shape: BoxShape.circle),
            child: Container(
              width: 17,
              height: 17,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.white, shape: BoxShape.circle),
              child: const DecoratedBox(
                decoration: BoxDecoration(color: AppColors.hueBlue, shape: BoxShape.circle),
                child: SizedBox(width: 12, height: 12),
              ),
            ),
          ),
        ),
      );
}

class _Pin extends StatelessWidget {
  const _Pin({required this.type, required this.selected, required this.size});
  final CareEntityType type;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: selected ? type.color : AppColors.white,
            shape: BoxShape.circle,
            border: Border.all(color: type.color, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: selected ? type.color.withValues(alpha: 0.53) : AppColors.shadowStrong,
                blurRadius: selected ? 10 : 5,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(type.icon, size: selected ? 18 : 15, color: selected ? AppColors.white : type.color),
        ),
        // Downward tail.
        CustomPaint(size: const Size(10, 7), painter: _TailPainter(type.color)),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  _TailPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.color != color;
}

/// Category filter dropdown — trigger + checklist panel, replacing the old
/// horizontal chip row. Mirrors the Trends metrics selector.
/// Nearby-care search + type filter.
///
/// An empty [types] means "All": the type dropdown multi-selects, and treating
/// "nothing ticked" as "everything" keeps All and all-ticked a single state,
/// so unticking the last type can never leave the map with nothing to plot.
List<CareEntity> filterCareEntities(
  List<CareEntity> all, {
  required String query,
  required Set<CareEntityType> types,
}) {
  final raw = query.trim();
  final q = raw.toLowerCase();
  return all.where((e) {
    final matchType = types.isEmpty || types.contains(e.type);
    final matchQ = q.isEmpty ||
        e.name.en.toLowerCase().contains(q) ||
        e.name.ar.contains(raw) ||
        e.addr.en.toLowerCase().contains(q);
    return matchType && matchQ;
  }).toList();
}

/// The map credits' open / close control: a named icon button in a 48 target.
class _AttributionButton extends StatelessWidget {
  const _AttributionButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        tooltip: label,
        icon: Icon(icon, size: 20, color: AppColors.textPrimary),
      );
}

class _TypeDropdown extends StatelessWidget {
  const _TypeDropdown({required this.active, required this.onToggle});

  /// Empty = "All". Multi-select is a product change from map.jsx, which
  /// single-selects; the checkbox chrome mirrors the Trends metrics dropdown
  /// so the app's two filter menus read the same.
  final Set<CareEntityType> active;

  /// Null toggles the "All" row.
  final ValueChanged<CareEntityType?> onToggle;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final all = active.isEmpty;
    // One type reads better as its own name than as "1 types".
    final only = active.length == 1 ? active.first : null;
    final label = all
        ? s.strings.care.map_all
        : only != null
            ? only.label(s.strings.care)
            : s.strings.care.map_n_types('${active.length}');

    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.white),
        elevation: const WidgetStatePropertyAll(6),
        shadowColor: const WidgetStatePropertyAll(AppColors.shadow),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        minimumSize: const WidgetStatePropertyAll(Size(210, 0)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            side: ContrastPalette.of(context).side,
          ),
        ),
      ),
      // A button that says which types are shown and whether its menu is open;
      // the 40dp trigger is centred in a 48dp target.
      builder: (context, controller, _) => Semantics(
        container: true,
        button: true,
        expanded: controller.isOpen,
        // "Type, All": the value alone did not say what it filters.
        label: s.strings.care.map_type_a11y,
        child: Pressable(
          onTap: () {
            if (controller.isOpen) return controller.close();
            controller.open();
            OpenMenus.track(controller);
          },
          scale: 0.99,
          // Floors, not fixed heights: at large system text the trigger grows
          // with its label instead of clipping it.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
            child: Center(
              widthFactor: 1,
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(
                    color: ContrastPalette.of(context).border,
                    width: ContrastPalette.of(context).outline(1.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (only != null) ...[
                      Icon(only.icon, size: 13, color: only.color),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      label,
                      semanticsLabel: only?.spokenLabel(s.strings.care),
                      style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: controller.isOpen ? 0.5 : 0,
                      duration: Motion.base,
                      curve: Motion.easeOut,
                      child: Icon(LucideIcons.chevronDown, size: 15, color: ContrastPalette.of(context).textTertiary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      menuChildren: [
        _row(context, null, s.strings.care.map_all, s.accent.main, LucideIcons.layoutGrid, checked: all),
        ...CareEntityType.values.map(
          (t) => _row(
            context,
            t,
            t.label(s.strings.care),
            t.color,
            t.icon,
            checked: active.contains(t),
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    CareEntityType? type,
    String label,
    Color color,
    IconData icon, {
    required bool checked,
  }) {
    final s = AppScope.of(context);
    return MenuItemButton(
      // Ticking a type must not dismiss the menu — the point is picking several.
      closeOnActivate: false,
      onPressed: () => onToggle(type),
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
        minimumSize: const WidgetStatePropertyAll(Size(198, BalsmWindow.touchTarget)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.sm))),
      ),
      // A checklist: each type says whether it is ticked.
      child: Semantics(
        checked: checked,
        child: Row(
          children: [
            // 18px checkbox: accent fill + white tick when on, else outline.
            Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: checked ? s.accent.main : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadii.checkbox),
                border: checked
                    ? null
                    : Border.all(
                        color: ContrastPalette.of(context).borderStrong,
                        width: ContrastPalette.of(context).outline(1.5),
                      ),
              ),
              child: checked ? const Icon(LucideIcons.check, size: 12, color: AppColors.white) : null,
            ),
            const SizedBox(width: 10),
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                semanticsLabel: type?.spokenLabel(s.strings.care),
                style: Typo.bodySm(ar: s.rtl)
                    .copyWith(fontWeight: checked ? FontWeight.w700 : FontWeight.w500, color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Small pieces ──────────────────────────────────────────
/// Map view with nothing to plot — `map-x` over the cream stage, with the
/// clear-search action (map.jsx). The list view uses a different empty
/// state; the two are deliberately not shared.
/// "Search this area" — the pill that appears once the map has been moved.
///
/// Centred near the top, under the controls, where the eye already is after a
/// pan and clear of the detail sheet at the bottom. Watches only whether the
/// offer stands, so a pan rebuilds this pill rather than the map.
class _SearchAreaButton extends ConsumerWidget {
  const _SearchAreaButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final offered = ref.watch(mapPanProvider.select((pan) => pan.offered));
    return PositionedDirectional(
      top: 54,
      start: 0,
      end: 0,
      child: !offered
          ? const SizedBox.shrink()
          : Center(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => ref.read(mapPanProvider.notifier).searchArea(),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      boxShadow: AppShadows.sm,
                      border: ContrastPalette.of(context).boxBorder,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.search, size: 15, color: ContrastPalette.of(context).accent(s.accent).main),
                        const SizedBox(width: 7),
                        Text(
                          s.strings.care.map_search_area,
                          style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: s.accent.main),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// List view with nothing to show — a plain card, no action (map.jsx).
class _EmptyList extends StatelessWidget {
  const _EmptyList(this.s);
  final PatientAppState s;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
        children: [
          PCard(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
            child: Column(
              children: [
                Icon(LucideIcons.mapPinOff, size: 32, color: ContrastPalette.of(context).textHint),
                const SizedBox(height: 12),
                Text(
                  s.strings.care.map_no_results,
                  textAlign: TextAlign.center,
                  style: Typo.body(ar: s.rtl)
                      .copyWith(fontWeight: FontWeight.w700, color: ContrastPalette.of(context).textSecondary),
                ),
                const SizedBox(height: 6),
                Text(
                  s.strings.care.map_no_res_h,
                  textAlign: TextAlign.center,
                  style: Typo.meta(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                ),
              ],
            ),
          ),
        ],
      );
}

class _SoftButton extends StatelessWidget {
  const _SoftButton({required this.label, required this.onTap, this.icon});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // The 40dp button, centred in a 48dp target.
    return Semantics(
      container: true,
      button: true,
      child: Pressable(
        onTap: onTap,
        scale: 0.97,
        child: SizedBox(
          height: BalsmWindow.touchTarget,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: s.accent.bg, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: s.accent.d),
                    const SizedBox(width: 9),
                  ],
                  Text(label, style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: s.accent.d)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeIcon extends StatelessWidget {
  const _TypeIcon(this.type, this.size);
  final CareEntityType type;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: type.bg, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: Icon(type.icon, size: size * 0.47, color: type.color),
      );
}

class _MetaBit extends StatelessWidget {
  const _MetaBit(this.icon, this.text, this.s, {this.star = false});
  final IconData icon;
  final String text;
  final PatientAppState s;
  final bool star;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: star ? AppColors.sun500 : ContrastPalette.of(context).textHint),
          const SizedBox(width: 4),
          Text(
            text,
            style: Typo.num(
              size: FontSizes.meta,
              weight: star ? FontWeight.w700 : FontWeight.w400,
              color: star ? ContrastPalette.of(context).textSecondary : ContrastPalette.of(context).textTertiary,
            ),
          ),
        ],
      );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.icon, this.text, this.s, {this.star = false});
  final IconData icon;
  final String text;
  final PatientAppState s;
  final bool star;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(
          children: [
            Icon(icon, size: 16, color: star ? AppColors.sun500 : ContrastPalette.of(context).textHint),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Typo.bodySm(ar: s.rtl).copyWith(
                  color: ContrastPalette.of(context).textSecondary,
                  fontWeight: star ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      );
}
