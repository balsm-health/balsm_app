import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';

import '../../i18n/strings.dart';

/// Re-authentication answers from the deletion endpoints (403).
const kReauthRequired = 'ReauthRequired';
const kReauthFailed = 'ReauthFailed';

/// Maps a deletion endpoint's error to a failure whose message is ready to
/// show, in the active language. Never carries the server's text for the
/// re-auth cases: those messages are ours.
AppFailure deletionFailureFor(ApiException e) {
  final m = deletionStrings.current;
  // First: an offline failure carries a null statusCode, which is also what
  // an unmapped status looks like further down.
  if (e.isOffline) return OfflineFailure(m.offlineError);
  if (e.statusCode == 403 && e.code == kReauthFailed) return UnauthorizedFailure(m.reauthFailed);
  if (e.statusCode == 403 && e.code == kReauthRequired) {
    return ReauthRequiredFailure(m.reauthRequired, methods: e.methods);
  }
  if (e.statusCode == 429) return ValidationFailure(m.tooManyAttempts);
  if (e.fromEnvelope) return ValidationFailure(e.serverMessage ?? m.genericError);
  if (e.isUnauthorized) return const UnauthorizedFailure();
  if (e.statusCode == 409) return const ConflictFailure();
  return NetworkFailure(m.genericError);
}

/// Whether [failure] is the server asking for a recent sign-in (403
/// `ReauthRequired`) — the cue to show the re-auth sheet and send again.
/// Decided by type: the message is translated and proves nothing.
bool isReauthRequired(AppFailure failure) => failure is ReauthRequiredFailure;

/// A way to prove a recent sign-in before deleting, as the server lists them.
enum DeletionReauthMethod {
  password('password'),
  apple('apple'),
  google('google'),
  emailCode('email_code');

  const DeletionReauthMethod(this.wire);

  final String wire;

  static DeletionReauthMethod? fromWire(String raw) {
    for (final m in values) {
      if (m.wire == raw) return m;
    }
    return null;
  }
}

/// The methods a 403 `ReauthRequired` said this account can use. Null when the
/// server did not list them (older servers), or [failure] is not a re-auth
/// request. Methods this build does not know are left out.
Set<DeletionReauthMethod>? reauthMethodsOf(AppFailure failure) => switch (failure) {
      ReauthRequiredFailure(methods: final methods?) => {
          for (final raw in methods)
            if (DeletionReauthMethod.fromWire(raw) case final m?) m,
        },
      _ => null,
    };
