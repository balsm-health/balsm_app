import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:sessions/sessions.dart';

import '../app_state.dart';
import '../dev/shake_to_dev_config.dart';
import '../flags.dart';
import '../kit.dart';
import '../own_sync/own_sync_controller.dart';
import '../own_sync/ui/own_sync_words.dart';
import '../responsive.dart';
import '../routes.dart';
import '../shell.dart';
import '../widgets/badges.dart';
import '../widgets/storage_glance_row.dart';
import 'care_team_screen.dart';
import 'ecosystem_sheet.dart';
import 'feedback_sheet.dart';
import 'go_online_sheet.dart';
import 'personal_details.dart';
import 'pregnancy/pregnancy_screen.dart';
import 'profile_subscreens.dart';
import 'remove_device_account.dart';
import 'storage_sheet.dart';

/// Profile tab (home.jsx ProfileScreen) — main screen + language/country sheets.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    // Real account summary → profile head (name + handle). Null while loading /
    // signed out, in which case the head renders neutrally.
    final account = ref.watch(accountSummaryProvider);
    final summary = account.value;
    final displayName = (summary?.displayName ?? '').trim();
    final curLang = s.lang;
    // The clouds with a backup or sync, else this device.
    final clouds = s.ownClouds(ref.watch(ownSyncProvider));
    final stCfg = storageCfg(clouds.firstOrNull ?? s.storageProvider);
    // Design order (home.jsx ProfileScreen): personal → conditions → care →
    // emergency → notif → privacy → feedback → ecosystem → help. Governance
    // (sessions / status / deletion) stays in its own card below.
    final rows = <(IconData, String, VoidCallback, bool)>[
      (LucideIcons.user, 'profile.p_personal', () => openPersonalDetails(context), false),
      (LucideIcons.clipboardList, 'profile.p_cond', () => openMedicalProfile(context), false),
      (LucideIcons.stethoscope, 'profile.p_care', () => openCareTeam(context), false),
      (LucideIcons.siren, 'profile.p_emergency', () => openEmergency(context), true),
      // Reminders has no screen yet: hidden rather than a row that does
      // nothing when tapped.
      (
        LucideIcons.shieldCheck,
        'profile.p_privacy',
        () => openPrivacyData(context, onDeleteAccount: () => openAccountDeletion(context)),
        false
      ),
      (LucideIcons.star, 'feedback.fb_row', () => showFeedbackSheet(context), false),
      (LucideIcons.flower2, 'ecosystem.eco_row', () => showEcosystemSheet(context), false),
      // Help opens Service status, which carries the support address.
      (
        LucideIcons.lifeBuoy,
        'profile.p_help',
        () => _pushGovernance(context, const StatusScreen(), name: 'status'),
        false
      ),
    ];
    return ContentColumn(
      maxWidth: 720,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const PadTop(),
          AppBarRow(
            children: [
              Expanded(
                child: RouteTitle(
                  child: Text(
                    s.strings.common.profile,
                    style: Typo.heading(ar: s.rtl).copyWith(fontSize: FontSizes.heading),
                  ),
                ),
              ),
              // `home.jsx` moved QR sharing here from Account details. One
              // label: wrapping it in a second one read "Share QR, QR code".
              RoundBtn(
                icon: LucideIcons.qrCode,
                semanticLabel: s.strings.profile.pd_share_qr,
                onTap: () => openQrShare(context, s: s, name: displayName),
              ),
            ],
          ),

          // Profile head — real account summary (name + handle) plus the
          // patient's own chronic conditions (`.profile-head`). Everything here
          // is real data: the design's "patient since" line has no counterpart
          // on AccountSummary, so it is omitted rather than fabricated.
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 20),
            child: Column(
              children: [
                // Decorative: the screen's title and the name under it say
                // whose profile this is; "Your account, image" added nothing.
                ExcludeSemantics(
                  child: Avatar(
                    initials: accountInitials(displayName),
                    color: AppColors.hueAqua,
                    size: 84,
                    fontSize: FontSizes.display,
                    ar: s.rtl,
                  ),
                ),
                if (displayName.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    displayName,
                    style: Typo.title(ar: s.rtl).copyWith(fontSize: FontSizes.title, fontWeight: FontWeight.w800),
                  ),
                ],
                // A failed `GET /account/self` used to render exactly like a
                // signed-out or still-loading head — a nameless avatar, forever,
                // with no way to retry. Say so, and offer the retry.
                if (account.hasError) ...[
                  const SizedBox(height: 14),
                  Text(
                    s.strings.profile.acct_load_failed,
                    textAlign: TextAlign.center,
                    style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                  ),
                  const SizedBox(height: 8),
                  PButton(
                    s.strings.profile.acct_retry,
                    icon: LucideIcons.rotateCcw,
                    variant: BtnVariant.soft,
                    size: BtnSize.sm,
                    accent: s.accent,
                    ar: s.rtl,
                    onTap: () => refreshAccountSummary(ref),
                  ),
                ],
                // The handle doubles as the QR entry point — tapping it opens
                // the same sheet as the app-bar button.
                if (summary?.handle != null && summary!.handle!.isNotEmpty) ...[
                  // 3, not 10: the pill sits centred in a 48dp target.
                  const SizedBox(height: 3),
                  _HandleQrPill(handle: summary.handle!, name: displayName),
                ],
                // `.profile-head .chip-wrap` — the patient's own chronic
                // conditions. Real on-device PHI shown to the data subject; the
                // strip stays hidden until the profile actually has conditions,
                // so nothing is ever fabricated. (There is no "patient since"
                // line: AccountSummary carries no creation date, and inventing
                // one would be fake data.)
                const _ConditionChips(),
              ],
            ),
          ),

          // Completion card — profile setup left the registration flow;
          // shown only while a mandatory field is actually missing, and it
          // names what's left.
          if (ref.watch(profileGapsProvider).value case final gaps? when gaps.isNotEmpty)
            _CompleteProfileCard(gaps: gaps),

          // Language + country
          _ListCard(
            children: [
              _ListRow(
                icon: LucideIcons.languages,
                label: s.strings.profile.p_lang,
                trailing: curLang.nativeName,
                first: true,
                onTap: () => _showLanguageSheet(context),
              ),
              _ListRow(
                icon: s.isHomeCountry ? LucideIcons.mapPin : LucideIcons.plane,
                label: s.strings.profile.p_country,
                trailing: s.country.name(kCatalog, locale: s.lang.value),
                iconBg: s.isHomeCountry ? null : AppColors.sun500,
                iconFg: s.isHomeCountry ? null : AppColors.white,
                onTap: () => _showCountrySheet(context),
              ),
            ],
          ),

          // Storage — opens the backup/sync sheet (connect iCloud / Google Drive).
          _ListCard(
            children: [
              if (s.backup.featureOn)
                StorageGlanceRow(onTap: () => openStorageAndSync(context))
              else
                _ListRow(
                  icon: stCfg.icon,
                  label: s.strings.storage.storage,
                  iconBg: stCfg.bg,
                  iconFg: stCfg.color,
                  trailingWidget: Pill(
                    clouds.length > 1
                        ? s.strings.own_sync.clouds(clouds.length)
                        : (clouds.firstOrNull ?? s.storageProvider).label(s.strings.storage),
                    dot: false,
                    ar: s.rtl,
                  ),
                  first: true,
                  onTap: () => openStorageAndSync(context),
                ),
              // Device-only accounts: the way to a server account (Balsm Cloud,
              // sharing). Same row widget as Storage, directly beneath it.
              if (s.accountMode == AccountMode.deviceOnly)
                _ListRow(
                  icon: LucideIcons.cloud,
                  label: s.strings.offline.go_row,
                  sub: s.strings.offline.go_row_sub,
                  onTap: () => showGoOnlineSheet(context),
                ),
            ],
          ),

          // Menu
          _ListCard(
            children: [
              ...rows.indexed.expand(
                (entry) => [
                  _ListRow(
                    icon: entry.$2.$1,
                    label: s.t(entry.$2.$2),
                    first: entry.$1 == 0,
                    onTap: entry.$2.$3,
                    iconBg: entry.$2.$4 ? AppColors.dangerBackground : null,
                    iconFg: entry.$2.$4 ? AppColors.danger : null,
                    labelColor: entry.$2.$4 ? AppColors.danger : null,
                  ),
                  // Mother & Child: pregnancy after the medical profile, as in
                  // the design (home-base-mc.jsx `mc_preg`).
                  if (entry.$2.$2 == 'profile.p_cond' && s.flags.isOn(AppFlags.motherChild)) const _PregnancyRow(),
                ],
              ),
            ],
          ),

          // Account & security — real governance screens (sessions, service
          // status, account deletion). Flutter-only extras; not in the design
          // profile list. These push the module screens (their own design
          // system + re-auth).

          // → StatusScreen hop.
          _ListCard(
            children: [
              // Devices & sessions is hidden for now; its screen and route stay
              // in place for when it returns.
              _ListRow(
                icon: LucideIcons.activity,
                label: s.strings.nav.gov_status,
                first: true,
                onTap: () => _pushGovernance(context, const StatusScreen(), name: 'status'),
              ),
              // Deletion drives declarative go_router nav (goNamed('deletion.confirm'|
              // '.cancelled') + go('/')). It is hosted in a scoped GoRouter whose
              // deletion screens nest under an invisible exit-base, so every pop and
              // every go('/') resolves — see [_pushDeletionRouted].
              _ListRow(
                icon: LucideIcons.trash2,
                label: s.strings.nav.gov_delete,
                iconBg: AppColors.dangerBackground,
                iconFg: AppColors.danger,
                labelColor: AppColors.danger,
                onTap: () => _pushDeletionRouted(context),
              ),
              // Dev-only API server switcher (Local / Staging / Prod / custom). Gated
              // on serverSwitchingEnabled (dev/staging), so it never renders in prod.
              // (Prod can still reach the read-only Dev Config via the shake gesture.)
              // The choice persists (reconfigure) and survives relaunch (init() in
              // main). ServerSelectorScreen owns its Scaffold + Navigator.pop, so the
              // plain _pushGovernance push is sufficient.
              // A real phone opens Dev Config (and its server switch) with a
              // shake; the English dev row only shows where a shake can't —
              // emulators, desktop, web — as the Welcome screen's pill does.
              if (FlavorConfig.current.serverSwitchingEnabled && ref.watch(canShakeProvider).value == false)
                _ListRow(
                  icon: LucideIcons.server,
                  label: 'Switch server (dev)',
                  onTap: () => _pushGovernance(
                    context,
                    ServerSelectorScreen(
                      controller: ref.watch(balsmApiControllerProvider),
                    ),
                    name: 'dev/server_selector',
                  ),
                ),
            ],
          ),

          // Sign out. A device-only account has no session to end on a
          // server and nowhere else to sign back in, so for it Sign out locks
          // the app: back to Unlock, exactly as every cold start opens, with
          // nothing deleted (#122).
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, s.accountMode == AccountMode.deviceOnly ? 12 : 24),
            child: PButton(
              s.strings.profile.p_signout,
              icon: LucideIcons.logOut,
              variant: BtnVariant.secondary,
              block: true,
              ar: s.rtl,
              color: AppColors.danger,
              onTap: () async {
                if (s.accountMode == AccountMode.deviceOnly) return lockDeviceAccount(s);
                // Clears tokens + best-effort server sign-out + publishes
                // UserSignedOut (the main listener clears currentUserId).
                await ref.read(signOutUseCaseProvider).call();
                // Account-scoped UI state must not leak to the next account.
                s.resetForSignOut();
                if (context.mounted) s.go(AppRoutes.welcome);
              },
            ),
          ),

          // A device-only account exists only on this phone, so it can also be
          // removed from it (rows, files, keys) after a confirmation. The
          // server is never called.
          if (s.accountMode == AccountMode.deviceOnly)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 24),
              child: PButton(
                s.strings.auth.remove_device_account,
                icon: LucideIcons.trash2,
                variant: BtnVariant.secondary,
                block: true,
                ar: s.rtl,
                color: AppColors.danger,
                onTap: () async {
                  if (!await confirmRemoveDeviceAccount(context, s) || !context.mounted) return;
                  final deletesSynced = await askAboutSyncedCopy(context, ref, s);
                  if (deletesSynced == null || !context.mounted) return;
                  if (!await guardRemovalWithBackup(context, ref)) return;
                  if (!await removeDeviceAccount(ref, s, deletesSyncedCopy: deletesSynced) && context.mounted) {
                    ScaffoldMessenger.maybeOf(context)
                        ?.showSnackBar(SnackBar(content: Text(s.strings.offline.merge_failed(s.gender))));
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Pushes a real governance module screen (sessions / deletion / status) as a
/// full-screen route on the root navigator, wrapped in the app's [Directionality]
/// and [AdaptiveFrame] so it width-caps on tablet/desktop. Mirrors the
/// lockout / 404 → [StatusScreen] hop. The pushed screens carry their own
/// design system (BalsmAppBar / AppColors) and, for deletion, their own
/// re-auth — none of which is touched here.
/// [name] is the screen name product analytics logs.
void _pushGovernance(BuildContext context, Widget screen, {required String name}) {
  final s = AppScope.of(context);
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      settings: RouteSettings(name: name),
      builder: (_) => Directionality(textDirection: s.dir, child: AdaptiveFrame(child: screen)),
    ),
  );
}

/// Pushes the real [SessionsScreen] wrapped in a SMALL, SCOPED [GoRouter] so its
/// AppBar back button (`context.pop()`) resolves.
///
/// The prototype shell has NO GoRouter mounted (it navigates via plain
/// [Navigator] + `PatientAppState.route`), so pushing [SessionsScreen] raw makes
/// its `context.pop()` throw at runtime ("no GoRouter"). Here it is hosted in a
/// throwaway [GoRouter] whose navigator holds an invisible exit-base BENEATH the
/// screen — so `context.pop()` has something to pop to (go_router 14.x throws
/// `GoError('There is nothing to pop')` on a single-page stack). Popping the
/// screen reveals the base; [_ScopedShellExitObserver] then dismisses the outer
/// route, returning to the prototype shell. Look is unchanged
/// (Directionality + [AdaptiveFrame]), matching [_pushGovernance].
///
/// Sessions has a single route whose ONLY navigation is `context.pop()`, so the
/// one-shot exit observer suffices. Deletion drives a multi-screen declarative
/// flow (`goNamed` + `go('/')`); it uses the richer [_pushDeletionRouted] host.
// Unreachable until Sessions returns to Profile.
// coverage:ignore-start
// ignore: unused_element -- Sessions is hidden from Profile for now; kept for its return.
void _pushSessionsRouted(BuildContext context) {
  final s = AppScope.of(context);
  final theme = Theme.of(context);
  final rootNav = Navigator.of(context, rootNavigator: true);
  final router = GoRouter(
    initialLocation: '/sessions',
    observers: [
      _ScopedShellExitObserver(() {
        // Defer to avoid re-entrant navigation during the scoped pop.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (rootNav.canPop()) rootNav.pop();
        });
      }),
    ],
    routes: [
      GoRoute(
        // Invisible exit-base: the page revealed when SessionsScreen pops.
        path: '/',
        builder: (_, __) => const SizedBox.shrink(),
        routes: [
          // Relative child so the initial stack is [base, SessionsScreen] and
          // `context.pop()` from the screen lands on the base (then exits).
          GoRoute(
            path: 'sessions',
            builder: (_, __) => const SessionsScreen(),
          ),
        ],
      ),
    ],
  );
  rootNav.push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'profile/sessions'),
      builder: (_) => MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: theme,
        routerConfig: router,
        builder: (_, child) => Directionality(
          textDirection: s.dir,
          child: AdaptiveFrame(child: child ?? const SizedBox.shrink()),
        ),
      ),
    ),
  );
}

