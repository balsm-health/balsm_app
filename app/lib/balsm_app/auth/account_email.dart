import 'package:auth/auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The account's email as the server knows it, from its sign-in identities
/// (`GET /account/identities`): the email + password identity's address when
/// there is one, else the address Google or Apple reported (Apple may give a
/// private-relay address). Null when no identity carries one.
///
/// The account record itself has no email, so a social sign-up only has the
/// provider's snapshot — this is what Privacy & data shows for it.
String? accountEmailFrom(List<SignInMethod> methods) {
  String? of(SignInMethodProvider p) {
    for (final m in methods) {
      final e = m.email?.trim();
      if (m.provider == p && e != null && e.isNotEmpty) return e;
    }
    return null;
  }

  return of(SignInMethodProvider.email) ?? of(SignInMethodProvider.google) ?? of(SignInMethodProvider.apple);
}

/// [accountEmailFrom] for the signed-in account; null offline, signed out or
/// on any failure (the caller falls back to this session's address).
/// PHI constraint: never log the address.
final FutureProvider<String?> accountEmailProvider = FutureProvider.autoDispose<String?>((ref) async {
  try {
    final result = await ref.read(signInMethodsUseCaseProvider).list();
    return result.fold<String?>(accountEmailFrom, (_) => null);
  } on Object catch (_) {
    // No API wired (device-only account) or a platform fault.
    return null;
  }
});
