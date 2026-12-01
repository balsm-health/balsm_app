import 'package:balsm_api/balsm_api.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/active_server.dart';
import '../config/flavor.dart';
import '../config/server_preset.dart';
import '../dev/dev_host_locator.dart';
import '../dev/server_url.dart';
import '../domain/events/app_event.dart';
import '../event_bus/event_bus.dart';
import 'auth_interceptor.dart';
import 'dev_host_interceptor.dart';

class ServerReconfigured extends AppEvent {
  const ServerReconfigured(this.preset);
  final ServerPreset preset;
  @override
  String get eventName => 'server_reconfigured';
  @override
  Map<String, dynamic> toJson() => {'preset': preset.apiBaseUrl};
}

/// Flutter-side owner of the pure [BalsmApiClient]: applies persisted server
/// presets on startup and handles dev-time server switching.
class BalsmApiController {
  BalsmApiController({
    required BalsmApiClient client,
    required ActiveServerStore store,
    required EventBus bus,
    DevHostLocator? devHost,
  })  : _client = client,
        _store = store,
        _bus = bus,
        _devHost = devHost ?? DevHostLocator();

  final BalsmApiClient _client;
  final ActiveServerStore _store;
  final EventBus _bus;

  /// Finds the machine serving a `localhost` preset. A no-op outside a debug
  /// build and for every URL that names a real host.
  final DevHostLocator _devHost;

  BalsmApiClient get client => _client;

  /// The server that was chosen, as chosen: `http://localhost:5050` for Local.
  ///
  /// [client]'s base URL is where requests actually go, and for a loopback
  /// preset that is the machine found serving it (`http://127.0.0.1:5050` on a
  /// simulator, `http://10.0.2.2:5050` on an Android emulator, a LAN address on
  /// a phone). Compare against this to tell which server is selected.
  String get selectedBaseUrl => _selected ?? _client.baseUrl;
  String? _selected;

  Future<void> init() async {
    // Prod cannot switch servers — never honour a leftover Local preset
    // from a previous Dev Config session (that is what pointed the hosted
    // web shell at http://localhost:5050).
    final saved = FlavorConfig.current.serverSwitchingEnabled ? await _readUsable() : null;
    final preset = saved ?? _store.defaultPreset;
    _client.baseUrl = await _resolve(preset.apiBaseUrl);
    _selected = preset.apiBaseUrl;
  }

  /// The saved preset, repaired or dropped so it can never stop the app from
  /// starting.
  ///
  /// Older builds saved a Dev Config URL as typed and wrote it before applying
  /// it, so a schemeless `192.168.8.3:5050` could be stored as the active
  /// server; applying that on boot throws in dio and the app never leaves the
  /// splash screen (BALSM-APP-1X). A URL that only lacks its scheme is fixed
  /// and saved back; one that still cannot work is cleared, and the caller
  /// falls back to the default server.
  Future<ServerPreset?> _readUsable() async {
    final saved = await _store.read();
    if (saved == null) return null;
    final url = normalizeServerUrl(saved.apiBaseUrl);
    if (url == null) {
      await _store.clear();
      return null;
    }
    if (url == saved.apiBaseUrl) return saved;
    final repaired = ServerPreset(label: saved.label, apiBaseUrl: url);
    await _store.write(repaired);
    return repaired;
  }

  /// A loopback URL, pointed at whatever is actually serving it.
  ///
  /// On a simulator or desktop that is loopback itself and the lookup costs one
  /// local request. On a device it is the machine on the desk, found by sweep.
  Future<String> _resolve(String url) => _devHost.resolve(url);

  /// Looks the host up again and repoints the client.
  ///
  /// Called when a request cannot connect: the laptop moved network, the lease
  /// changed, the server restarted somewhere else. Returns the new base URL
  /// when it differs from the current one, so the caller can retry.
  Future<String?> rediscover() async {
    if (!FlavorConfig.current.serverSwitchingEnabled) return null;
    final current = Uri.tryParse(_client.baseUrl);
    if (current == null) return null;
    // Re-ask from the preset, not from the resolved URL: the resolved one
    // names a machine that has just stopped answering.
    final saved = await _readUsable();
    final resolved = await _resolve((saved ?? _store.defaultPreset).apiBaseUrl);
    if (resolved == _client.baseUrl) return null;
    _client.baseUrl = resolved;
    return resolved;
  }

  Future<void> reconfigure(ServerPreset preset) async {
    // Repointed the same way a saved preset is on boot: picking "Local" in Dev
    // Config, or typing a localhost URL into a custom environment, means this
    // machine — which from a device on the desk is a LAN address, not its own
    // loopback. Stored as chosen, so the rewrite follows the machine rather
    // than being baked into secure storage.
    //
    // Applied before it is saved: if the client refuses the URL, nothing is
    // stored, so a bad choice fails here instead of on every later launch.
    final url = normalizeServerUrl(preset.apiBaseUrl);
    if (url == null) throw FormatException('Not a usable server URL', preset.apiBaseUrl);
    final chosen = ServerPreset(label: preset.label, apiBaseUrl: url);
    final resolved = ServerPreset(label: chosen.label, apiBaseUrl: await _resolve(chosen.apiBaseUrl));
    _client.baseUrl = resolved.apiBaseUrl;
    _selected = chosen.apiBaseUrl;
    await _store.write(chosen);
    _bus.publish(ServerReconfigured(resolved));
  }

  /// [language] is the app's current UI language (`en`, `ar`), sent as
  /// `Accept-Language` on every request.
  static BalsmApiController create({
    required FlutterSecureStorage storage,
    required EventBus bus,
    String Function()? language,
  }) {
    final client = BalsmApiClient.create(
      baseUrl: FlavorConfig.current.defaultServer.apiBaseUrl,
    );
    if (language != null) client.dio.interceptors.add(AcceptLanguageInterceptor(language));
    // Attach the bearer token to authenticated requests + refresh-on-401.
    // Without this, no request carries a token and every authenticated
    // endpoint returns 401.
    client.dio.interceptors.add(AuthInterceptor(client: client, storage: storage, bus: bus));
    // Debug-only: full request/response console logger (tag `balsm.http`),
    // unredacted. Added LAST so the request log includes the bearer that the
    // auth interceptor just attached. Never runs in a release build.
    if (kDebugMode) client.dio.interceptors.add(const HttpLogInterceptor());
    final controller = BalsmApiController(
      client: client,
      store: ActiveServerStore(storage),
      bus: bus,
    );
    // Debug only, and only ever consulted when a request fails to connect: the
    // dev machine's address changes under a running app, and re-finding it
    // beats relaunching to pick up a new one.
    if (kDebugMode) {
      client.dio.interceptors.add(
        DevHostInterceptor(
          rediscover: controller.rediscover,
          retry: (options) => client.dio.fetch<dynamic>(options),
        ),
      );
    }
    return controller;
  }
}