/// One-shot observer for the scoped sessions router. The only pop its navigator
/// can see is [SessionsScreen] → exit-base (the back button) — its confirm
/// dialogs use the root navigator — so the first pop means "leave sessions":
/// dismiss the outer route back to the prototype shell. One-shot so the pops
/// fired while the scoped router is torn down are ignored.
class _ScopedShellExitObserver extends NavigatorObserver {
  _ScopedShellExitObserver(this.onExit);
  final VoidCallback onExit;
  bool _done = false;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_done) return;
    _done = true;
    onExit();
  }
}
// coverage:ignore-end

/// Pushes the real deletion flow (request → confirm → cancelled) hosted in a
/// scoped [GoRouter], so its declarative navigation resolves without the
/// prototype shell owning a router.
///
/// The deletion screens nest under an invisible exit-base at `/`:
///
///     /                       (SizedBox.shrink — the exit sentinel)
///       deletion/request      DeleteAccountScreen   [deletion.request]
///         confirm             DeletionConfirmScreen [deletion.confirm]
///         cancelled           DeletionCancelledScreen [deletion.cancelled]
///
/// so every stack always carries the base beneath the visible screen. Each
/// screen's `context.pop()` therefore has a target; `goNamed('deletion.confirm'
/// | 'deletion.cancelled')` resolve by name; and `context.go('/')` (or a back
/// out of the first screen) lands on the base — [_ScopedDeletionHost] watches
/// the router and, the moment the location returns to `/`, dismisses the outer
/// route back to the prototype shell.
void openAccountDeletion(BuildContext context) => _pushDeletionRouted(context);

