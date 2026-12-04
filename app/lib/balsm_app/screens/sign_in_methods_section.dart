import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../auth/server_social_providers.dart';
import '../flags.dart';
import '../kit.dart';
import 'add_email_password_sheet.dart';
import 'set_password_sheet.dart';
import 'social_providers.dart';
import 'social_sign_in_block.dart' show kGoogleGSvg;

/// Account details → "Connected accounts": Email & password, then Apple and
/// Google, each with Add/Connect or Remove.
///
/// The email row is always there: Add opens [showAddEmailPasswordSheet]
/// (address → emailed code → password) for an account that signs in with
/// Apple or Google only. An email identity without a password (a Google /
/// Apple sign-up gets one, `has_password: false`) offers Set password instead
/// of Remove ([showSetPasswordSheet]); success re-reads the list. A server that
/// does not send `has_password` gets today's row.
/// The Apple / Google rows follow [offeredSocialProviders], the same rule as
/// the sign-in screens (platform, the server's switch, the flag brake);
/// opening the section asks the server again. With neither on offer there is
/// nothing to connect, so the section draws nothing and the list is not
/// requested. Otherwise it is read once something is on offer and redrawn
/// from every change's answer. Connect opens the provider sheet (backing out says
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

  @override
  void initState() {
    super.initState();
    // Account details: re-read the server's provider switch.
    unawaited(ref.read(serverSocialProvidersProvider.notifier).refresh());
  }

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
            child: Text(s.strings.profile.conn_remove, style: const TextStyle(color: AppColors.danger)),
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

  Future<void> _addEmail() async {
    if (_busy != null) return;
    setState(() => _error = null);
    final methods = await showAddEmailPasswordSheet(context);
    if (methods != null && mounted) setState(() => _methods = methods);
  }

  Future<void> _setPassword(PatientAppState s) async {
    if (_busy != null) return;
    final set = await showSetPasswordSheet(context);
    if (set != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.strings.privacy.pv_set_pw_done)));
    // POST /auth/password answers no identities: redraw from a fresh read.
    await _load();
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
        SignInMethodProvider.email => s.strings.privacy.pv_signin_email_password,
        SignInMethodProvider.apple => s.strings.profile.conn_apple,
        SignInMethodProvider.google => s.strings.profile.conn_google,
      };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final offered = offeredSocialProviders(
      config: FlavorConfig.current,
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
      server: ref.watch(serverSocialProvidersProvider),
      appleFlag: flagAnswer(s.flags, AppFlags.signInApple),
      googleFlag: flagAnswer(s.flags, AppFlags.signInGoogle),
    );
    // A device-only account has no server identity to list or change, and
    // with nothing on offer there is nothing to connect: no section, no GET.
    if (s.accountMode == AccountMode.deviceOnly || offered.isEmpty) return const SizedBox.shrink();
    if (!_requested) {
      _requested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load());
      });
    }

    // A provider already on the account shows (to disconnect, no SDK needed)
    // even where this build cannot offer it.
    final connectedSocial = [
      for (final m in _methods ?? const <SignInMethod>[])
        if (m.provider != SignInMethodProvider.email) m.provider,
    ];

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
      final rows = <SignInMethodProvider>[
        SignInMethodProvider.email,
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
        // home.jsx "Connected accounts" card.
        Container(
          margin: const EdgeInsetsDirectional.only(bottom: 4),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.sm,
          ),
          clipBehavior: Clip.antiAlias,
          child: body,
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

  /// One home.jsx connected-account row: brand tile, name, a mint
  /// "Connected" line when linked, and Connect (soft) / Remove (secondary).
  Widget _row(
    PatientAppState s,
    SignInMethodProvider provider, {
    required List<SocialProvider> offered,
    required bool last,
  }) {
    final p = s.strings.privacy;
    final apple = provider == SignInMethodProvider.apple;
    final email = provider == SignInMethodProvider.email;
    final method = _find(provider);
    final connected = method != null;
    final inert = _busy != null;
    final name = _name(s, provider);
    final canConnect = email || offered.contains(apple ? SocialProvider.apple : SocialProvider.google);

    Widget? action;
    if (_busy == provider) {
      action = Semantics(
        label: p.pv_signin_busy(name),
        liveRegion: true,
        child: const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    } else if (!connected && canConnect) {
      final onTap = inert ? null : () => unawaited(email ? _addEmail() : _connect(s, provider));
      action = _labelled(
        email ? p.pv_signin_add_a11y : p.pv_signin_connect_a11y(name),
        onTap,
        PButton(
          email ? p.pv_signin_add : s.strings.profile.conn_connect,
          variant: BtnVariant.soft,
          size: BtnSize.sm,
          accent: s.accent,
          ar: s.rtl,
          onTap: onTap,
        ),
      );
    } else if (email && connected && method.hasPassword == false) {
      final onTap = inert ? null : () => unawaited(_setPassword(s));
      action = _labelled(
        p.pv_signin_set_pw_a11y,
        onTap,
        PButton(
          p.pv_signin_set_pw,
          variant: BtnVariant.soft,
          size: BtnSize.sm,
          accent: s.accent,
          ar: s.rtl,
          onTap: onTap,
        ),
      );
    } else if (connected && method.canDisconnect) {
      final onTap = inert ? null : () => unawaited(_disconnect(s, provider));
      action = _labelled(
        p.pv_signin_disconnect_a11y(name),
        onTap,
        PButton(
          s.strings.profile.conn_remove,
          variant: BtnVariant.secondary,
          size: BtnSize.sm,
          accent: s.accent,
          ar: s.rtl,
          onTap: onTap,
        ),
      );
    }

    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: AppColors.ink100))),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: apple ? AppColors.nearBlack : AppColors.white,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: apple ? null : Border.all(color: AppColors.ink100),
            ),
            child: switch (provider) {
              SignInMethodProvider.apple => const Icon(Icons.apple, size: 20, color: AppColors.white),
              SignInMethodProvider.google => SvgPicture.string(kGoogleGSvg, width: 18, height: 18),
              SignInMethodProvider.email => const Icon(LucideIcons.mail, size: 18, color: AppColors.textPrimary),
            },
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  if (connected) ...[
                    const SizedBox(height: 2),
                    if (method.canDisconnect)
                      Row(
                        children: [
                          const Icon(LucideIcons.checkCircle, size: 12, color: AppColors.hueMint600),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              s.strings.profile.conn_primary,
                              style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.hueMint600),
                            ),
                          ),
                        ],
                      )
                    else
                      // The account's only way in: no Remove, only why.
                      Text(p.pv_signin_last, style: Typo.meta(ar: s.rtl)),
                  ],
                ],
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(width: 10), action],
        ],
      ),
    );
  }
}
