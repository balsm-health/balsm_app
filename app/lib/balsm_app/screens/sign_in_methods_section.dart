import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../flags.dart';
import '../kit.dart';
import 'social_providers.dart';
import 'social_sign_in_block.dart' show kGoogleGSvg;

/// Account settings → "Sign-in methods": Email (info only), then Apple and
/// Google, each with Connect or Disconnect.
///
/// The Apple / Google rows follow [availableSocialProviders] (Apple on iOS
/// only, Google needs its client ids, both behind the `sign_in_apple` /
/// `sign_in_google` flags); with neither on offer there is nothing to connect,
/// so the section draws nothing. The list is read on open and redrawn from
/// every change's answer. Connect opens the provider sheet (backing out says
/// nothing); Disconnect asks first. The account's last method shows no
/// Disconnect, only why.
///
/// PHI constraint: never log tokens, nonces or emails.
class SignInMethodsSection extends ConsumerStatefulWidget {
  const SignInMethodsSection({super.key, required this.title});

  /// The section heading, drawn above the card by the host screen's style.
  final Widget title;

  @override
  ConsumerState<SignInMethodsSection> createState() => _SignInMethodsSectionState();
}

class _SignInMethodsSectionState extends ConsumerState<SignInMethodsSection> {
  List<SignInMethod>? _methods;
  bool _loadFailed = false;

  /// The provider whose request is running; its button is inert while set.
  SignInMethodProvider? _busy;
  String? _error;

  /// Whether the list has been asked for; it is read once something is on
  /// offer, so a build with no provider makes no request.
  bool _requested = false;

  Future<void> _load() async {
    setState(() => _loadFailed = false);
    final AppResult<List<SignInMethod>> result;
    try {
      result = await ref.read(signInMethodsUseCaseProvider).list();
    } on Object catch (_) {
      // No API wired (a device-only account) or a platform fault: offer a retry.
      if (mounted) setState(() => _loadFailed = true);
      return;
    }
    if (!mounted) return;
    result.fold(
      (methods) => setState(() => _methods = methods),
      (_) => setState(() => _loadFailed = true),
    );
  }

  SignInMethod? _find(SignInMethodProvider p) {
    for (final m in _methods ?? const <SignInMethod>[]) {
      if (m.provider == p) return m;
    }
    return null;
  }

  Future<void> _connect(PatientAppState s, SignInMethodProvider provider) async {
    if (_busy != null) return;
    setState(() {
      _busy = provider;
      _error = null;
    });
    try {
      final port = provider == SignInMethodProvider.apple
          ? ref.read(appleCredentialsPortProvider)
          : ref.read(googleCredentialsPortProvider);
      final credentials = await port.obtain();
      if (!mounted) return;
      switch (credentials) {
        case SocialCredentialsCancelled():
          return; // Backed out of the provider sheet — say nothing.
        case SocialCredentialsFailure():
          setState(() => _error = s.strings.auth.social_failed);
          return;
        case SocialCredentials():
          break;
      }
      final useCase = ref.read(signInMethodsUseCaseProvider);
      final result = provider == SignInMethodProvider.apple
          ? await useCase.connectApple(
              idToken: credentials.idToken,
              authorizationCode: credentials.authorizationCode,
              nonce: credentials.nonce,
            )
          : await useCase.connectGoogle(idToken: credentials.idToken);
      if (mounted) _apply(s, result);
    } on Object catch (_) {
      // Failures come back as values; this is a platform fault. Never show its text.
      if (mounted) setState(() => _error = s.strings.auth.social_failed);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _disconnect(PatientAppState s, SignInMethodProvider provider) async {
    if (_busy != null) return;
    final name = _name(s, provider);
    final p = s.strings.privacy;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.pv_signin_disconnect_title(name)),
        content: Text(p.pv_signin_disconnect_body(name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.strings.common.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(p.pv_signin_disconnect, style: const TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = provider;
      _error = null;
    });
    try {
      final result = await ref.read(signInMethodsUseCaseProvider).disconnect(provider);
      if (mounted) _apply(s, result);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _apply(PatientAppState s, AppResult<List<SignInMethod>> result) {
    result.fold(
      (methods) => setState(() => _methods = methods),
      (failure) {
        setState(
          () => _error = switch (failure) {
            // The use case's 409 messages name the rule (another account,
            // already connected, last method).
            ConflictFailure() => failure.message,
            UnauthorizedFailure() => s.strings.auth.social_failed,
            NotFoundFailure() => s.strings.auth.social_unavailable,
            // Anything else (network, server, a platform fault) says it failed
            // in the UI's language; a failure's own text may be English.
            _ => s.strings.auth.social_failed,
          },
        );
        // A 404 on disconnect (already gone) or a stale row: re-read the truth.
        if (failure is NotFoundFailure) unawaited(_load());
      },
    );
  }

  /// A row button announced with its provider ("Connect Google"), not just
  /// its visible verb.
  Widget _labelled(String label, VoidCallback? onTap, Widget button) => Semantics(
        label: label,
        button: true,
        enabled: onTap != null,
        onTap: onTap,
        excludeSemantics: true,
        child: button,
      );

  String _name(PatientAppState s, SignInMethodProvider p) => switch (p) {
        SignInMethodProvider.email => s.strings.privacy.pv_signin_email,
        SignInMethodProvider.apple => s.strings.privacy.pv_signin_apple,
        SignInMethodProvider.google => s.strings.privacy.pv_signin_google,
      };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final offered = availableSocialProviders(
      config: FlavorConfig.current,
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
      appleEnabled: s.flags.isOn(AppFlags.signInApple),
      googleEnabled: s.flags.isOn(AppFlags.signInGoogle),
    );
    // A device-only account has no server identity to list or change.
    if (s.accountMode == AccountMode.deviceOnly) return const SizedBox.shrink();
    if (!_requested) {
      _requested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load());
      });
    }

    // Providers already on the account show (to disconnect, no SDK needed)
    // even where this build cannot offer them; with nothing connected and
    // nothing on offer there is nothing to do here.
    final connectedSocial = [
      for (final m in _methods ?? const <SignInMethod>[])
        if (m.provider != SignInMethodProvider.email) m.provider,
    ];
    if (offered.isEmpty && connectedSocial.isEmpty) return const SizedBox.shrink();

    final p = s.strings.privacy;
    final Widget body;
    if (_loadFailed) {
      body = Semantics(
        button: true,
        child: InkWell(
          onTap: _load,
          child: Padding(
            padding: const EdgeInsetsDirectional.all(16),
            child: Text(p.pv_signin_load_failed, style: Typo.meta(ar: s.rtl)),
          ),
        ),
      );
    } else if (_methods == null) {
      body = const Padding(
        padding: EdgeInsetsDirectional.all(16),
        child: Center(child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    } else {
      final email = _find(SignInMethodProvider.email);
      final rows = <SignInMethodProvider>[
        if (email != null) SignInMethodProvider.email,
        if (offered.contains(SocialProvider.apple) || connectedSocial.contains(SignInMethodProvider.apple))
          SignInMethodProvider.apple,
        if (offered.contains(SocialProvider.google) || connectedSocial.contains(SignInMethodProvider.google))
          SignInMethodProvider.google,
      ];
      body = Column(
        children: [
          for (var i = 0; i < rows.length; i++) _row(s, rows[i], offered: offered, last: i == rows.length - 1),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.title,
        PCard(
          padding: EdgeInsets.zero,
          child: ClipRRect(borderRadius: BorderRadius.circular(AppRadii.lg), child: body),
        ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger)),
            ),
          ),
      ],
    );
  }

