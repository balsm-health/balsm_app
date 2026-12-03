import 'package:app/balsm_app/auth/server_social_providers.dart';

/// The server's provider switch, fixed to [answer]; counts how often a screen
/// asked the server again.
class FixedServerSocialProviders extends ServerSocialProvidersController {
  FixedServerSocialProviders([this.answer = const ServerProvidersKnown(apple: true, google: true)]);

  final ServerSocialProviders answer;
  int refreshes = 0;

  @override
  ServerSocialProviders build() => answer;

  @override
  Future<void> refresh() async => refreshes++;
}
