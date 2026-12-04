import 'package:balsm_api/balsm_api.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../event_bus/event_bus.dart';
import 'balsm_api_controller.dart';

/// Root override point — the app's ProviderScope must override this with a
/// constructed [BalsmApiController] (same contract the old
/// balsmApiClientProvider had).
final balsmApiControllerProvider = Provider<BalsmApiController>((ref) {
  throw UnimplementedError('Override balsmApiControllerProvider in ProviderScope');
});

final balsmApiClientProvider = Provider<BalsmApiClient>((ref) {
  return ref.watch(balsmApiControllerProvider).client;
});

/// The language the app is showing right now (`ar`, `en`), for requests whose
/// answer is written for the person — the code email, above all. A function,
/// not a value: the language can change while a provider that read it lives
/// on. English until the app overrides it with its own state.
final apiLanguageProvider = Provider<String Function()>((ref) => () => 'en');

/// The app's [BalsmApiController], built from the providers that already own
/// its inputs: the event bus, and [apiLanguageProvider] for `Accept-Language`
/// (one source for the language, not a second closure over app state).
BalsmApiController balsmApiControllerFor(Ref ref, {required FlutterSecureStorage storage}) => BalsmApiController.create(
      storage: storage,
      bus: ref.watch(eventBusProvider),
      language: ref.watch(apiLanguageProvider),
    );

/// Shared transport wrapper — one per client, injected into every typed API.
final networkManagerProvider = Provider<NetworkManager>((ref) {
  return NetworkManager(dio: ref.watch(balsmApiClientProvider).dio);
});

// One Provider<XxxApi> per area, each backed by the shared NetworkManager.

final emergencyQrApiProvider = Provider<EmergencyQrApi>((ref) {
  return DioEmergencyQrApi(net: ref.watch(networkManagerProvider));
});

final sessionsApiProvider = Provider<SessionsApi>((ref) {
  return DioSessionsApi(net: ref.watch(networkManagerProvider));
});

final deletionApiProvider = Provider<DeletionApi>((ref) {
  return DioDeletionApi(net: ref.watch(networkManagerProvider));
});

final accountApiProvider = Provider<AccountApi>((ref) {
  return DioAccountApi(net: ref.watch(networkManagerProvider));
});

final authApiProvider = Provider<AuthApi>((ref) {
  return DioAuthApi(net: ref.watch(networkManagerProvider));
});

final disclosureApiProvider = Provider<DisclosureApi>((ref) {
  return DioDisclosureApi(net: ref.watch(networkManagerProvider));
});

final geofenceApiProvider = Provider<GeofenceApi>((ref) {
  return DioGeofenceApi(net: ref.watch(networkManagerProvider));
});

final careDirectoryApiProvider = Provider<CareDirectoryApi>((ref) {
  return DioCareDirectoryApi(net: ref.watch(networkManagerProvider));
});

/// The patient's OWN care team (PHI), distinct from [careDirectoryApiProvider]
/// above, which serves Balsm-owned non-PHI reference data about public places.
final careTeamApiProvider = Provider<CareTeamApi>((ref) {
  return DioCareTeamApi(net: ref.watch(networkManagerProvider));
});

/// Family links between two accounts and the sealed emergency cards shared
/// over them (Identity & Access). Ciphertext only — the server never reads a card.
final familyLinksApiProvider = Provider<FamilyLinksApi>((ref) {
  return DioFamilyLinksApi(net: ref.watch(networkManagerProvider));
});

/// Platform reference content — general information, the same for every
/// caller (week-by-week pregnancy guidance). Never patient data.
final contentApiProvider = Provider<ContentApi>((ref) {
  return DioContentApi(net: ref.watch(networkManagerProvider));
});

/// Platform maintenance flag — anonymous, no PHI; polled by the app shell.
final maintenanceApiProvider = Provider<MaintenanceApi>((ref) {
  return DioMaintenanceApi(net: ref.watch(networkManagerProvider));
});

/// Map-pack bytes downloader.
///
/// Deliberately NOT built on [balsmApiClientProvider]'s Dio: basemaps come
/// from a third-party CDN, and that client carries auth/PHI interceptors
/// whose headers have no business travelling to another host. It only borrows
/// the base url, to resolve the root-relative places urls the catalogue
/// returns for snapshots this server exports itself.
final mapPackFileDownloaderProvider = Provider<FileDownloader>(
  (ref) => DioFileDownloader(baseUrl: () => ref.read(balsmApiClientProvider).baseUrl),
);