void _pushDeletionRouted(BuildContext context) {
  final s = AppScope.of(context);
  final theme = Theme.of(context);
  final rootNav = Navigator.of(context, rootNavigator: true);
  final container = ProviderScope.containerOf(context, listen: false);
  rootNav.push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'profile/delete_account'),
      builder: (_) => _ScopedDeletionHost(
        dir: s.dir,
        theme: theme,
        accent: s.accent,
        // Dev builds' "Delete now": the account is gone, so clear the local
        // session (tokens + UserSignedOut, then reset account-scoped UI) and
        // land on Welcome. No server sign-out: there is no account left to
        // sign out of.
        deleteNowEnabled: s.flags.isOn(AppFlags.accountDeleteNow),
        onDeletedNow: () async {
          await container.read(signOutUseCaseProvider).call(serverSignOut: false);
          s.resetForSignOut();
          if (rootNav.canPop()) rootNav.pop();
          s.go(AppRoutes.welcome);
        },
        onExit: () {
          // Defer to avoid re-entrant navigation during the scoped route change.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (rootNav.canPop()) rootNav.pop();
          });
        },
      ),
    ),
  );
}

/// Owns the throwaway [GoRouter] for the deletion flow and exits back to the
/// shell when the scoped location returns to the invisible base (`/`). Stateful
/// so the router + its delegate listener live and die with the pushed route.
class _ScopedDeletionHost extends StatefulWidget {
  const _ScopedDeletionHost({
    required this.dir,
    required this.theme,
    required this.accent,
    required this.onExit,
    required this.onDeletedNow,
    required this.deleteNowEnabled,
  });
  final TextDirection dir;
  final ThemeData theme;