  Widget _row(
    PatientAppState s,
    SignInMethodProvider provider, {
    required List<SocialProvider> offered,
    required bool last,
  }) {
    final p = s.strings.privacy;
    final method = _find(provider);
    final connected = method != null;
    final busy = _busy == provider;
    final inert = _busy != null;
    final icon = switch (provider) {
      SignInMethodProvider.email => const Icon(LucideIcons.mail, size: 18, color: AppColors.textSecondary),
      SignInMethodProvider.apple => const Icon(LucideIcons.apple, size: 18, color: AppColors.textPrimary),
      SignInMethodProvider.google => SvgPicture.string(kGoogleGSvg, width: 18, height: 18),
    };
    final String detail;
    if (!connected) {
      detail = p.pv_signin_not_connected;
    } else if (!method.canDisconnect && provider != SignInMethodProvider.email) {
      detail = p.pv_signin_last;
    } else {
      detail = method.email ?? p.pv_signin_connected;
    }

    Widget? action;
    if (provider != SignInMethodProvider.email) {
      final canConnect = offered.contains(
        provider == SignInMethodProvider.apple ? SocialProvider.apple : SocialProvider.google,
      );
      if (!connected && canConnect) {
        action = _labelled(
          p.pv_signin_connect_a11y(_name(s, provider)),
          inert ? null : () => unawaited(_connect(s, provider)),
          PButton(
            p.pv_signin_connect,
            size: BtnSize.sm,
            variant: BtnVariant.secondary,
            ar: s.rtl,
            onTap: inert ? null : () => unawaited(_connect(s, provider)),
          ),
        );
      } else if (connected && method.canDisconnect) {
        action = _labelled(
          p.pv_signin_disconnect_a11y(_name(s, provider)),
          inert ? null : () => unawaited(_disconnect(s, provider)),
          PButton(
            p.pv_signin_disconnect,
            size: BtnSize.sm,
            variant: BtnVariant.ghost,
            ar: s.rtl,
            onTap: inert ? null : () => unawaited(_disconnect(s, provider)),
          ),
        );
      }
      if (busy) {
        action = Semantics(
          label: p.pv_signin_busy(_name(s, provider)),
          liveRegion: true,
          child: const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: AppColors.ink100))),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.ink50, borderRadius: BorderRadius.circular(AppRadii.md)),
            child: icon,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _name(s, provider),
                    style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    // An address reads left to right in Arabic too.
                    textDirection:
                        connected && method.email != null && detail == method.email ? TextDirection.ltr : null,
                    style: Typo.meta(ar: s.rtl),
                  ),
                ],
              ),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: 10),
            // PButton carries its own button semantics; the row's name precedes it.
            action,
          ],
        ],
      ),
    );
  }
}
