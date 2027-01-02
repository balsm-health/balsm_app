import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Emits `true` while any network interface is up, `false` when none is.
///
/// Emits the CURRENT state immediately on subscribe.
/// `onConnectivityChanged` does not — a listener would otherwise know nothing
/// until the interface next changed, which on a device that booted offline is
/// never.
Stream<bool> connectivityOnlineStream() async* {
  final connectivity = Connectivity();
  yield _isOnline(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(_isOnline);
}

bool _isOnline(List<ConnectivityResult> results) => results.any((r) => r != ConnectivityResult.none);

/// Whether the device is on Wi-Fi or Ethernet right now (an unmetered link,
/// as far as the platform can tell). False when unknown.
Future<bool> onUnmeteredNetwork() async {
  try {
    final results = await Connectivity().checkConnectivity();
    return results.any((r) => r == ConnectivityResult.wifi || r == ConnectivityResult.ethernet);
  } on Object {
    return false;
  }
}

/// Interface state for the UI — NOT a precondition for making requests.
///
/// `connectivity_plus` reports whether an interface is up, not whether a server
/// is reachable: a captive-portal Wi-Fi reports online with nothing routable
/// behind it. Gating requests on this would block working connections and admit
/// dead ones. Always attempt the request; let the failure decide.
final onlineProvider = StreamProvider<bool>((ref) => connectivityOnlineStream());

/// Whether the only connection is mobile data. False when offline or unknown.
Future<bool> onMobileDataOnly() async {
  try {
    final results = await Connectivity().checkConnectivity();
    return results.contains(ConnectivityResult.mobile) &&
        !results.any((r) => r == ConnectivityResult.wifi || r == ConnectivityResult.ethernet);
  } on Object {
    return false;
  }
}