  /// The app accent. This host is pushed on the root navigator, above the
  /// shell's [AccentScope], so it publishes the accent again — without it the
  /// deletion screens' [PButton]s fell back to blue.
  final Accent accent;
  final VoidCallback onExit;
  final Future<void> Function() onDeletedNow;
  final bool deleteNowEnabled;
  @override
  State<_ScopedDeletionHost> createState() => _ScopedDeletionHostState();
}

class _ScopedDeletionHostState extends State<_ScopedDeletionHost> {
  late final GoRouter _router;
  bool _exited = false;

  @override
  void initState() {
    super.initState();
    _router = GoRouter(
      initialLocation: '/deletion/request',
      routes: [
        GoRoute(
          // Invisible exit sentinel: reaching `/` means "leave deletion".
          path: '/',
          builder: (_, __) => const SizedBox.shrink(),
          routes: [
            GoRoute(
              path: 'deletion/request',
              name: 'deletion.request',
              builder: (_, __) => const DeleteAccountScreen(),
              // Nested so the stack is [base, request, …] and each pop resolves.
              routes: [
                GoRoute(
                  path: 'confirm',
                  name: 'deletion.confirm',
                  builder: (_, __) => DeletionConfirmScreen(
                    onDeletedNow: widget.onDeletedNow,
                    deleteNowEnabled: widget.deleteNowEnabled,
                  ),
                ),
                GoRoute(
                  path: 'cancelled',
                  name: 'deletion.cancelled',
                  builder: (_, __) => const DeletionCancelledScreen(),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    _router.routerDelegate.addListener(_onRouteChanged);
  }

  void _onRouteChanged() {
    if (_exited) return;
    if (_router.routerDelegate.currentConfiguration.uri.path == '/') {
      _exited = true;
      widget.onExit();
    }
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_onRouteChanged);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: widget.theme,
      routerConfig: _router,
      builder: (_, child) => Directionality(
        textDirection: widget.dir,
        child: AccentScope(
          accent: widget.accent,
          child: AdaptiveFrame(child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => PCard(
        margin: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: Column(children: children),
        ),
      );
}

/// Profile → Pregnancy: the current week, or "Off"; opens the tracker or
/// the start screen.
class _PregnancyRow extends ConsumerWidget {
  const _PregnancyRow();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final p = s.strings.pregnancy;
    final preg = ref.watch(activePregnancyProvider);
    return _ListRow(
      icon: LucideIcons.sprout,
      label: p.title,
      trailing: preg == null ? p.row_off : p.week_n(preg.infoOn(DateTime.now()).week),
      onTap: () => openPregnancy(context, ref),
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({
    required this.icon,
    required this.label,
    this.sub,
    this.trailing,
    this.trailingWidget,
    this.onTap,
    this.iconBg,
    this.iconFg,
    this.labelColor,
    this.first = false,
  });
  final IconData icon;
  final String label;

  /// Optional second line under [label].
  final String? sub;
  final String? trailing;
  final Widget? trailingWidget;
  final VoidCallback? onTap;
  final Color? iconBg;
  final Color? iconFg;
  final Color? labelColor;
  final bool first;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final large = BalsmWindow.isLargeText(context);
    final value = switch (trailing) {
      final trailing? => Text(
          trailing,
          style: Typo.bodySm(ar: s.rtl)
              .copyWith(fontWeight: FontWeight.w600, color: ContrastPalette.of(context).textTertiary),
        ),
      null => null,
    };
    // `.list-row:active { background: ink50 }`. One button that reads its
    // label and current value together ("Language, English").
    return MergeSemantics(
      child: Semantics(
        container: true,
        button: true,
        child: PressHighlight(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: AppColors.ink100))),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            child: Row(
              children: [
                IconSquare(icon, bg: iconBg ?? s.accent.bg, fg: iconFg ?? s.accent.d, size: 34, radius: AppRadii.sm),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: Typo.body(ar: s.rtl)
                            .copyWith(fontWeight: FontWeight.w500, color: labelColor ?? AppColors.textPrimary),
                      ),
                      if (sub case final sub?)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(sub, style: Typo.metaOf(context, ar: s.rtl)),
                        ),
                      // Large text: the value goes under the label instead of
                      // squeezing it from the end.
                      if (large && value != null) Padding(padding: const EdgeInsets.only(top: 2), child: value),
                      if (trailingWidget case final trailingWidget? when large)
                        Padding(padding: const EdgeInsets.only(top: 4), child: trailingWidget),
                    ],
                  ),
                ),
                if (trailingWidget case final trailingWidget? when !large) trailingWidget,
                if (!large && value != null)
                  Padding(padding: const EdgeInsetsDirectional.only(end: 8, start: 8), child: value),
                Chevron(rtl: s.rtl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.profile-head .chip-wrap` — the patient's chronic conditions as centred
/// badges (`--balsm-ink-100` on `--balsm-ink-700`). Renders nothing until the
/// on-device health profile actually holds conditions.
/// Post-signup "complete your profile" card (design: home.jsx ProfileScreen,
/// `!profileComplete` accent card). Opens Personal details; disappears after
/// the first successful save.
/// Post-signup "complete your profile" card (design: home.jsx ProfileScreen,
/// `!profileComplete` accent card). Opens Personal details; disappears once
/// every mandatory field is filled.
class _CompleteProfileCard extends StatelessWidget {
  const _CompleteProfileCard({required this.gaps});
  final Set<ProfileGap> gaps;

  String _label(PatientAppState s, ProfileGap g) => switch (g) {
        ProfileGap.name => s.strings.profile.pc_f_name,
        ProfileGap.dateOfBirth => s.strings.profile.pc_f_dob,
        ProfileGap.gender => s.strings.profile.pc_f_gender,
        ProfileGap.bloodType => s.strings.profile.pc_f_blood,
      };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final sep = s.lang.listSeparator;
    final missing = s.strings.profile.pc_missing(gaps.map((g) => _label(s, g)).join(sep));
    // Route to where the gap actually gets filled: blood type lives on the
    // Medical profile screen; everything else is Personal details.
    final onlyBlood = gaps.length == 1 && gaps.contains(ProfileGap.bloodType);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 14),
      child: Material(
        color: s.accent.bg,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Semantics(
          container: true,
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            onTap: () => onlyBlood ? openMedicalProfile(context) : openPersonalDetails(context),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: s.accent.main, borderRadius: BorderRadius.circular(AppRadii.md)),
                    child: const Icon(LucideIcons.userRoundPen, size: 20, color: AppColors.white),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.strings.profile.pc_title(s.gender),
                          style:
                              Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          missing,
                          style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Icon(forwardChevron(context), size: 18, color: ContrastPalette.of(context).textTertiary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConditionChips extends ConsumerWidget {
  const _ConditionChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final conditions = ref.watch(healthProfileProvider).value?.conditions ?? const [];
    if (conditions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          ...conditions.map(
            (c) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(color: AppColors.ink100, borderRadius: BorderRadius.circular(AppRadii.pill)),
              child: Text(
                c.name,
                style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.ink700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Language sheet ───────────────────────────────────────────
void _showLanguageSheet(BuildContext context) {
  final s = AppScope.of(context);
  unawaited(
    showAppSheet<void>(
      context,
      name: 'profile/language',
      textDirection: s.dir,
      builder: (ctx) => _SheetShell(
        title: s.strings.settings.choose_lang(s.gender),
        children: [
          ...LanguageCode.supported.indexed.map(
            (e) => _SelectRow(
              label: e.$2.nativeName,
              // The language's name in the app's language, under its own
              // name; left out where they are the same word ("English").
              sub: switch (e.$2.name(kCatalog, locale: s.lang.value)) {
                final n when n == e.$2.nativeName => null,
                final n => n,
              },
              code: e.$2.value.toUpperCase(),
              selected: e.$2 == s.lang,
              last: e.$1 == LanguageCode.supported.length - 1,
              badge: e.$2.isFullySupported ? s.strings.settings.lang_full : s.strings.settings.lang_beta,
              badgeOk: e.$2.isFullySupported,
              enabled: e.$2.isFullySupported,
              onTap: e.$2.isFullySupported
                  ? () {
                      s.setLang(e.$2);
                      Navigator.pop(ctx);
                    }
                  : null,
            ),
          ),
        ],
      ),
    ),
  );
}

void _showCountrySheet(BuildContext context) {
  final s = AppScope.of(context);
  unawaited(
    showAppSheet<void>(
      context,
      name: 'profile/country',
      textDirection: s.dir,
      builder: (ctx) => _SheetShell(
        title: s.strings.settings.choose_country,
        subtitle: s.strings.settings.travel_help,
        children: [
          ...CountryCode.known.indexed.map(
            (e) => _SelectRow(
              label: e.$2.name(kCatalog, locale: s.lang.value),
              sub: '${e.$2.dialCode}   ${s.strings.emergency.emergency} ${e.$2.emergencyNumber}',
              code: e.$2.value.toUpperCase(),
              codeMono: true,
              selected: e.$2 == s.country,
              last: e.$1 == CountryCode.known.length - 1,
              badge: e.$2 == kHomeCountry ? s.strings.settings.home_country : null,
              onTap: () {
                s.setCountry(e.$2);
                Navigator.pop(ctx);
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _SheetShell extends StatelessWidget {
  const _SheetShell({required this.title, required this.children, this.subtitle});
  final String title;
  final String? subtitle;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      padding: const EdgeInsets.only(bottom: 38),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          const SheetGrab(),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    container: true,
                    header: true,
                    child: Text(title, style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
          if (subtitle case final subtitle?)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 20, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  subtitle,
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 12), children: children),
          ),
        ],
      ),
    );
  }
}

class _SelectRow extends StatelessWidget {
  const _SelectRow({
    required this.label,
    this.sub,
    this.code,
    this.codeMono = false,
    this.selected = false,
    this.last = false,
    this.badge,
    this.badgeOk = true,
    this.enabled = true,
    this.onTap,
  });
  final String label;
  final String? sub;

  /// Leading 44px tile — the language/ISO code, tinted when the row is active.
  final String? code;
  final bool codeMono;
  final bool selected;

  /// Last row in the list: no hairline underneath.
  final bool last;
  final String? badge;
  final bool badgeOk;
  final bool enabled;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // At large text a badge beside the name squeezes the name until it breaks
    // mid-word ("Engl/ish"): it goes under the name instead. At the designed
    // size it stays in the row.
    final large = BalsmWindow.isLargeText(context);
    final pill = switch (badge) {
      final badge? => Pill(badge, kind: badgeOk ? PillKind.neutral : PillKind.warn, dot: false, ar: s.rtl),
      null => null,
    };
    // One choice in a list: a button that says whether it is the current one.
    // The code tile repeats the label ("EN" beside "English"), so it is not read.
    return MergeSemantics(
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        enabled: enabled,
        inMutuallyExclusiveGroup: true,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: PressHighlight(
            onTap: onTap,
            radius: AppRadii.md,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: AppColors.ink50))),
              child: Row(
                children: [
                  if (code case final code?) ...[
                    ExcludeSemantics(
                      child: Container(
                        // At large text the code outgrows a fixed 44px tile
                        // and is clipped: the tile grows around it instead.
                        width: large ? null : 44,
                        height: large ? null : 44,
                        constraints: large ? const BoxConstraints(minWidth: 44, minHeight: 44) : null,
                        padding: large ? const EdgeInsetsDirectional.all(6) : null,
                        alignment: large ? null : Alignment.center,
                        decoration: BoxDecoration(
                          color: selected ? s.accent.bg : AppColors.ink50,
                          borderRadius: BorderRadius.circular(AppRadii.md),
                        ),
                        child: Center(
                          widthFactor: 1,
                          heightFactor: 1,
                          child: codeMono
                              ? Text(
                                  code,
                                  style: Typo.num(
                                    size: 15,
                                    color: selected ? s.accent.d : ContrastPalette.of(context).textSecondary,
                                  ),
                                )
                              : Text(
                                  code,
                                  style: Typo.display(ar: s.rtl).copyWith(
                                    fontSize: FontSizes.subheadSm,
                                    fontWeight: FontWeight.w700,
                                    color: selected ? s.accent.d : ContrastPalette.of(context).textSecondary,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style:
                              Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        if (sub case final sub?)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(top: 3),
                            child: Text(
                              sub,
                              style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                            ),
                          ),
                        if (pill != null && large)
                          Padding(padding: const EdgeInsetsDirectional.only(top: 6), child: pill),
                      ],
                    ),
                  ),
                  if (pill != null && !large)
                    Padding(padding: const EdgeInsetsDirectional.only(end: 8, start: 8), child: pill),
                  if (selected)
                    Icon(LucideIcons.checkCircle2, size: 22, color: ContrastPalette.of(context).accent(s.accent).main),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.profile-head` — the patient's handle as a tappable accent pill that opens
/// their shareable QR. Latin either way, so it stays LTR in Arabic.
class _HandleQrPill extends StatelessWidget {
  const _HandleQrPill({required this.handle, required this.name});
  final String handle;
  final String name;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Semantics(
      container: true,
      label: s.strings.profile.pd_share_qr,
      button: true,
      child: Pressable(
        onTap: () => openQrShare(context, s: s, name: name),
        // The 34dp pill, centred in a 48dp touch target.
        // Floors, not fixed heights, so the handle is not clipped at large
        // system text.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
          child: Center(
            widthFactor: 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              decoration: BoxDecoration(
                color: s.accent.bg,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(color: AppColors.ink100),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.qrCode, size: 15, color: s.accent.d),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        '@$handle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            Typo.num(size: FontSizes.bodySm, color: s.accent.d).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
