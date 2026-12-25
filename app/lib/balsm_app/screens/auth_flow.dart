import 'dart:async';

import 'package:account/account.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../assets.dart';
import '../auth/auth_flow_controllers.dart';
import '../auth/go_online_controller.dart';
import '../auth/handle_check_controller.dart';
import '../auth/profile_setup_draft.dart';
import '../dev/shake_to_dev_config.dart';
import '../kit.dart';
import '../responsive.dart';
import '../routes.dart';
import '../widgets/auth_fields.dart';
import '../widgets/language_pill.dart';
import '../widgets/legal_sheet.dart';
import '../widgets/more_below.dart';
import 'a11y_announce.dart';
import 'device_only_detect.dart';
import 'remove_device_account.dart';
import 'restore_after_sign_in.dart';
import 'restore_flow.dart';
import 'social_sign_in_block.dart';
import 'walkthrough_screen.dart';

// A step dot growing into the active pill.
const _stepDotAnimation = Duration(milliseconds: 250);

/// Routes the auth flow by `state.route`.
class AuthRouter extends StatelessWidget {
  const AuthRouter({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return switch (s.route) {
      AppRoutes.walkthrough => const WalkthroughScreen(),
      AppRoutes.phone => const _PhoneScreen(),
      AppRoutes.otp => const _OtpScreen(),
      AppRoutes.profileSetup => const _ProfileSetupScreen(),
      AppRoutes.unlock => const _UnlockScreen(),
      AppRoutes.mergeOrDiscard => const _MergeOrDiscardScreen(),
      _ => const _WelcomeScreen(),
    };
  }
}

// ── Welcome ──────────────────────────────────────────────────
/// Sign in · Create account · Use on this device only. A backup is restored
/// after signing in (the account's own backup is offered then), or on the
/// "Account on this device" setup that "Use on this device only" opens; the
/// only restore entry here is the card that finishes a restore cut short.
/// The height the welcome screen's page and trust strip need with their
/// designed gaps and the smallest logo that suits them.
const double _kWelcomeRoomy = 760;

class _WelcomeScreen extends ConsumerStatefulWidget {
  const _WelcomeScreen();
  @override
  ConsumerState<_WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<_WelcomeScreen> {
  /// Whether a restore cut short is to be finished ([restoreOfferFor]);
  /// asked when the screen opens and again when a restore flow closes.
  late final _offer = ValueNotifier<Future<RestoreOffer>>(_ask());

  Future<RestoreOffer> _ask() => restoreOfferFor(ref, prefs: AppScope.of(context).backup);

  @override
  void dispose() {
    _offer.dispose();
    super.dispose();
  }

  void _start(PatientAppState s, AuthIntent intent) {
    s
      ..setAuthIntent(intent)
      ..go(AppRoutes.phone);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // What the screen really has, less the status bar and the home indicator.
    // Tighter gaps below 860; the lockup itself takes what is left over
    // ([_Lockup]).
    final short = MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).vertical < 860;
    // At large text the trust strip and the corner language pill take the
    // space the title and the sign-up buttons need: the strip goes into the
    // scroll, after the buttons, and the pill heads the scroll instead of
    // floating over it, so nothing scrolls under it. At the designed size both stay as drawn.
    final large = BalsmWindow.isLargeText(context);
    Widget trust({required bool tight}) => Padding(
          padding: EdgeInsetsDirectional.fromSTEB(large ? 0 : 24, 0, large ? 0 : 24, tight ? 8 : 22),
          // A Wrap, not a Row: on a small phone or at large text
          // the three go onto as many lines as they need.
          child: Wrap(
            key: const Key('welcomeTrust'),
            alignment: WrapAlignment.center,
            // Labels are translated and wrap to different line counts;
            // top alignment keeps the three icons on one baseline.
            spacing: 22,
            runSpacing: 12,
            children: [
              _Trust(s, LucideIcons.smartphone, s.strings.settings.trust_device),
              _Trust(s, LucideIcons.lock, s.strings.settings.trust_private),
              _Trust(s, LucideIcons.cloudOff, s.strings.settings.trust_offline),
            ],
          ),
        );
    return BalsmWelcomeBackground(
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: ContentColumn(
                maxWidth: 440,
                maxHeight: kContentBlockMaxHeight,
                child: Column(
                  children: [
                    // `.wbody { margin-top: auto }` — lockup + CTAs sit on the cream
                    // fade; watercolor fills the space above.
                    // `.wbody { margin-top: auto }` with a safety valve. The 168px
                    // lockup, the Apple and Google buttons and an error line together
                    // overflow a 402x900 viewport: the lockup gives up height first,
                    // then the page scrolls, from its top, so the logo is never the
                    // part that is cut off.
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          // A short phone (iPhone SE, the minis) at the designed
                          // text size: the gaps close up so every way in is on
                          // screen, and the logo takes what they leave.
                          final tight = !large && box.maxHeight < _kWelcomeRoomy;
                          return Column(
                            children: [
                              Expanded(
                                child: MoreBelow(
                                  child: CustomScrollView(
                                    slivers: [
                                      SliverFillRemaining(
                                        hasScrollBody: false,
                                        child: Padding(
                                          // `.wbody { padding-bottom: 36px }`, trimmed on a short phone
                                          // so the block sits down by the trust row, not high above it.
                                          padding:
                                              EdgeInsetsDirectional.fromSTEB(28, 0, 28, tight ? 8 : (short ? 20 : 36)),
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.end,
                                            children: [
                                              if (large)
                                                const Padding(
                                                  padding: EdgeInsetsDirectional.fromSTEB(0, 12, 0, 12),
                                                  // A Row, not an Align: the pill fills a bounded width.
                                                  child: Row(
                                                    mainAxisAlignment: MainAxisAlignment.end,
                                                    children: [LanguagePill()],
                                                  ),
                                                ),
                                              Flexible(child: _Lockup(min: tight ? 48 : 88)),
                                              SizedBox(height: tight ? 8 : (short ? 18 : 26)),
                                              _SteadyLines(
                                                lines: 2,
                                                style: Typo.display(ar: s.rtl),
                                                child: Text(
                                                  s.strings.onboarding.w_title,
                                                  textAlign: TextAlign.center,
                                                  style: Typo.display(ar: s.rtl),
                                                ),
                                              ),
                                              SizedBox(height: tight ? 8 : 14),
                                              // `.wsub { max-width: 34ch }` — hold the sub to a comfortable
                                              // measure instead of the full 28px-gutter width. 34ch against
                                              // the 16px body face is ~326 logical px.
                                              ConstrainedBox(
                                                constraints: const BoxConstraints(maxWidth: 326),
                                                child: _SteadyLines(
                                                  lines: 3,
                                                  style: Typo.bodyOf(context, ar: s.rtl),
                                                  child: Text(
                                                    s.strings.onboarding.w_sub,
                                                    textAlign: TextAlign.center,
                                                    style: Typo.body(ar: s.rtl)
                                                        .copyWith(color: ContrastPalette.of(context).textSecondary),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(height: tight ? 14 : 30),
                                              // Only a restore cut short is finished from here.
                                              _ResumeRestoreEntry(offer: _offer, onOpened: () => _offer.value = _ask()),
                                              // auth.jsx WelcomeScreen: Apple and Google first, then "or
                                              // with email". Nothing, and no space, where no provider is
                                              // offered.
                                              SocialSignInBlock(compact: tight),
                                              // One button per way in, so the next screen knows whether it
                                              // registers, signs in or creates a device-only account.
                                              PButton(
                                                s.strings.onboarding.w_create,
                                                large: true,
                                                block: true,
                                                accent: s.accent,
                                                ar: s.rtl,
                                                onTap: () => _start(s, AuthIntent.signUp),
                                              ),
                                              SizedBox(height: tight ? 8 : 10),
                                              PButton(
                                                s.strings.onboarding.w_signin,
                                                variant: BtnVariant.secondary,
                                                large: true,
                                                block: true,
                                                accent: s.accent,
                                                ar: s.rtl,
                                                onTap: () => _start(s, AuthIntent.signIn),
                                              ),
                                              SizedBox(height: tight ? 8 : 10),
                                              Semantics(
                                                identifier: 'welcome.deviceOnly',
                                                container: true,
                                                child: PButton(
                                                  s.strings.onboarding.w_device,
                                                  icon: LucideIcons.smartphone,
                                                  variant: BtnVariant.ghost,
                                                  size: BtnSize.md,
                                                  block: true,
                                                  accent: s.accent,
                                                  ar: s.rtl,
                                                  // Straight to "Account on this device": a backup is
                                                  // looked for quietly there (`BkDeviceEntry`).
                                                  onTap: () => _start(s, AuthIntent.deviceOnly),
                                                ),
                                              ),
                                              SizedBox(height: tight ? 4 : 16),
                                              if (large) ...[const SizedBox(height: 8), trust(tight: false)],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (!large) trust(tight: tight),
                            ],
                          );
                        },
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Dev Config, reachable before anyone signs in. The shake gesture
                        // opens the same screen, but a shake is not available on a
                        // simulator and not discoverable on a device, and the server this
                        // build talks to is the first thing that goes wrong. Never in
                        // prod: `serverSwitchingEnabled` is dev + staging only.
                        // Only where a shake can't reach Dev Config: emulators,
                        // simulators, desktop and web. A real phone or tablet shakes,
                        // and the pill there is clutter (hidden while the check runs).
                        if (FlavorConfig.current.serverSwitchingEnabled && ref.watch(canShakeProvider).value == false)
                          const _DevConfigPill(),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ),
            // auth.jsx WelcomeScreen: the language switch rides the top end
            // corner, a light pill over the watercolour.
            if (!large) const PositionedDirectional(top: 12, end: 16, child: LanguagePill()),
          ],
        ),
      ),
    );
  }
}

/// The welcome screen's logo: 168 as designed, less where the rest of the
/// column leaves less, never under [min].
class _Lockup extends StatelessWidget {
  const _Lockup({required this.min});
  final double min;

  static const double _max = 168;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _max, maxHeight: _max),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The height the column counts on; the picture fills what it gets.
            SizedBox(height: min),
            Positioned.fill(child: SvgPicture.asset(Assets.brand_logo_vertical)),
          ],
        ),
      );
}

/// Carries on after a restore with no account on the phone: signs in to
/// the backup's online account (its email filled in), or enters the
/// restored device-only account. Nothing for any other ending.
Future<void> _followRestoreExit(BuildContext context, WidgetRef ref, PatientAppState s, RestoreExit? exit) async {
  switch (exit) {
    case RestoreExitSignIn(:final email):
      s
        ..setAuthIntent(AuthIntent.signIn)
        ..setAuthContact(method: AuthMethod.email, email: email)
        ..go(AppRoutes.phone);
    case RestoreExitDeviceOnly():
      s.setAccountMode(AccountMode.deviceOnly);
      await enterAfterSignIn(context, ref, s);
    case RestoreExitDone() || RestoreExitFresh() || null:
      break;
  }
}

/// "Finish restoring" on the welcome screen: a restore cut short (its
/// database is in place but files are missing) or a restored account still to
/// set up. Nothing, and no space, otherwise: a new restore starts from
/// signing in or from "Use on this device only".
class _ResumeRestoreEntry extends ConsumerWidget {
  const _ResumeRestoreEntry({required this.offer, required this.onOpened});

  final ValueListenable<Future<RestoreOffer>> offer;

  /// The flow closed: ask again what to offer.
  final VoidCallback onOpened;

  Future<void> _open(BuildContext context, WidgetRef ref, PatientAppState s) async {
    final exit = await openRestoreFlow(context);
    if (!context.mounted) return;
    onOpened();
    await _followRestoreExit(context, ref, s, exit);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    return ValueListenableBuilder<Future<RestoreOffer>>(
      valueListenable: offer,
      builder: (context, offer, _) => FutureBuilder<RestoreOffer>(
        future: offer,
        builder: (context, snap) => snap.data == RestoreOffer.finish
            ? Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 10),
                child: RestoreResumeCard(s: s, onResume: () => unawaited(_open(context, ref, s))),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

/// Opens Dev Config from the welcome screen, labelled with the server this
/// build is actually talking to.
///
/// The host rather than the preset name: "Local" reads the same whether it
/// resolved to this machine, to an emulator's host alias, or to nothing at
/// all, and which one it is decides whether anything works. Shown only where
/// the server can be switched — dev and staging — so it never reaches a
/// patient.
///
/// Dev Config can repoint the client while this pill shows where it points.
/// [BalsmApiController] changes its client's base URL in place, so watching
/// the provider does not hear it: the pill rebuilds itself once Dev Config
/// closes (and only itself, not the whole welcome screen).
class _DevConfigPill extends ConsumerStatefulWidget {
  const _DevConfigPill();

  @override
  ConsumerState<_DevConfigPill> createState() => _DevConfigPillState();
}

class _DevConfigPillState extends ConsumerState<_DevConfigPill> {
  Future<void> _open() async {
    await openDevConfig(context);
    if (!mounted) return;
    // View refresh only: re-reads the base URL the controller just changed.
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // The live client where there is one, the configured default where there
    // is not: a widget test or a docshots run builds this screen in a scope
    // that never overrode the controller, and a dev affordance must not be
    // what takes the welcome screen down.
    String base;
    try {
      base = ref.watch(balsmApiControllerProvider).client.baseUrl;
    } on Object catch (_) {
      base = FlavorConfig.current.defaultServer.apiBaseUrl;
    }
    final url = Uri.tryParse(base);
    final label = url == null || url.host.isEmpty ? '?' : (url.hasPort ? '${url.host}:${url.port}' : url.host);

    return Semantics(
      button: true,
      label: 'Dev config',
      child: MinTapTarget(
        child: Pressable(
          onTap: _open,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.scrim,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: AppColors.white30),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.wrench, size: 16, color: AppColors.white),
                const SizedBox(width: 7),
                // Narrow enough to sit beside the language pill on a 402px screen;
                // a long staging host ellipsises rather than overflowing the row.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 132),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Typo.bodySm().copyWith(fontWeight: FontWeight.w700, color: AppColors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Auth header with step dots ───────────────────────────────
class _AuthHeader extends StatelessWidget {
  const _AuthHeader({required this.onBack, this.step, this.total = 3});
  final VoidCallback onBack;

  /// 1-based; null shows no dots (sign-in and device-only are one step).
  final int? step;
  final int total;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 20, 12),
      child: Row(
        children: [
          RoundBtn(icon: backArrow(context), semanticLabel: s.strings.common.a11y_back, onTap: onBack),
          const Spacer(),
          if (step case final step?)
            Row(
              children: [
                ...List.generate(
                  total,
                  (i) => AnimatedContainer(
                    duration: _stepDotAnimation,
                    margin: const EdgeInsetsDirectional.only(start: 4),
                    width: i == step - 1 ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i <= step - 1 ? s.accent.main : AppColors.ink200,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ── Under-18 soft block ──────────────────────────────────────
// Destination when the fail-closed age gate rejects (< 18). Prototype-native
// styling (kit widgets / tokens) so it matches the rest of the auth flow; the
// real module's screen uses the core design system, so we mirror it here. Pushed
// as a route — its back/CTA simply return to the sign-up step. No session is
// ever created for an under-18 user.
class _UnderEighteenScreen extends StatelessWidget {
  const _UnderEighteenScreen();
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: ContentColumn(
          maxWidth: 440,
          maxHeight: kContentBlockMaxHeight,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 20, 12),
                child: Row(
                  children: [
                    RoundBtn(
                      icon: backArrow(context),
                      semanticLabel: s.strings.common.a11y_back,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: s.accent.bg, shape: BoxShape.circle),
                      child: Icon(
                        LucideIcons.shieldAlert,
                        size: 38,
                        color: ContrastPalette.of(context).accent(s.accent).main,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      s.strings.settings.na_not_available,
                      textAlign: TextAlign.center,
                      style: Typo.display(ar: s.rtl),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.strings.onboarding.age_gate_body,
                      textAlign: TextAlign.center,
                      style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
                    ),
                    const SizedBox(height: 28),
                    PButton(
                      s.strings.settings.na_notify_me,
                      large: true,
                      block: true,
                      accent: s.accent,
                      ar: s.rtl,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(height: 8),
                    // G6 / SC-011a: a hard-blocking screen must expose a no-auth
                    // support channel + the public status page. Opens the in-app
                    // PUBLIC status page (`{BASE_URL}/status`), which carries the
                    // mailto support link — reachable in ≤2 taps, no auth.
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          settings: const RouteSettings(name: 'status'),
                          builder: (_) => const StatusScreen(),
                        ),
                      ),
                      icon: const Icon(LucideIcons.lifeBuoy, size: 18),
                      label: Text(s.strings.settings.na_status_support),
                    ),
                  ],
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Email + password ─────────────────────────────────────────
// Claude Design auth.jsx `PhoneScreen` (basic auth). Which Welcome button led
// here decides the screen ([PatientAppState.authIntent]):
//   sign up      email + new password → a code confirms the email → password set
//   sign in      email + password
//   device only  email + lock password, created on this device, no code
// The patient switches between sign up and sign in with the link at the foot.

class _PhoneScreen extends ConsumerStatefulWidget {
  const _PhoneScreen();
  @override
  ConsumerState<_PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<_PhoneScreen> {
  // View state only: text controllers + visibility toggle. Submit flow lives
  // in [CredentialsController].
  final ctrl = TextEditingController();
  final pwCtrl = TextEditingController();

  AuthIntent get _intent => AppScope.of(context).authIntent;
  bool get _device => _intent == AuthIntent.deviceOnly;
  bool get _signUp => _intent == AuthIntent.signUp;

  bool _seeded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    // Coming back from the code step — the code never arrived, or it went to a
    // mistyped address — should not mean retyping both fields. A blank password
    // box invites a different password, which then fails for a new reason.
    // Cleared for real on sign-out and once a verified code has consumed it.
    final s = AppScope.of(context);
    ctrl.text = s.authEmail;
    pwCtrl.text = s.authPassword ?? '';
    if (_device) _detection = _detect(s);
  }

  /// "Account on this device": the quiet look for a backup as the screen
  /// opens (iPhone: iCloud; Android looks at nothing). Null on the other
  /// forms. Never fails: see [detectDeviceOnlyBackup].
  Future<DeviceOnlyDetection>? _detection;

  Future<DeviceOnlyDetection> _detect(PatientAppState s) async {
    // The card's date is the account module's formatting, in the app's
    // language (Arabic is a deferred library).
    final (found, _) = await (
      detectDeviceOnlyBackup(ref.read(deviceOnlyBackupDetectorProvider)),
      accountStrings.loadFor(Locale(s.lang.value)).then<void>((_) {}, onError: (Object _) {}),
    ).wait;
    return found;
  }

  bool _showPw = false;

  /// The error line under the fields. [AuthErrorKind.failed] only comes from
  /// the device-only create (a generic retry prompt, never the exception).
  String? _errorText(PatientAppState s, AuthError? e) => switch (e) {
        null => null,
        AuthError(kind: AuthErrorKind.lockout, :final lockoutSecs) => s.strings.auth.auth_locked_retry(
            lockoutSecs.toString(),
          ),
        AuthError(kind: AuthErrorKind.invalidCredentials) => s.strings.auth.pw_invalid_creds,
        AuthError(kind: AuthErrorKind.emailRegistered) => s.strings.auth.signup_email_registered,
        AuthError(kind: AuthErrorKind.server, :final message) => message,
        _ => s.strings.auth.device_create_failed,
      };

  @override
  void dispose() {
    ctrl.dispose();
    pwCtrl.dispose();
    super.dispose();
  }

  // D5: 8 characters minimum in every mode — the design says 6, but an
  // offline password can never be server-side rate-limited, so the product
  // owner raised the floor for everyone, not just device-only.
  bool get ok {
    final emailOk = isPlausibleEmail(ctrl.text);
    return emailOk && pwCtrl.text.length >= OfflineAccountService.minPasswordLength;
  }

  /// Why Continue is disabled, first unmet rule first; null when nothing is
  /// missing.
  String? _blockedReason(PatientAppState s) {
    if (!isPlausibleEmail(ctrl.text)) return s.strings.auth.a11y_need_email;
    if (pwCtrl.text.length < OfflineAccountService.minPasswordLength) {
      return s.strings.auth.a11y_need_password('${OfflineAccountService.minPasswordLength}');
    }
    return null;
  }

  bool get _busy => ref.read(credentialsControllerProvider).submitting;

  void _showForgotPassword(String email) {
    final s = AppScope.of(context);
    unawaited(
      showAppSheet<void>(
        context,
        name: 'auth/forgot_password',
        builder: (_) => _ForgotPasswordSheet(initialEmail: email, s: s),
      ),
    );
  }

  /// Sign up ⇄ sign in, keeping what was typed.
  void _switchTo(PatientAppState s, AuthIntent intent) {
    if (_busy) return;
    // Rebuilding the controller clears a stale error from the other mode.
    ref.invalidate(credentialsControllerProvider);
    s.setAuthIntent(intent);
  }

  void _submit(PatientAppState s) {
    if (!ok || _busy) return;
    switch (_intent) {
      case AuthIntent.signIn:
        unawaited(_signIn(s));
      case AuthIntent.signUp:
        unawaited(_register(s));
      case AuthIntent.deviceOnly:
        unawaited(_createOnDevice(s));
    }
  }

  Future<void> _signIn(PatientAppState s) async {
    final address = ctrl.text.trim();
    final controller = ref.read(credentialsControllerProvider.notifier);

    final signedIn = await controller.signIn(email: address, password: pwCtrl.text);
    if (!mounted) return;
    if (signedIn) {
      // Credentials are proven good — this is what raises the platform
      // "Save password?" prompt. Nothing before this point should, or a
      // typo gets offered to the keychain.
      TextInput.finishAutofillContext();
      s.setAuthContact(method: AuthMethod.email, email: address);
      unawaited(enterAfterSignIn(context, ref, s, offerRestore: true));
      return;
    }

    // Nothing proven: never offer the typed password to the keychain.
    TextInput.finishAutofillContext(shouldSave: false);

    // Felt, not only shown. The message is visible and announced to a screen
    // reader; a patient who is deaf and not using one has neither a sound nor
    // speech, and a buzz says "that did not work" without their having to be
    // looking at the one line where it says so.
    unawaited(HapticFeedback.heavyImpact());

    // The refusal never says whether the address has an account — the server
    // does not tell the app, so the error reads the same either way, and the
    // "New to Balsm?" line below is always there for a newcomer.
  }

  /// Sign up: send the code that confirms the email, then move to the code
  /// step. The password waits in memory until the code proves the address.
  ///
  /// The server normally sends the code whether or not the address already
  /// has an account and never says which; a code for an existing account
  /// signs in to it, and the code step then asks whether to adopt the new
  /// password. While the server holds sign-up strict (email quota or abuse)
  /// it answers "already registered" instead, shown under the field, with the
  /// sign-in link right below.
  Future<void> _register(PatientAppState s) async {
    final address = ctrl.text.trim();
    final sent = await ref
        .read(credentialsControllerProvider.notifier)
        .requestSignupOtp(email: address, countryCode: s.country.value);
    if (!mounted || !sent) return;
    s
      ..setAuthContact(method: AuthMethod.email, email: address)
      // Held only for the length of the flow: if the code proves a NEW account
      // it becomes that account's password, and if it proves an existing one the
      // patient is asked whether to adopt it. Cleared either way.
      ..authPassword = pwCtrl.text
      ..go(AppRoutes.otp);
  }

  /// Device-only path: no network round-trip, no OTP. Creates the account
  /// entirely on-device, then runs the same disclosure gate everyone else
  /// goes through — while device-only, the disclosure API call is refused
  /// locally by the interceptor and tolerated; acceptance is stored on-device.
  Future<void> _createOnDevice(PatientAppState s) async {
    await ref.read(credentialsControllerProvider.notifier).createOnDevice(
          email: ctrl.text.trim(),
          password: pwCtrl.text,
          enter: () async {
            if (!mounted) return;
            s.setAccountMode(AccountMode.deviceOnly);
            TextInput.finishAutofillContext();
            await enterAfterSignIn(context, ref, s);
          },
        );
  }

  /// A restore with no account on the phone, from the device-only setup:
  /// the iCloud backups [found] quietly (the card's "Restore my journal"),
  /// or a look in [target] (the link: Google Drive; null on an iPhone whose
  /// iCloud could not be looked at, which asks where to look). Skipping,
  /// starting fresh or Back comes back to this form.
  Future<void> _restoreFromSetup(PatientAppState s, {BackupTarget? target, List<BackupCandidate>? found}) async {
    final exit = await openRestoreFlow(context, deviceOnlySetup: true, target: target, found: found);
    if (!mounted) return;
    if (exit case RestoreExitSignIn(:final email)) {
      // Same screen, now signing in: its fields were seeded for setup.
      ref.invalidate(credentialsControllerProvider);
      ctrl.text = email;
      pwCtrl.clear();
    }
    await _followRestoreExit(context, ref, s, exit);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final a = s.strings.auth;
    final cred = ref.watch(credentialsControllerProvider);
    final busy = cred.submitting;
    final error = _errorText(s, cred.error);
    // Once something is typed, say in words what the disabled button waits for.
    final waitingFor = error != null || busy || (ctrl.text.isEmpty && pwCtrl.text.isEmpty) ? null : _blockedReason(s);
    final (title, help, cta) = switch (s.authIntent) {
      AuthIntent.signUp => (a.signup_title, a.signup_help, a.signup_send),
      AuthIntent.signIn => (a.signin_title, a.signin_help, busy ? a.pw_signing_in : a.pw_signin),
      AuthIntent.deviceOnly => (a.device_title, a.device_help, a.device_create),
    };
    // Pinned under the form as designed; at large text it scrolls with the
    // form instead, or it would cover most of a small phone's screen.
    final large = BalsmWindow.isLargeText(context);
    final actions = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(large ? 0 : 24, 14, large ? 0 : 24, 24),
      child: Column(
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LiveMessage(
                message: error,
                assertive: true,
                child: Text(
                  error,
                  textAlign: TextAlign.center,
                  style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          if (waitingFor != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                waitingFor,
                textAlign: TextAlign.center,
                style: Typo.meta(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
              ),
            ),
          Opacity(
            opacity: ok && !busy ? 1 : 0.4,
            child: PButton(
              cta,
              large: true,
              block: true,
              accent: s.accent,
              ar: s.rtl,
              onTap: ok && !busy ? () => _submit(s) : null,
              // A screen reader hears what the button waits for.
              blockedReason: busy ? null : _blockedReason(s),
            ),
          ),
          const SizedBox(height: 8),
          switch (s.authIntent) {
            AuthIntent.signUp => _SwitchLine(
                prompt: a.have_account,
                action: a.pw_signin,
                onTap: busy ? null : () => _switchTo(s, AuthIntent.signIn),
              ),
            AuthIntent.signIn => _SwitchLine(
                prompt: a.new_here,
                action: a.create_account,
                onTap: busy ? null : () => _switchTo(s, AuthIntent.signUp),
              ),
            AuthIntent.deviceOnly => deviceOnlyRestoreLinkShown(s.backup)
                ? FutureBuilder<DeviceOnlyDetection>(
                    future: _detection,
                    builder: (context, snap) => _RestoreLink(
                      // With iCloud's backup above, the link is for Google Drive.
                      label: snap.data is ICloudBackupsDetected
                          ? s.strings.restore.setup_drive_link
                          : s.strings.restore.setup_restore_link,
                      onTap:
                          busy ? null : () => unawaited(_restoreFromSetup(s, target: deviceOnlyLinkTarget(snap.data))),
                    ),
                  )
                : const SizedBox.shrink(),
          },
          if (s.authIntent != AuthIntent.signIn) ...[const SizedBox(height: 8), TermsLine(s: s)],
        ],
      ),
    );
    return ColoredBox(
      color: AppColors.cream50,
      // Groups the email and password fields into one credential set, so the
      // platform manager saves them as a pair rather than two loose values.
      child: AutofillGroup(
        child: SafeArea(
          child: ContentColumn(
            maxWidth: 440,
            maxHeight: kContentBlockMaxHeight,
            child: Column(
              children: [
                // Sign up is two steps (this, then the code); the others are one.
                _AuthHeader(onBack: () => s.go(AppRoutes.welcome), step: _signUp ? 1 : null, total: 2),
                Expanded(
                  child: MoreBelow(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 8),
                          Text(title, style: Typo.title(ar: s.rtl)),
                          const SizedBox(height: 8),
                          Text(help, style: Typo.bodyOf(context, ar: s.rtl)),
                          const SizedBox(height: 24),
                          // auth.jsx PhoneScreen: the providers above the email field,
                          // for an account that lives on the server (not device-only).
                          if (!_device) const SocialSignInBlock(compact: true),
                          // A backup found in iCloud sits above the form; nothing
                          // shows while looking or when nothing is found.
                          if (_device)
                            FutureBuilder<DeviceOnlyDetection>(
                              future: _detection,
                              builder: (context, snap) => switch (snap.data) {
                                ICloudBackupsDetected(:final found) => DeviceOnlyFoundCard(
                                    s: s,
                                    newest: found.first,
                                    onRestore: busy
                                        ? null
                                        : () => unawaited(
                                              _restoreFromSetup(s, target: BackupTarget.icloud, found: found),
                                            ),
                                  ),
                                _ => const SizedBox.shrink(),
                              },
                            ),
                          _Label(s.strings.emergency.em_label, ar: s.rtl),
                          const SizedBox(height: 8),
                          AuthInput(
                            controller: ctrl,
                            semanticsLabel: s.strings.emergency.em_label,
                            id: 'emailField',
                            hint: s.strings.emergency.em_ph,
                            keyboard: TextInputType.emailAddress,
                            forceLtr: true,
                            accent: s.accent,
                            autofillHints: const [AutofillHints.username, AutofillHints.email],
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 16),
                          // The label and the link share a line while they fit,
                          // and take one each when large text makes them wide.
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _Label(_device ? a.device_pw_label : a.pw_label, ar: s.rtl),
                                // Sign in only: a new account has no password to forget yet,
                                // and a device-only account has no server-side record to
                                // recover one from (see the warning card below).
                                if (s.authIntent == AuthIntent.signIn)
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: busy ? null : () => _showForgotPassword(ctrl.text.trim()),
                                    // 48pt target around 13pt text: the label row grows, the
                                    // link does not look any bigger.
                                    child: MinTapTarget(
                                      child: Text(
                                        a.forgot_pw,
                                        style: Typo.meta(ar: s.rtl)
                                            .copyWith(color: s.accent.main, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          AuthInput(
                            controller: pwCtrl,
                            semanticsLabel: _device ? a.device_pw_label : a.pw_label,
                            id: 'passwordField',
                            // D5: 8 characters minimum in every mode — shown as the
                            // hint instead of a generic placeholder. At large text a
                            // one-line hint is cut short ("At least 8 ch…"), so the
                            // rule moves under the field, where it wraps.
                            hint: large ? '' : a.pw_min_hint,
                            obscure: !_showPw,
                            forceLtr: true,
                            accent: s.accent,
                            // A new password where one is being chosen, so the
                            // platform can suggest a strong one; the saved one at sign in.
                            autofillHints: [
                              if (s.authIntent == AuthIntent.signIn)
                                AutofillHints.password
                              else
                                AutofillHints.newPassword,
                            ],
                            // Icon-only, so a screen reader has nothing to read, and
                            // 17px is well under a fingertip.
                            suffixIcon: Semantics(
                              button: true,
                              label: _showPw ? s.strings.common.a11y_hide_pw : s.strings.common.a11y_show_pw,
                              child: GestureDetector(
                                // Opaque, so the whole slot the decoration reserves is
                                // tappable rather than just the glyph.
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(() => _showPw = !_showPw),
                                child: Icon(
                                  _showPw ? LucideIcons.eyeOff : LucideIcons.eye,
                                  size: 17,
                                  color: ContrastPalette.of(context).textTertiary,
                                ),
                              ),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          if (large)
                            Padding(
                              key: const Key('passwordRule'),
                              padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 4, 0),
                              child: Text(
                                a.pw_min_hint,
                                style: Typo.metaOf(context, ar: s.rtl),
                              ),
                            ),
                          if (_device) ...[
                            const SizedBox(height: 12),
                            _DeviceOnlyWarning(text: a.device_warning, ar: s.rtl),
                          ],
                          if (large) actions,
                        ],
                      ),
                    ),
                  ),
                ),
                if (!large) actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "New to Balsm? Create an account" / "Have an account? Sign in".
class _SwitchLine extends StatelessWidget {
  const _SwitchLine({required this.prompt, required this.action, required this.onTap});
  final String prompt;
  final String action;

  /// Null while a submit is in flight.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final style = Typo.metaOf(context, ar: s.rtl);
    // A Wrap: at large text the link goes under the prompt rather than
    // squeezing it.
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('$prompt ', style: style),
        Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            // 48pt tall, only as wide as the words, so it stays on the prompt's line.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: BalsmWindow.touchTarget, minHeight: BalsmWindow.touchTarget),
              child: Align(
                widthFactor: 1,
                child: Text(
                  action,
                  style: style.copyWith(color: s.accent.main, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// `BkDeviceRestoreLink`: the ghost button under the device-only setup, in
/// the accent's 600 (`deviceOnly.restoreLink`).
class _RestoreLink extends StatelessWidget {
  const _RestoreLink({required this.label, required this.onTap});
  final String label;

  /// Null while a submit is in flight.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Semantics(
      identifier: 'deviceOnly.restoreLink',
      button: true,
      container: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: MinTapTarget(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(LucideIcons.cloudDownload, size: 17, color: s.accent.d),
              Flexible(
                child: Text(
                  label,
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: s.accent.d, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Unlock (device-only cold start) ──────────────────────────
// [PatientAppState.load] boots a device-only account straight here instead
// of the welcome screen (and a pending merge too, before its merge screen).
// "Forgot password? Start over" removes the account and its data after two
// confirmations — the password can't be recovered. No DesignSync design exists for this screen
// yet — it is built from _PhoneScreen's own pieces (cream background, the
// password AuthInput with its show/hide eye, the device-only warning card) so it
// at least looks native meanwhile; ask for a real design before release (see
// docs/offline-account.md, "Unlock").
class _UnlockScreen extends ConsumerStatefulWidget {
  const _UnlockScreen();
  @override
  ConsumerState<_UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<_UnlockScreen> {
  // View state only: the field and its visibility toggle. The unlock call,
  // its errors and the lockout countdown live in [UnlockController].
  final _pwCtrl = TextEditingController();
  bool _showPw = false;

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = AppScope.of(context);
    final outcome = await ref.read(unlockControllerProvider.notifier).unlock(_pwCtrl.text);
    if (outcome == null || !mounted) return;
    _pwCtrl.clear();
    switch (outcome) {
      case UnlockOutcome.app:
        s.go(AppRoutes.app);
      case UnlockOutcome.mergeOrDiscard:
        s.go(AppRoutes.mergeOrDiscard);
      case UnlockOutcome.refused:
        break;
    }
  }

  /// "Forgot password? Start over": the password can't be recovered (spec
  /// §1, out of scope), so the only way forward is to delete the account and
  /// its data. Two explicit confirmations first, then the offer to restore a
  /// cloud backup instead.
  Future<void> _startOver() async {
    if (ref.read(unlockControllerProvider).busy) return;
    final s = AppScope.of(context);
    if (!await confirmRemoveDeviceAccount(context, s, forgotPassword: true) || !mounted) return;
    if (!await guardRemovalWithBackup(context, ref, onLockedRestore: (exit) => _afterRestore(s, exit)) || !mounted) {
      return;
    }
    await ref.read(unlockControllerProvider.notifier).startOver(() => removeDeviceAccount(ref, s));
  }

  /// The restore replaced the locked account (see [RestoreFlow]): enter the
  /// restored device-only account, sign in to the restored server account,
  /// or, with the locked account gone and nothing entered, back to Welcome
  /// (which offers to finish). A restore that never happened stays here.
  Future<void> _afterRestore(PatientAppState s, RestoreExit? exit) async {
    if (!mounted) return;
    switch (exit) {
      case RestoreExitDeviceOnly():
        s.setAccountMode(AccountMode.deviceOnly);
        await enterAfterSignIn(context, ref, s);
      case RestoreExitSignIn(:final email):
        s
          ..resetForSignOut()
          ..setAccountMode(AccountMode.online)
          ..setAuthIntent(AuthIntent.signIn)
          ..setAuthContact(method: AuthMethod.email, email: email)
          ..go(AppRoutes.phone);
      case RestoreExitDone() || RestoreExitFresh() || null:
        if (await ref.read(offlineAccountServiceProvider).mode() == AccountMode.deviceOnly || !mounted) return;
        s
          ..resetForSignOut()
          ..setAccountMode(AccountMode.online)
          ..go(AppRoutes.welcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = ref.watch(unlockControllerProvider);
    final error = switch (st.error) {
      null => null,
      AuthError(kind: AuthErrorKind.invalidCredentials) => s.strings.auth.unlock_wrong,
      AuthError(kind: AuthErrorKind.removeFailed) => s.strings.offline.merge_failed(s.gender),
      _ => s.strings.auth.unlock_failed,
    };
    final ok = _pwCtrl.text.isNotEmpty && !st.locked && !st.busy;
    return ColoredBox(
      color: AppColors.cream50,
      child: SafeArea(
        child: ContentColumn(
          maxWidth: 440,
          maxHeight: kContentBlockMaxHeight,
          child: Column(
            children: [
              const SizedBox(height: 28),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(s.strings.auth.unlock_title, style: Typo.title(ar: s.rtl)),
                      ),
                      const SizedBox(height: 8),
                      Text(s.strings.auth.unlock_help, style: Typo.bodyOf(context, ar: s.rtl)),
                      const SizedBox(height: 24),
                      _Label(s.strings.auth.pw_label, ar: s.rtl),
                      const SizedBox(height: 8),
                      AuthInput(
                        controller: _pwCtrl,
                        semanticsLabel: s.strings.auth.pw_label,
                        id: 'unlockPasswordField',
                        hint: s.strings.auth.pw_ph,
                        obscure: !_showPw,
                        forceLtr: true,
                        accent: s.accent,
                        autofillHints: const [AutofillHints.password],
                        suffixIcon: Semantics(
                          button: true,
                          label: _showPw ? s.strings.common.a11y_hide_pw : s.strings.common.a11y_show_pw,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _showPw = !_showPw),
                            child: Icon(
                              _showPw ? LucideIcons.eyeOff : LucideIcons.eye,
                              size: 17,
                              color: ContrastPalette.of(context).textTertiary,
                            ),
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      _DeviceOnlyWarning(text: s.strings.auth.device_warning, ar: s.rtl),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 14, 24, 24),
                child: Column(
                  children: [
                    if (st.locked)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            s.strings.auth.unlock_locked(st.lockSecs.toString()),
                            textAlign: TextAlign.center,
                            style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                          ),
                        ),
                      )
                    else if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: LiveMessage(
                          message: error,
                          assertive: true,
                          child: Text(
                            error,
                            textAlign: TextAlign.center,
                            style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    Opacity(
                      opacity: ok ? 1 : 0.4,
                      child: PButton(
                        s.strings.auth.unlock_btn,
                        large: true,
                        block: true,
                        accent: s.accent,
                        ar: s.rtl,
                        onTap: ok ? _submit : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    PButton(
                      s.strings.auth.unlock_forgot,
                      variant: BtnVariant.ghost,
                      block: true,
                      accent: s.accent,
                      ar: s.rtl,
                      onTap: st.busy ? null : _startOver,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Merge or discard (email already has an account) ──────────
// PROVISIONAL — pending the DesignSync design (spec §3); release stays blocked
// on it. Built from _UnlockScreen's pieces (cream background, title/help, the
// info card, a primary + secondary action) so it looks native meanwhile; see
// docs/offline-account.md, "Merge or discard".
//
// Reached from the go-online sheet, and at boot while `balsm.pending_merge`
// is set (PatientAppState.load), so a choice interrupted by a crash comes back
// here and is simply run again.
class _MergeOrDiscardScreen extends ConsumerStatefulWidget {
  const _MergeOrDiscardScreen();
  @override
  ConsumerState<_MergeOrDiscardScreen> createState() => _MergeOrDiscardScreenState();
}

class _MergeOrDiscardScreenState extends ConsumerState<_MergeOrDiscardScreen> {
  Future<void> _merge() => _run(MergeChoice.merge);

  /// Destructive: a second, explicit confirmation before anything is deleted
  /// (also when finishing a discard that already started).
  Future<void> _discard() async {
    if (ref.read(mergeOrDiscardControllerProvider).busy) return;
    final s = AppScope.of(context);
    final ok = await showAppSheet<bool>(
      context,
      name: 'auth/merge_discard_confirm',
      builder: (_) => _DiscardConfirmSheet(s: s),
    );
    if (ok != true || !mounted) return;
    await _run(MergeChoice.discard);
  }

  Future<void> _run(MergeChoice choice) async {
    if (ref.read(mergeOrDiscardControllerProvider).busy) return;
    final s = AppScope.of(context);
    final controller = ref.read(mergeOrDiscardControllerProvider.notifier);
    final online = await controller.run(choice);
    if (!mounted) return;
    if (!online) {
      unawaited(HapticFeedback.heavyImpact());
      return;
    }
    s.setAccountMode(AccountMode.online);
    unawaited(HapticFeedback.lightImpact());
    await enterAfterSignIn(context, ref, s);
    if (mounted) controller.settle();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final st = s.strings.offline;
    final state = ref.watch(mergeOrDiscardControllerProvider);
    final busy = state.busy;
    final started = state.started;
    return ColoredBox(
      color: AppColors.cream50,
      child: SafeArea(
        child: ContentColumn(
          maxWidth: 440,
          maxHeight: kContentBlockMaxHeight,
          child: Column(
            children: [
              const SizedBox(height: 28),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(st.merge_title, style: Typo.title(ar: s.rtl)),
                      ),
                      const SizedBox(height: 8),
                      Text(st.merge_help(s.gender), style: Typo.bodyOf(context, ar: s.rtl)),
                      const SizedBox(height: 24),
                      _DeviceOnlyWarning(text: st.merge_note, ar: s.rtl),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 14, 24, 24),
                child: Column(
                  children: [
                    if (state.error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: LiveMessage(
                          message: st.merge_failed(s.gender),
                          assertive: true,
                          child: Text(
                            st.merge_failed(s.gender),
                            textAlign: TextAlign.center,
                            style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    Opacity(
                      opacity: busy ? 0.4 : 1,
                      child: Column(
                        children: [
                          if (started != MergeChoice.discard)
                            PButton(
                              st.merge_btn,
                              large: true,
                              block: true,
                              accent: s.accent,
                              ar: s.rtl,
                              onTap: busy ? null : _merge,
                            ),
                          if (started == null) const SizedBox(height: 10),
                          if (started != MergeChoice.merge)
                            PButton(
                              st.discard_btn,
                              variant: BtnVariant.secondary,
                              large: true,
                              block: true,
                              accent: s.accent,
                              ar: s.rtl,
                              onTap: busy ? null : _discard,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The discard's second step. Pops `true` only on the explicit Remove.
class _DiscardConfirmSheet extends StatelessWidget {
  const _DiscardConfirmSheet({required this.s});
  final PatientAppState s;

  @override
  Widget build(BuildContext context) {
    final st = s.strings.offline;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          const SheetGrab(),
          const SizedBox(height: 16),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, sheetBottomInset(context, base: 24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  st.discard_confirm_title,
                  style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  st.discard_confirm_body,
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary, height: 1.5),
                ),
                const SizedBox(height: 20),
                PButton(
                  st.discard_confirm_btn,
                  variant: BtnVariant.danger,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: () => Navigator.pop(context, true),
                ),
                const SizedBox(height: 8),
                PButton(
                  s.strings.common.cancel,
                  variant: BtnVariant.secondary,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: () => Navigator.pop(context, false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Disclosure gate identity ─────────────────────────────────
// The consolidated privacy disclosure the post-sign-in gate enforces. Matches
// the id/version the disclosure module's routes default to (`consolidated` /
// `1`). Acceptance is tracked per (id, version), so bumping the version here
// re-gates every user until they accept the new notice (fail-closed).
const String kDisclosureId = 'consolidated';
const String kDisclosureVersion = '1';

/// How long [enterAfterSignIn] waits for the on-device acceptance record. A
/// local read answers in milliseconds; this only bounds a database that
/// cannot open.
const _disclosureReadTimeout = Duration(seconds: 10);

/// Fail-closed disclosure GATE — interposed between a successful sign-in and
/// reaching 'app'. Shared by BOTH the OTP-verify and the email+password
/// sign-in paths so neither can bypass it. A user who has not accepted the
/// CURRENT consolidated-disclosure version never reaches the app; a returning
/// user who already accepted this version skips straight through.
///
/// Reads the real on-device acceptance store (`DisclosureDao.watchAcceptance`);
/// presentation goes through [_DisclosureGateScreen], which — on accept — runs
/// the real `AcceptDisclosureUseCase` (persist + cloud sync + domain event) and
/// pops `true`. Only a persisted acceptance unlocks 'app'.
///
/// [offerRestore]: an existing online account just signed in (not a new
/// account, not device-only): before entering, its own cloud backup is
/// offered once ([offerOwnBackupAfterSignIn]).
Future<void> enterAfterSignIn(
  BuildContext context,
  WidgetRef ref,
  PatientAppState s, {
  bool offerRestore = false,
}) async {
  // A restored account waiting to be set up: signed in to it, it is done;
  // signed in to another, the patient keeps or discards the restored data.
  switch (await settleRestoredAccount(context, ref, s)) {
    case SettleOutcome.enter:
      break;
    case SettleOutcome.switched:
      return;
    case SettleOutcome.failed:
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(s.strings.restore.settle_failed)));
      }
      return;
  }
  if (!context.mounted) return;
  if (offerRestore) {
    if (await offerOwnBackupAfterSignIn(context, ref, s) == SignInRestoreOutcome.switched) return;
    if (!context.mounted) return;
  }
  final DisclosureAcceptance? accepted;
  try {
    accepted = await ref
        .read(disclosureDaoProvider)
        .watchAcceptance(const DisclosureId.value(kDisclosureId), kDisclosureVersion)
        .first
        .timeout(_disclosureReadTimeout);
  } on Object catch (_) {
    // The on-device database did not answer: it could not be opened (#172:
    // its key went missing) or failed. Waiting would leave the patient on a
    // sign-in screen that looks dead; say so instead. Startup checks the key
    // again and offers to start fresh. Fails closed: nothing reaches 'app'.
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.strings.boot.lost_unavailable)));
    }
    return;
  }
  if (!context.mounted) return;
  if (accepted != null) {
    s.go(AppRoutes.app);
    return;
  }
  // Not accepted → present the gate. Pushed over the current screen so backing
  // out (without accepting) simply returns here — no 'app' access is granted.
  final didAccept = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      settings: const RouteSettings(name: 'auth/disclosure'),
      builder: (_) => _DisclosureGateScreen(state: s),
    ),
  );
  if (!context.mounted) return;
  if (didAccept == true) s.go(AppRoutes.app);
}

/// Asked once, after a code signed an EXISTING account in: should the password
/// typed a moment ago become this account's password?
///
/// Separate and explicit because the two things are not the same act. The code
/// proved the mailbox; it did not say "replace my credentials". Someone who
/// simply mistyped their password would otherwise lose the one they have.
class _AdoptPasswordSheet extends StatelessWidget {
  const _AdoptPasswordSheet({required this.s});
  final PatientAppState s;

  @override
  Widget build(BuildContext context) {
    final c = s.strings.emergency;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          const SheetGrab(),
          const SizedBox(height: 16),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, sheetBottomInset(context, base: 24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  c.em_adopt_title,
                  style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  c.em_adopt_help,
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary, height: 1.5),
                ),
                const SizedBox(height: 20),
                PButton(
                  c.em_adopt_yes,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: () => Navigator.pop(context, true),
                ),
                const SizedBox(height: 8),
                PButton(
                  c.em_adopt_no,
                  variant: BtnVariant.secondary,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: () => Navigator.pop(context, false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── OTP ──────────────────────────────────────────────────────
class _OtpScreen extends ConsumerStatefulWidget {
  const _OtpScreen();
  @override
  ConsumerState<_OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<_OtpScreen> with WidgetsBindingObserver {
  // View state only: input + focus. Countdown/verify live in [OtpController].
  final ctrl = TextEditingController();
  final focus = FocusNode();

  /// Asks whether to adopt the password typed before the code was requested.
  /// Null when the sheet is dismissed, which means no.
  Future<bool?> _askAdoptPassword(PatientAppState s) =>
      showAppSheet<bool>(context, name: 'auth/adopt_password', builder: (_) => _AdoptPasswordSheet(s: s));

  /// For callbacks; the build watches the provider itself.
  bool get _verifying => ref.read(otpControllerProvider).verifying;

  /// A fresh code makes whatever is in the boxes stale, so they empty.
  Future<void> _resend(PatientAppState s) async {
    final sent =
        await ref.read(otpControllerProvider.notifier).resend(email: s.authEmail, countryCode: s.country.value);
    if (sent && mounted) setState(ctrl.clear);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => focus.requestFocus());
  }

  /// Back from the mail app with the code: the OS closed the keyboard, but the
  /// hidden field kept focus, so nothing would open it again (#98).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    if (_verifying || ctrl.text.length >= 6) return;
    // Not over a sheet or dialog this screen opened.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _showKeyboard();
  }

  void _showKeyboard() {
    ContextMenuController.removeAny();
    reopenCodeKeyboard(focus, mounted: () => mounted);
  }

  /// Fills the boxes from the clipboard; a whole code submits at once (#99).
  Future<void> _pasteCode() async {
    final code = await clipboardCode();
    if (code == null || !mounted || _verifying) return;
    setState(() => ctrl.text = code);
    if (code.length == 6) unawaited(_verify(code));
  }

  /// Verifies the 6-digit code against the real auth module. On success the
  /// use-case has already persisted tokens + `balsm.user_id` to secure storage;
  /// we then transition to the app. Lockout (423) / invalid / geofence (403)
  /// surface inline and reset the boxes.
  Future<void> _verify(String code) async {
    final s = AppScope.of(context);
    final isNewUser = await ref.read(otpControllerProvider.notifier).verify(email: s.authEmail, code: code);
    if (!mounted) return;
    unawaited(isNewUser == null ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact());
    if (isNewUser != null) {
      // The sign-up password is applied in _afterVerify; the account now
      // exists, so the credentials are worth saving.
      TextInput.finishAutofillContext();
      unawaited(_afterVerify(s, isNewUser: isNewUser));
    } else {
      setState(ctrl.clear); // error is in controller state; reset the boxes
    }
  }

  /// Post-verify navigation, and what becomes of the password that was typed
  /// before the code was asked for.
  ///
  /// A new account keeps it: they chose it a moment ago and never typed it
  /// twice. An existing account is ASKED. Verifying a code proves the mailbox,
  /// not an intent to change credentials — silently adopting whatever was in
  /// the password field would let a typo replace a working password for good.
  Future<void> _afterVerify(PatientAppState s, {required bool isNewUser}) async {
    final pw = s.authPassword;
    s.authPassword = null; // transient either way — never persisted
    if (pw != null && pw.isNotEmpty) {
      final apply = isNewUser || (await _askAdoptPassword(s) ?? false);
      if (!mounted) return;
      if (apply) {
        // The account exists and the session is live; if only the password
        // does not stick, the controller says so (a notice) rather than let
        // them find out next launch.
        await ref.read(otpControllerProvider.notifier).applyPassword(pw, isNewUser: isNewUser);
      }
    }
    if (!mounted) return;
    // Design 2026-09: the profile-setup step left the registration flow. A new
    // account enters the app directly; the Profile tab derives its completion
    // card from the actually-missing mandatory fields, and everything
    // DOB-gated (QR mint) stays fail-closed until Personal details is saved.
    // An existing account (a code signs in to it) is offered its backup; a
    // new one has none.
    unawaited(enterAfterSignIn(context, ref, s, offerRestore: !isNewUser));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ContextMenuController.removeAny();
    focus.dispose();
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Not the countdown: it ticks every second, and only [_OtpResendLine] shows it.
    final (errorState, verifying, noticeState) = ref.watch(
      otpControllerProvider.select((st) => (st.error, st.verifying, st.notice)),
    );
    final s = AppScope.of(context);
    final error = switch (errorState) {
      null => null,
      AuthError(kind: AuthErrorKind.lockout, :final lockoutSecs) => s.strings.auth.auth_locked_retry(
          lockoutSecs.toString(),
        ),
      AuthError(kind: AuthErrorKind.emailRegistered) => s.strings.auth.signup_email_registered,
      AuthError(:final message) => message,
    };
    final notice = switch (noticeState) {
      null => null,
      OtpNotice.passwordNotSet => s.strings.emergency.em_pw_set_failed,
      OtpNotice.passwordNotAdopted => s.strings.emergency.em_adopt_failed,
    };
    final code = ctrl.text;
    final contact = s.authEmail.isEmpty ? s.strings.auth.otp_your_email : s.authEmail;
    return ColoredBox(
      color: AppColors.cream50,
      child: SafeArea(
        child: ContentColumn(
          maxWidth: 440,
          maxHeight: kContentBlockMaxHeight,
          child: Column(
            children: [
              _AuthHeader(onBack: () => s.go(AppRoutes.phone), step: 2, total: 2),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      // auth.jsx OtpScreen: this step only follows sign-up now.
                      Text(s.strings.auth.otp_confirm_title, style: Typo.title(ar: s.rtl)),
                      const SizedBox(height: 8),
                      RichText(
                        text: TextSpan(
                          style: Typo.bodyOf(context, ar: s.rtl),
                          children: [
                            // Says nothing about whether this address has an account.
                            // The screen is reached identically either way, and the copy
                            // is the last place that distinction could leak.
                            TextSpan(text: '${s.strings.auth.otp_sent_to} '),
                            TextSpan(
                              text: contact,
                              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.strings.auth.otp_existing_note,
                        style: Typo.metaOf(context, ar: s.rtl).copyWith(height: 1.5),
                      ),
                      if (notice != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          notice,
                          style: Typo.meta(ar: s.rtl)
                              .copyWith(color: AppColors.sun500, fontWeight: FontWeight.w600, height: 1.5),
                        ),
                      ],
                      const SizedBox(height: 28),
                      // Six painted boxes, one field. Read separately they are six
                      // unnamed containers: no name, no way to hear how many digits
                      // have landed, no sign it is an input at all. The boxes are
                      // excluded and the group carries the label and the count.
                      Semantics(
                        textField: true,
                        label: s.strings.common.a11y_code_field,
                        value: s.strings.common.a11y_code_progress('${code.length}'),
                        onTap: _showKeyboard,
                        onPaste: _pasteCode,
                        child: ExcludeSemantics(
                          child: GestureDetector(
                            // The gaps between boxes count as the field too.
                            behavior: HitTestBehavior.opaque,
                            onTap: _showKeyboard,
                            onLongPressStart: (d) => showCodePasteMenu(context, d.globalPosition, _pasteCode),
                            child: OtpBoxRow(code: code, accent: s.accent),
                          ),
                        ),
                      ),
                      Opacity(
                        opacity: 0,
                        child: SizedBox(
                          height: 1,
                          width: 1,
                          child: TextField(
                            controller: ctrl,
                            focusNode: focus,
                            textDirection: TextDirection.ltr,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            maxLength: 6,
                            inputFormatters: const [CodeInputFormatter()],
                            onChanged: (v) {
                              setState(() {});
                              if (v.length == 6) unawaited(_verify(v));
                            },
                          ),
                        ),
                      ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: LiveMessage(
                            message: error,
                            assertive: true,
                            child: Text(
                              error,
                              textAlign: TextAlign.center,
                              style:
                                  Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      const SizedBox(height: 24),
                      Center(child: _OtpResendLine(onResend: () => _resend(s))),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 20, 24),
                child: Opacity(
                  opacity: code.length == 6 && !verifying ? 1 : 0.4,
                  child: PButton(
                    verifying ? s.strings.auth.otp_verifying : s.strings.auth.verify,
                    large: true,
                    block: true,
                    accent: s.accent,
                    ar: s.rtl,
                    onTap: code.length == 6 && !verifying
                        ? () {
                            unawaited(_verify(code));
                          }
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The resend countdown, then the Resend button once it reaches zero. The only
/// part of the code step that rebuilds every second.
class _OtpResendLine extends ConsumerWidget {
  const _OtpResendLine({required this.onResend});
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final (secs, resending) = ref.watch(otpControllerProvider.select((st) => (st.secs, st.resending)));
    if (secs > 0) {
      return RichText(
        text: TextSpan(
          style: Typo.metaOf(context, ar: s.rtl),
          children: [
            TextSpan(text: '${s.strings.auth.otp_in} '),
            TextSpan(
              text: '${secs}s',
              style: Typo.num(
                size: FontSizes.meta,
                weight: FontWeight.w700,
                color: ContrastPalette.of(context).textTertiary,
              ),
            ),
          ],
        ),
      );
    }
    return PButton(
      s.strings.auth.otp_resend,
      variant: BtnVariant.ghost,
      accent: s.accent,
      ar: s.rtl,
      onTap: resending ? null : onResend,
    );
  }
}

// ── Disclosure gate ──────────────────────────────────────────
// Governance step interposed AFTER a successful sign-in and BEFORE the app.
// The consumer-app design never covered this flow, so it is rendered in the
// prototype's own kit (cream surface, PButton, tokens) rather than the
// module's core-design-system ConsolidatedDisclosureScreen — whose success
// path hard-codes a `pushReplacementNamed('/home')` the prototype's
// route-state Navigator does not provide. ACCEPTANCE STILL RUNS THE REAL
// use-case: AcceptDisclosureUseCase → DisclosureDao.insert persists the
// country / supervisory-authority / language snapshots on-device (FR-040) and
// best-effort syncs to the cloud + publishes the domain event. Fail-closed:
// pops `true` only after the acceptance persists; backing out grants nothing.
class _DisclosureGateScreen extends ConsumerStatefulWidget {
  const _DisclosureGateScreen({required this.state});
  final PatientAppState state;
  @override
  ConsumerState<_DisclosureGateScreen> createState() => _DisclosureGateScreenState();
}

class _DisclosureGateScreenState extends ConsumerState<_DisclosureGateScreen> {
  final _scroll = ScrollController();
  bool _readToEnd = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    // Content shorter than the viewport can never scroll — treat as read once
    // laid out so the CTA is reachable.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_scroll.hasClients || _scroll.position.maxScrollExtent <= 0) {
        setState(() => _readToEnd = true);
      }
    });
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Enable the CTA only once the patient has scrolled to the end of the
    // notice (mirrors the real screen's scroll-to-accept requirement).
    if (!_readToEnd && _scroll.hasClients && _scroll.position.pixels >= _scroll.position.maxScrollExtent - 4) {
      setState(() => _readToEnd = true);
    }
  }

  Future<void> _accept() async {
    final s = widget.state;
    final registry = ref.read(countryRegistryProvider);
    // Real use-case: on-device persist (FR-040 snapshots) + cloud sync + event.
    final accepted = await ref.read(disclosureAcceptControllerProvider.notifier).accept(
          countryCode: s.country.value,
          supervisoryAuthority: registry.supervisoryAuthority(s.country.value),
          preferredLanguage: s.lang.value,
        );
    if (!accepted || !mounted) return;
    Navigator.of(context).pop(true); // persisted → unlock 'app'
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final authority = ref.watch(countryRegistryProvider).supervisoryAuthority(s.country.value);
    final accept = ref.watch(disclosureAcceptControllerProvider);
    final submitting = accept.submitting;
    final error = accept.error?.message;
    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: ContentColumn(
          maxWidth: 440,
          maxHeight: kContentBlockMaxHeight,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 20, 4),
                child: Row(
                  children: [
                    RoundBtn(
                      icon: backArrow(context),
                      semanticLabel: s.strings.common.a11y_back,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: s.accent.bg, shape: BoxShape.circle),
                        child: Icon(
                          LucideIcons.shieldCheck,
                          size: 34,
                          color: ContrastPalette.of(context).accent(s.accent).main,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(s.strings.privacy.pv_title, style: Typo.display(ar: s.rtl)),
                      const SizedBox(height: 10),
                      Text(
                        s.strings.privacy.pv_intro_body,
                        style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
                      ),
                      const SizedBox(height: 20),
                      _GateSection(
                        s,
                        LucideIcons.database,
                        s.strings.privacy.pv_collect,
                        s.strings.privacy.pv_collect_body,
                      ),
                      _GateSection(
                        s,
                        LucideIcons.lock,
                        s.strings.privacy.pv_protect,
                        s.strings.privacy.pv_protect_body,
                      ),
                      _GateSection(s, LucideIcons.scale, s.strings.privacy.pv_rights, s.strings.privacy.pv_rights_body),
                      _GateSection(
                        s,
                        LucideIcons.landmark,
                        s.strings.privacy.pv_authority,
                        s.strings.privacy.pv_authority_body(authority),
                      ),
                      _GateSection(
                        s,
                        LucideIcons.share2,
                        s.strings.privacy.pv_sharing2,
                        s.strings.privacy.pv_sharing_body,
                      ),
                      _GateSection(
                        s,
                        LucideIcons.trash2,
                        s.strings.privacy.pv_deletion,
                        s.strings.privacy.pv_deletion_body,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 12, 24, 24),
                child: Column(
                  children: [
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: LiveMessage(
                          message: error,
                          assertive: true,
                          child: Text(
                            error,
                            textAlign: TextAlign.center,
                            style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    // Why the button is off, beside it from the start.
                    if (!_readToEnd)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(bottom: 10),
                        child: Text(
                          s.strings.privacy.pv_scroll_hint,
                          textAlign: TextAlign.center,
                          style: Typo.metaOf(context, ar: s.rtl),
                        ),
                      ),
                    Opacity(
                      opacity: _readToEnd && !submitting ? 1 : 0.4,
                      child: PButton(
                        submitting ? (s.strings.privacy.pv_saving) : (s.strings.privacy.pv_agree),
                        large: true,
                        block: true,
                        accent: s.accent,
                        ar: s.rtl,
                        onTap: _readToEnd && !submitting ? _accept : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Profile setup ────────────────────────────────────────────
class _ProfileSetupScreen extends ConsumerStatefulWidget {
  const _ProfileSetupScreen();
  @override
  ConsumerState<_ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<_ProfileSetupScreen> {
  final first = TextEditingController();
  final last = TextEditingController();
  final handle = TextEditingController();

  /// Shows the picked date; the date itself is in the draft.
  final dob = TextEditingController();

  /// Keys this form's draft and handle check, so another open form never
  /// shares them.
  final Object _form = Object();

  ProfileSetupDraftNotifier get _draft => ref.read(profileSetupDraftProvider(_form).notifier);

  /// Optional at setup: an empty handle is no handle yet, not an error.
  HandleCheckKey get _handleKey => (form: _form, required: false);

  String _fmtDob(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} / ${d.month.toString().padLeft(2, '0')} / ${d.year}';

  /// Wire format for the server (`yyyy-MM-dd`).
  String _isoDob(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool _creating = false;

  Future<void> _pickDob() async {
    final s = AppScope.of(context);
    final now = DateTime.now();
    final picked = await showBalsmDatePicker(
      context,
      initial: ref.read(profileSetupDraftProvider(_form)).dob,
      firstDate: DateTime(now.year - 120),
      lastDate: now,
      title: s.strings.onboarding.dob_title,
      confirmLabel: s.strings.onboarding.dob_confirm,
      months: s.strings.settings.cal_months.split('|'),
      weekdays: s.strings.settings.cal_weekdays.split('|'),
      rtl: s.rtl,
      accent: s.accent.main,
    );
    if (picked == null || !mounted) return;
    dob.text = _fmtDob(picked);
    _draft.setDob(picked);
  }

  /// Design-aligned age gate: it runs HERE, on a NEW account, not before the
  /// OTP. Under-18 → soft-block screen; otherwise persist the onboarding
  /// identity and complete sign-up through the shared fail-closed disclosure
  /// gate.
  Future<void> _createAccount() async {
    if (_creating) return;
    final s = AppScope.of(context);
    final draft = ref.read(profileSetupDraftProvider(_form));
    final d = draft.dob;
    if (d == null) return;
    final ageResult = ref.read(ageGateUseCaseProvider).validate(d);
    if (ageResult.isFailure) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: 'auth/under_eighteen'),
          builder: (_) => const _UnderEighteenScreen(),
        ),
      );
      return;
    }
    // The OTP-verify step already established the session (bearer token
    // persisted), so persist the collected identity to the server now. Without
    // this PATCH the display name, DOB, and gender were dropped on the floor and
    // GET /account/self came back empty — a blank account-details screen.
    setState(() => _creating = true);
    await ref.read(accountProfileUseCaseProvider).update(
          UpdateProfileInput(
            firstName: first.text.trim(),
            lastName: last.text.trim(),
            gender: draft.gender,
            dateOfBirth: _isoDob(d),
          ),
        );
    // Claim the chosen handle (best-effort — a genuinely-taken handle can be
    // changed later from account details; onboarding must not hard-block on it).
    final wantedHandle = handle.text.trim();
    if (wantedHandle.isNotEmpty) {
      await ref.read(claimHandleUseCaseProvider).execute(wantedHandle);
    }
    // Refresh the app-wide summary so the profile head shows the new name.
    await refreshAccountSummary(ref);
    if (!mounted) return;
    setState(() => _creating = false);
    unawaited(enterAfterSignIn(context, ref, s));
  }

  /// What is wrong with the first or last name, in words; null when they are fine.
  String? _nameProblem(PatientAppState s) => switch (nameIssue(first.text) ?? nameIssue(last.text)) {
        null => null,
        NameIssue.badCharacters => s.strings.onboarding.pf_name_bad(s.gender),
        NameIssue.tooLong => s.strings.onboarding.pf_name_long(s.gender),
      };

  /// Why Create is disabled, first missing field first; null when nothing is.
  String? _blockedReason(PatientAppState s, Object? dob) {
    final f = s.strings.family;
    final handle = ref.watch(handleCheckProvider(_handleKey).select((h) => h.status));
    if ('${first.text} ${last.text}'.trim().length <= 1) return f.f_a11y_need_name;
    if (_nameProblem(s) case final problem?) return problem;
    if (dob == null) return f.f_a11y_need_dob;
    return switch (handle) {
      UsernameStatus.taken => s.strings.auth.un_taken(s.gender),
      UsernameStatus.invalid => s.strings.auth.un_invalid(s.gender),
      UsernameStatus.required => s.strings.auth.un_required(s.gender),
      UsernameStatus.checking => s.strings.auth.un_checking,
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final draft = ref.watch(profileSetupDraftProvider(_form));
    final handleOk = ref.watch(handleCheckProvider(_handleKey).select((h) => h.acceptable));
    final ok =
        '${first.text} ${last.text}'.trim().length > 1 && _nameProblem(s) == null && draft.dob != null && handleOk;
    return ColoredBox(
      color: AppColors.cream50,
      child: SafeArea(
        child: ContentColumn(
          maxWidth: 440,
          maxHeight: kContentBlockMaxHeight,
          child: Column(
            children: [
              _AuthHeader(onBack: () => s.go(AppRoutes.otp), step: 3),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      Text(s.strings.onboarding.pf_title, style: Typo.title(ar: s.rtl)),
                      const SizedBox(height: 8),
                      Text(s.strings.onboarding.pf_help, style: Typo.bodyOf(context, ar: s.rtl)),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: _Field(
                              label: s.strings.onboarding.pf_fname,
                              ar: s.rtl,
                              child: AuthInput(
                                controller: first,
                                semanticsLabel: s.strings.onboarding.pf_fname,
                                hint: s.strings.onboarding.pf_fname_ph,
                                accent: s.accent,
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _Field(
                              label: s.strings.onboarding.pf_lname,
                              ar: s.rtl,
                              child: AuthInput(
                                controller: last,
                                semanticsLabel: s.strings.onboarding.pf_lname,
                                hint: s.strings.onboarding.pf_lname_ph,
                                accent: s.accent,
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_nameProblem(s) case final problem?)
                        LiveMessage(
                          message: problem,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              problem,
                              style:
                                  Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      _UsernameField(controller: handle, checkKey: _handleKey, s: s),
                      const SizedBox(height: 16),
                      _Field(
                        label: s.strings.onboarding.pf_dob,
                        ar: s.rtl,
                        child: GestureDetector(
                          onTap: _pickDob,
                          child: AbsorbPointer(
                            child: AuthInput(
                              controller: dob,
                              semanticsLabel: s.strings.onboarding.pf_dob,
                              hint: s.strings.onboarding.pf_dob_ph,
                              mono: true,
                              forceLtr: true,
                              accent: s.accent,
                              prefixIcon:
                                  Icon(LucideIcons.calendar, size: 18, color: ContrastPalette.of(context).textTertiary),
                              suffixIcon:
                                  Icon(LucideIcons.chevronDown, size: 18, color: ContrastPalette.of(context).textHint),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _Field(
                        label: s.strings.onboarding.pf_gender,
                        ar: s.rtl,
                        labelsChild: false,
                        child: _Segmented<Gender>(
                          left: s.strings.onboarding.pf_female,
                          right: s.strings.onboarding.pf_male,
                          leftValue: Gender.female,
                          rightValue: Gender.male,
                          value: draft.gender,
                          onChanged: _draft.setGender,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 20, 24),
                child: Column(
                  children: [
                    Opacity(
                      opacity: ok && !_creating ? 1 : 0.4,
                      child: PButton(
                        _creating ? s.strings.onboarding.pf_creating : s.strings.onboarding.pf_create,
                        large: true,
                        block: true,
                        accent: s.accent,
                        ar: s.rtl,
                        onTap: ok && !_creating ? _createAccount : null,
                        // A screen reader hears what the button waits for.
                        blockedReason: _creating ? null : _blockedReason(s, draft.dob),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.shieldCheck, size: 14, color: ContrastPalette.of(context).textTertiary),
                        const SizedBox(width: 6),
                        Text(s.strings.onboarding.pf_secure, style: Typo.metaOf(context, ar: s.rtl)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UsernameField extends ConsumerWidget {
  const _UsernameField({required this.controller, required this.checkKey, required this.s});
  final TextEditingController controller;
  final HandleCheckKey checkKey;
  final PatientAppState s;

  void _onChanged(WidgetRef ref, String raw) {
    final v = ref.read(handleCheckProvider(checkKey).notifier).changed(raw);
    if (controller.text != v) {
      controller.value = TextEditingValue(
        text: v,
        selection: TextSelection.collapsed(offset: v.length),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(handleCheckProvider(checkKey).select((h) => h.status));
    final (icon, col, msg) = switch (status) {
      UsernameStatus.checking => (
          LucideIcons.loader,
          ContrastPalette.of(context).textTertiary,
          s.strings.auth.un_checking
        ),
      UsernameStatus.available => (LucideIcons.checkCircle2, AppColors.hueMint600, s.strings.auth.un_avail),
      UsernameStatus.taken => (LucideIcons.xCircle, AppColors.danger, s.strings.auth.un_taken(s.gender)),
      UsernameStatus.invalid => (LucideIcons.alertCircle, AppColors.sun500, s.strings.auth.un_invalid(s.gender)),
      _ => (null, ContrastPalette.of(context).textHint, ''),
    };
    return _Field(
      label: s.strings.auth.un_label,
      ar: s.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              AuthInput(
                controller: controller,
                hint: s.strings.auth.un_ph,
                semanticsLabel: s.strings.auth.un_label,
                mono: true,
                forceLtr: true,
                accent: s.accent,
                prefix: '@',
                onChanged: (raw) => _onChanged(ref, raw),
              ),
              if (status == UsernameStatus.checking)
                PositionedDirectional(
                  end: 12,
                  child: Spinner(size: 16, stroke: 2, color: ContrastPalette.of(context).textTertiary),
                )
              else if (icon != null)
                PositionedDirectional(end: 12, child: Icon(icon, size: 17, color: col)),
            ],
          ),
          if (msg.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              // The result of a check is said once as it arrives ("That handle
              // is taken"); "Checking…" between keystrokes is not.
              child: handleStatusText(
                status,
                Text(msg, style: Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: col)),
                msg,
              ),
            ),
          if (controller.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(LucideIcons.link, size: 12, color: ContrastPalette.of(context).textHint),
                  const SizedBox(width: 5),
                  Text(
                    s.strings.profile.pd_handle_hint,
                    style: Typo.num(size: FontSizes.meta, color: ContrastPalette.of(context).textTertiary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ── Shared small widgets ─────────────────────────────────────
/// Two-option segmented control. Generic over the selected value `T`: the
/// caller supplies the [leftValue]/[rightValue] each segment stands for and the
/// current [value]; the active segment is the one whose value equals [value].
/// Use `_Segmented<bool>` for a plain toggle, `_Segmented<Gender>` for a typed
/// choice, etc. (Param is `V`, not `T` — `T` is the design-tokens class.)
class _Segmented<V> extends StatelessWidget {
  const _Segmented({
    required this.left,
    required this.right,
    required this.leftValue,
    required this.rightValue,
    required this.value,
    required this.onChanged,
    this.leftIcon,
    this.rightIcon,
  });
  final String left;
  final String right;
  final IconData? leftIcon;
  final IconData? rightIcon;
  final V leftValue;
  final V rightValue;
  final V value;
  final ValueChanged<V> onChanged;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // `.segmented button` — active pill bg/shadow animate over --dur-base.
    // The pill itself stays the design's height; `MinTapTarget` grows only the
    // tap/semantics area to the 48px platform minimum, same pattern as
    // `RoundBtn` — nothing painted changes.
    Widget seg(String label, IconData? icon, bool active, VoidCallback onTap) => Expanded(
          child: Semantics(
            button: true,
            selected: active,
            label: label,
            // The node itself must carry the tap action — `excludeSemantics`
            // below hides the GestureDetector's own semantics (which would
            // otherwise duplicate the label), so without this the node has no
            // SemanticsAction.tap and a screen reader's activate gesture does
            // nothing.
            onTap: onTap,
            excludeSemantics: true,
            child: MinTapTarget(
              child: GestureDetector(
                onTap: onTap,
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: Motion.base,
                  curve: Motion.easeOut,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active ? AppColors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadii.segment),
                    boxShadow: active ? AppShadows.xs : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(
                          icon,
                          size: 14,
                          color: active ? AppColors.textPrimary : ContrastPalette.of(context).textTertiary,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        label,
                        style: Typo.bodySm(ar: s.rtl).copyWith(
                          fontWeight: FontWeight.w600,
                          color: active ? AppColors.textPrimary : ContrastPalette.of(context).textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: ContrastPalette.of(context).boxBorder,
      ),
      child: Row(
        children: [
          seg(left, leftIcon, value == leftValue, () => onChanged(leftValue)),
          const SizedBox(width: 6),
          seg(right, rightIcon, value == rightValue, () => onChanged(rightValue)),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {required this.ar, this.excludeSemantics = true});
  final String text;
  final bool ar;

  /// False when the control below does not carry this text as its own name
  /// (the gender segments), so the label stays a node of its own.
  final bool excludeSemantics;
  @override
  // Every label here names the field under it, which carries the same words
  // as its own semantics label: drawn, not read a second time.
  Widget build(BuildContext context) => ExcludeSemantics(
        excluding: excludeSemantics,
        child: Text(
          text,
          style: Typo.bodySm(ar: ar)
              .copyWith(fontWeight: FontWeight.w600, color: ContrastPalette.of(context).textSecondary),
        ),
      );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child, required this.ar, this.labelsChild = true});
  final String label;
  final Widget child;
  final bool ar;

  /// Whether [child] is a field that already carries [label] as its own
  /// semantics label; then the drawn label is not read a second time.
  final bool labelsChild;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label(label, ar: ar, excludeSemantics: labelsChild),
          const SizedBox(height: 8),
          child,
        ],
      );
}

/// Device-only sign-in's unrecoverable-password notice — same info-card shape
/// used elsewhere in the app (icon + cream-50 fill), under the password field.
class _DeviceOnlyWarning extends StatelessWidget {
  const _DeviceOnlyWarning({required this.text, required this.ar});
  final String text;
  final bool ar;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.cream50, borderRadius: BorderRadius.circular(AppRadii.lg)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.info, size: 16, color: ContrastPalette.of(context).textTertiary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Typo.bodySm(ar: ar).copyWith(color: ContrastPalette.of(context).textSecondary, height: 1.45),
              ),
            ),
          ],
        ),
      );
}

// ── Forgot-password (email-only reset via OTP code) ──────────
class _ForgotPasswordSheet extends ConsumerStatefulWidget {
  const _ForgotPasswordSheet({required this.initialEmail, required this.s});
  final String initialEmail;
  final PatientAppState s;
  @override
  ConsumerState<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends ConsumerState<_ForgotPasswordSheet> {
  // View state only: text controllers + visibility toggle. The step machine
  // lives in [PasswordResetController].
  late final TextEditingController _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _newPw = TextEditingController();
  bool _showPw = false;

  ResetStep get _step => ref.read(passwordResetControllerProvider).step;
  bool get _busy => ref.read(passwordResetControllerProvider).busy;
  String? get _error => ref.read(passwordResetControllerProvider).error?.message;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _newPw.dispose();
    super.dispose();
  }

  bool get _emailOk => isPlausibleEmail(_email.text);
  bool get _resetOk => _code.text.trim().length >= 4 && _newPw.text.length >= 8;

  // Forgot-password reuses the OTP-request endpoint to send the reset code.
  Future<void> _sendCode() async {
    if (!_emailOk) return;
    await ref
        .read(passwordResetControllerProvider.notifier)
        .sendCode(email: _email.text.trim(), countryCode: widget.s.country.value);
  }

  Future<void> _reset() async {
    if (!_resetOk) return;
    await ref
        .read(passwordResetControllerProvider.notifier)
        .reset(email: _email.text.trim(), code: _code.text.trim(), newPassword: _newPw.text);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(passwordResetControllerProvider); // bridge getters read current state
    final s = widget.s;
    return Directionality(
      textDirection: s.dir,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
          ),
          padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: SheetGrab()),
              const SizedBox(height: 16),
              Text(
                _step == ResetStep.done ? s.strings.auth.fp_success : s.strings.auth.fp_title,
                style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (_step == ResetStep.email) ...[
                Text(
                  s.strings.auth.fp_help,
                  style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
                ),
                const SizedBox(height: 16),
                AuthInput(
                  controller: _email,
                  semanticsLabel: s.strings.emergency.em_label,
                  hint: s.strings.emergency.em_ph,
                  keyboard: TextInputType.emailAddress,
                  forceLtr: true,
                  accent: s.accent,
                  onChanged: (_) => setState(() {}),
                ),
              ] else if (_step == ResetStep.code) ...[
                RichText(
                  text: TextSpan(
                    style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
                    children: [
                      TextSpan(text: '${s.strings.auth.fp_sent_help} '),
                      TextSpan(
                        text: _email.text.trim(),
                        style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _Label(s.strings.auth.fp_code_label, ar: s.rtl),
                const SizedBox(height: 8),
                AuthInput(
                  controller: _code,
                  semanticsLabel: s.strings.auth.fp_code_label,
                  hint: '••••••',
                  keyboard: TextInputType.number,
                  mono: true,
                  forceLtr: true,
                  accent: s.accent,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),
                _Label(s.strings.auth.fp_new_pw, ar: s.rtl),
                const SizedBox(height: 8),
                AuthInput(
                  controller: _newPw,
                  semanticsLabel: s.strings.auth.fp_new_pw,
                  hint: s.strings.auth.pw_ph,
                  obscure: !_showPw,
                  forceLtr: true,
                  accent: s.accent,
                  suffixIcon: Semantics(
                    button: true,
                    label: _showPw ? s.strings.common.a11y_hide_pw : s.strings.common.a11y_show_pw,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _showPw = !_showPw),
                      child: Icon(
                        _showPw ? LucideIcons.eyeOff : LucideIcons.eye,
                        size: 18,
                        color: ContrastPalette.of(context).textTertiary,
                      ),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: LiveMessage(
                    message: error,
                    assertive: true,
                    child: Text(
                      error,
                      style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              if (_step == ResetStep.email)
                Opacity(
                  opacity: _emailOk && !_busy ? 1 : 0.4,
                  child: PButton(
                    s.strings.auth.fp_send,
                    large: true,
                    block: true,
                    accent: s.accent,
                    ar: s.rtl,
                    onTap: _emailOk && !_busy ? _sendCode : null,
                  ),
                )
              else if (_step == ResetStep.code)
                Opacity(
                  opacity: _resetOk && !_busy ? 1 : 0.4,
                  child: PButton(
                    s.strings.auth.fp_reset,
                    large: true,
                    block: true,
                    accent: s.accent,
                    ar: s.rtl,
                    onTap: _resetOk && !_busy ? _reset : null,
                  ),
                )
              else
                PButton(
                  s.strings.auth.fp_done,
                  large: true,
                  block: true,
                  accent: s.accent,
                  ar: s.rtl,
                  onTap: () => Navigator.pop(context),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Holds [child] to at least [lines] lines of [style], centred inside.
///
/// The welcome column is bottom-anchored, so its height is its text: Arabic
/// sets the title on one line and the sub on two where English takes two and
/// three, and switching language moved the logo and everything above the
/// buttons by about 60dp. Reserving the English line counts keeps both
/// languages in the same place; longer copy or larger system text still grows.
class _SteadyLines extends StatelessWidget {
  const _SteadyLines({required this.lines, required this.style, required this.child});
  final int lines;
  final TextStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final line = MediaQuery.textScalerOf(context).scale(style.fontSize!) * (style.height ?? 1.2);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: line * lines),
      child: Align(heightFactor: 1, child: child),
    );
  }
}

class _Trust extends StatelessWidget {
  const _Trust(this.s, this.icon, this.label);
  final PatientAppState s;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
        // 84 at the designed text size, wider with large system text so a
        // word is not split across lines.
        width: MediaQuery.textScalerOf(context).scale(84),
        child: Column(
          children: [
            Icon(icon, size: 22, color: ContrastPalette.of(context).accent(s.accent).main),
            const SizedBox(height: 6),
            // Two lines held in both languages ("Private by / default" wraps in
            // English only), so the row does not change height on a switch.
            _SteadyLines(
              lines: 2,
              style: Typo.metaOf(context, ar: s.rtl).copyWith(fontSize: FontSizes.eyebrow),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Typo.meta(ar: s.rtl).copyWith(
                  fontSize: FontSizes.eyebrow,
                  fontWeight: FontWeight.w600,
                  color: ContrastPalette.of(context).textTertiary,
                ),
              ),
            ),
          ],
        ),
      );
}

class _GateSection extends StatelessWidget {
  const _GateSection(this.s, this.icon, this.title, this.body);
  final PatientAppState s;
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: ContrastPalette.of(context).boxBorder,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: ContrastPalette.of(context).accent(s.accent).main),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Typo.subhead(ar: s.rtl).copyWith(fontSize: FontSizes.bodyLg, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
