import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../auth/account_link_controller.dart' show LinkExit;
import '../auth/server_social_providers.dart';
import '../flags.dart';
import '../routes.dart';
import '../widgets/link_dialog.dart';
import 'account_link_flow.dart';
import 'auth_flow.dart' show enterAfterSignIn;
import 'social_providers.dart';

/// Sign in with Apple and Google, then "or with email" — auth.jsx
/// `SocialButtons` + `OrDivider` on the Welcome and email screens.
///
/// Draws nothing, and holds no space, when no provider is offered
/// ([offeredSocialProviders]: this platform, the server's switch, the flag
/// brake). Opening it asks the server again (`GET /auth/providers`). A provider's outcome: cancel says nothing;
/// a failure says why under the divider; success enters the app directly
/// (a new account's name, when the provider gave one, prefills Personal
/// details — the Profile tab's gaps card owns completion).
class SocialSignInBlock extends ConsumerStatefulWidget {
  const SocialSignInBlock({super.key, required this.compact});

  /// The email screen's denser variant: 48 px buttons instead of 52, and an
  /// 18 px gap to the email field instead of 14 px to "Create an account".
  final bool compact;

  @override
  ConsumerState<SocialSignInBlock> createState() => _SocialSignInBlockState();
}

class _SocialSignInBlockState extends ConsumerState<SocialSignInBlock> {
  /// The provider whose flow is running; both buttons are inert while set.
  SocialProvider? _busy;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Welcome and the email screen: re-read the server's provider switch.
    unawaited(ref.read(serverSocialProvidersProvider.notifier).refresh());
  }

  Future<void> _signIn(PatientAppState s, SocialProvider provider) async {
    if (_busy != null) return;
    setState(() {
      _busy = provider;
      _error = null;
    });

    final port = switch (provider) {
      SocialProvider.apple => ref.read(appleCredentialsPortProvider),
      SocialProvider.google => ref.read(googleCredentialsPortProvider),
    };
    final credentials = await port.obtain();
    if (!mounted) return;

    switch (credentials) {
      case SocialCredentialsCancelled():
        // The user backed out of the provider sheet — say nothing.
        setState(() => _busy = null);
        return;
      case SocialCredentialsFailure(:final missingToken):
        setState(() {
          _busy = null;
          _error = missingToken ? s.strings.auth.social_unavailable : s.strings.auth.social_failed;
        });
        return;
      case SocialCredentials():
        break;
    }

    final useCase = ref.read(signInUseCaseProvider);
    final AppResult<SignInResult> result;
    try {
      result = await switch (provider) {
        SocialProvider.apple => useCase.signInWithApple(
            idToken: credentials.idToken,
            authCode: credentials.authorizationCode,
            nonce: credentials.nonce,
            email: credentials.email,
            countryCode: s.country.value,
            // Apple gives the name on the first authorization only; the server
            // keeps it for a new account.
            givenName: credentials.givenName,
            familyName: credentials.familyName,
          ),
        SocialProvider.google => useCase.signInWithGoogle(
            idToken: credentials.idToken,
            email: credentials.email,
            countryCode: s.country.value,
          ),
      };
    } on Object catch (_) {
      // The use case reports failures as values; this is a bug or a platform
      // fault. Never surface the exception's text — say it failed and stop.
      if (mounted) setState(() => _error = s.strings.auth.social_failed);
      return;
    } finally {
      // Cleared even if the use case throws, so the buttons never stay inert.
      if (mounted) setState(() => _busy = null);
    }
    if (!mounted) return;

    result.fold(
      (signInResult) {
        switch (signInResult) {
          case SignInSuccess(:final isNewUser, :final linkedExisting):
            // The server keeps no account email for a social sign-up: show the
            // provider's address unless the account already has one.
            s.adoptProviderEmail(credentials.email);
            if (isNewUser) {
              // The provider hands the name over now (Apple only on the first
              // authorization) — prefill Personal details.
              s.setSocialName(givenName: credentials.givenName, familyName: credentials.familyName);
            }
            // Apple/Google signed in to the account its verified address
            // already uses, and the server linked it: an alert dialog over the
            // app says so.
            if (linkedExisting) {
              final linked = switch (provider) {
                SocialProvider.apple => LinkProvider.apple,
                SocialProvider.google => LinkProvider.google,
              };
              ref.read(linkNoticeProvider.notifier).show(linked, credentials.email);
            }
            // A returning account is offered its own backup; a new one has none.
            unawaited(enterAfterSignIn(context, ref, s, offerRestore: !isNewUser));
          case SignInLinkRequired(:final offer):
            unawaited(_link(s, provider, offer, credentials));
          case SignInLockout(:final session):
            final secsLeft = session.until.difference(DateTime.now()).inSeconds.clamp(0, 3600);
            setState(() => _error = s.strings.auth.auth_locked_retry(secsLeft.toString()));
        }
      },
      (failure) => setState(
        () => _error = switch (failure) {
          // Not offered (404: e.g. switched off for new accounts) or not in
          // this country (403 CountryDenied): point at email instead.
          NotFoundFailure() || GeofenceFailure() => s.strings.auth.social_unavailable,
          // The provider's token did not check out (401): try again.
          UnauthorizedFailure() => s.strings.auth.social_failed,
          _ => failure.message,
        },
      ),
    );
  }

  /// The provider's email already has a Balsm account: let them link it or
  /// start a separate one, then go where that choice leads.
  Future<void> _link(
    PatientAppState s,
    SocialProvider provider,
    AccountLinkOffer offer,
    SocialCredentials credentials,
  ) async {
    final exit = await showAccountLinkFlow(context, s, offer, providerEmail: credentials.email);
    if (!mounted) return;
    switch (exit) {
      case LinkExit.linked:
        s.adoptProviderEmail(offer.email ?? credentials.email);
        // Linked to an account that already existed: offer its backup.
        unawaited(enterAfterSignIn(context, ref, s, offerRestore: true));
      case LinkExit.separate:
        // A new account, the same path as any new Apple/Google account.
        s
          ..adoptProviderEmail(credentials.email)
          ..setSocialName(givenName: credentials.givenName, familyName: credentials.familyName);
        unawaited(enterAfterSignIn(context, ref, s));
      case LinkExit.restart:
        unawaited(_signIn(s, provider));
      case LinkExit.passwordSignIn:
        s
          ..setAuthIntent(AuthIntent.signIn)
          ..go(AppRoutes.phone);
      case LinkExit.cancel || null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // AppScope rebuilds on a flag change and the provider on a server answer,
    // so the buttons follow both.
    final s = AppScope.of(context);
    final providers = offeredSocialProviders(
      config: FlavorConfig.current,
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
      server: ref.watch(serverSocialProvidersProvider),
      appleFlag: flagAnswer(s.flags, AppFlags.signInApple),
      googleFlag: flagAnswer(s.flags, AppFlags.signInGoogle),
    );
    if (providers.isEmpty) return const SizedBox.shrink();

    final height = widget.compact ? 48.0 : 52.0;
    return Column(
      children: [
        ...providers.indexed.expand((e) {
          final (i, provider) = e;
          return [
            if (i > 0) const SizedBox(height: 10),
            SocialButton(
              brand: switch (provider) {
                SocialProvider.apple => SocialBrand.apple,
                SocialProvider.google => SocialBrand.google,
              },
              label: switch (provider) {
                SocialProvider.apple => s.strings.onboarding.w_apple,
                SocialProvider.google => s.strings.onboarding.w_google,
              },
              height: height,
              busy: _busy == provider,
              loadingLabel: s.strings.common.loading,
              onTap: _busy == null ? () => unawaited(_signIn(s, provider)) : null,
            ),
          ];
        }),
        const SizedBox(height: 14),
        OrDivider(label: s.strings.onboarding.w_or_email),
        if (_error case final error?) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              textAlign: TextAlign.center,
              style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
            ),
          ),
        ],
        SizedBox(height: widget.compact ? 18 : 14),
      ],
    );
  }
}
