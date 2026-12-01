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
  if (e.statusCode == 403 && e.code == kReauthRequired) return UnauthorizedFailure(m.reauthRequired);
  if (e.statusCode == 429) return ValidationFailure(m.tooManyAttempts);
  if (e.fromEnvelope) return ValidationFailure(e.serverMessage ?? m.genericError);
  if (e.isUnauthorized) return const UnauthorizedFailure();
  if (e.statusCode == 409) return const ConflictFailure();
  return NetworkFailure(m.genericError);
}

/// Whether [failure] is the server asking for a recent sign-in (403
/// `ReauthRequired`) — the cue to show the re-auth sheet and send again.
bool isReauthRequired(AppFailure failure) =>
    failure is UnauthorizedFailure && failure.message == deletionStrings.current.reauthRequired;
