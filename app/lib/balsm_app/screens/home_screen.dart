import 'package:core/core.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart';
import 'package:profile/profile.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';

import '../app_state.dart';
import '../care/care_entity.dart';
import '../flags.dart';
import '../kit.dart';
import '../responsive.dart';
import '../routes.dart';
import '../widgets/account_switcher.dart';
import 'care_team_screen.dart';
import 'checkin_shared.dart';
import 'day_records_screen.dart';
import 'family/family_account_sheet.dart';
import 'family/profile_bar.dart';
import 'home_widgets.dart';
import 'member_home.dart';
import 'personal_details.dart';
import 'pregnancy/pregnancy_home_card.dart';
import 'profile_subscreens.dart';
import 'records_screen.dart';
import 'report_flow.dart';
import 'restore_home.dart' show RestoreHomeCards;

// The first name under the greeting, between heading and subhead.
const _greetingNameFontSize = 19.0;

/// Home tab — P001 patient-MVP scope.
///
/// Ported onto real providers: the greeting name comes from the account
/// summary (not the sample family-account data), and the status cards reflect
/// real on-device state — onboarding nudges (claim handle, set up the
/// emergency card, add a first medication). Layout follows Claude Design
/// home-v2.jsx HomeScreenV2 (with the v1 app bar): travel banner, the check-in
/// card with streak and week strip, latest readings, three shortcut tiles
/// (care team, nearby, records), then recent reports that open the day
/// detail. From 840 wide it is two columns. Appointments and today's meds
/// live on their own tabs.
///
/// With Mother & Child on (home-mc.jsx), the profile bar sits under the
/// header and, while a family member is the active profile, the member's
/// Home (`HomeMemberV2`, [MemberHomeBody]) replaces the patient's own cards.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    // Real account summary → greeting name. Null while loading / signed out;
    // the greeting label still renders, just without a name.
    final summary = ref.watch(accountSummaryProvider).value;
    final family = s.flags.isOn(AppFlags.motherChild);
    final member = family ? null : s.activeFamilyMember;
    final activeMember = family ? ref.watch(activeFamilyMemberProvider) : null;
    // The greeting and avatar name whoever's record is actually on screen —
    // always the signed-in user, because `selectFamilyMember` is a
    // session-only visual switch that does not re-point the health profile.
    // Naming the selected member here claimed their readings were below when
    // they were the patient's own.
    final displayName = (summary?.displayName ?? '').trim();
    final firstName = displayName.split(' ').first;
    const avatarColor = AppColors.hueAqua;

    // Under a transparent status bar the scrolled cards ran beneath the
    // clock and icons; a strip in the screen's colour keeps them clear.
    final statusBar = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        ContentColumn(
          maxWidth: BalsmWindow.appContentMax,
          child: LayoutBuilder(
            builder: (context, box) {
              // `.hv2 { --g }` — 16 on a phone, 24 from 600; two columns from 840.
              final g = box.maxWidth >= 600 ? 24.0 : 16.0;
              final wide = box.maxWidth >= 840;
              return ListView(
                padding: EdgeInsets.zero,
                children: [
                  const PadTop(),

                  // App bar (Mother and Child canvas, Home header): the 44px
                  // avatar with its status dot opens the account switcher, then
                  // "Good morning" over the account holder's first name. The
                  // canvas ends the row with a bell; it is left out because the
                  // app has no reminders or notifications screen for it to open,
                  // and a button that does nothing tells a screen reader it works.
                  // The same header while a family member is the active profile
                  // (home-mc.jsx `HomeMemberV2` keeps the v1 header): the profile
                  // bar right under it says whose record is on screen.
                  AppBarRow(
                    children: [
                      _AvatarButton(
                        initials: accountInitials(displayName),
                        color: avatarColor,
                        onTap: () => family ? showFamilyAccountSheet(context) : showAccountSwitcher(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: HomeGreeting(firstName: firstName)),
                    ],
                  ),

                  // `UX Enhancement Screens.html` — "Household · active-account
                  // accent": the design keeps whose-data-is-this permanently visible.
                  // Here it says the true thing: the member is selected, but their
                  // record is not on this device yet, so this is still your own.
                  // Without Mother & Child only. With it the data really re-points,
                  // and the profile bar below says whose it is.
                  if (member != null) _ViewingBanner(member: member),

                  if (family) const ProfileBar(family: true),

                  if (activeMember != null) ...[
                    // `MCHomeCards member`: her pregnancy card, when one is
                    // tracked on her profile; never the "start pregnancy" prompt.
                    PregnancyHomeCards(gutter: g, mother: activeMember.id),
                    Padding(
                      padding: EdgeInsetsDirectional.symmetric(horizontal: g),
                      child: MemberHomeBody(member: activeMember, wide: wide),
                    ),
                  ] else ...[
                    const AwayBanner(),

                    // A restore cut short, or this account's backup found after
                    // sign-in carried on without it (design R3.8, R3.9).
                    RestoreHomeCards(gutter: g),

                    // The pregnancy card / "start pregnancy" prompt (design
                    // `MCHomeCards`), on the patient's own profile.
                    if (family) PregnancyHomeCards(gutter: g),

                    Padding(
                      padding: EdgeInsetsDirectional.symmetric(horizontal: g),
                      child: wide
                          ? const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 115,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      _CheckInSection(),
                                      _NudgeSection(),
                                      _LatestMetrics(),
                                    ],
                                  ),
                                ),
                                SizedBox(width: 16),
                                Expanded(
                                  flex: 100,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      _Shortcuts(row: true),
                                      _RecentReports(),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : const Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _CheckInSection(),
                                // Onboarding nudges — driven by real P001 providers
                                // (handle / emergency card / first medication). Each
                                // stays hidden until its provider resolves, so
                                // signed-out never flashes a wrong nudge.
                                _NudgeSection(),
                                _LatestMetrics(),
                                SizedBox(height: 10),
                                _Shortcuts(),
                                _RecentReports(),
                              ],
                            ),
                    ),
                  ],

                  const SizedBox(height: 28),
                ],
              );
            },
          ),
        ),
        if (statusBar > 0)
          PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            height: statusBar,
            child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
          ),
      ],
    );
  }
}

/// On-device emergency-card snapshot for the home nudge. Same seam the
/// emergency/personal-details port uses; `null` when signed out or before a
/// profile exists.
final FutureProvider<EmergencyCardSnapshot?> _homeEmergencySnapshotProvider =
    FutureProvider.autoDispose<EmergencyCardSnapshot?>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;
  return ref.watch(emergencySnapshotReaderProvider).readSnapshot();
});

/// Onboarding nudge cards, gated by real state.
class _NudgeSection extends ConsumerWidget {
  const _NudgeSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);

    // Handle: hide once the account summary carries one.
    final summaryAsync = ref.watch(accountSummaryProvider);
    final needsHandle = summaryAsync.hasValue && summaryAsync.value?.handle == null;

    // Emergency card: nudge until the on-device snapshot has any data.
    final snapshotAsync = ref.watch(_homeEmergencySnapshotProvider);
    final snapshot = snapshotAsync.value;
    final needsEmergencyCard = snapshotAsync.hasValue && (snapshot == null || !snapshot.hasAnyData);

    // First medication: nudge while the med list is empty.
    final medsAsync = ref.watch(medicationListProvider);
    final needsFirstMedication = medsAsync.hasValue && (medsAsync.value?.isEmpty ?? false);

    return Column(
      children: [
        if (needsHandle)
          _Shortcut(
            icon: LucideIcons.atSign,
            iconBg: AppColors.hueMint50,
            iconFg: AppColors.hueMint,
            title: s.strings.home.nudge_handle,
            subtitle: s.strings.home.nudge_handle_sub(s.gender),
            onTap: () => openPersonalDetails(context),
          ),
        if (needsEmergencyCard)
          _Shortcut(
            icon: LucideIcons.shieldAlert,
            iconBg: AppColors.hueAqua50,
            iconFg: AppColors.hueAqua,
            title: s.strings.home.nudge_ec(s.gender),
            subtitle: s.strings.home.nudge_ec_sub(s.gender),
            onTap: () => openEmergency(context),
          ),
        if (needsFirstMedication)
          _Shortcut(
            icon: LucideIcons.pill,
            iconBg: AppColors.hueViolet50,
            iconFg: AppColors.hueViolet,
            title: s.strings.home.nudge_med(s.gender),
            subtitle: s.strings.home.nudge_med_sub,
            onTap: () => s.setTab(AppTab.meds),
          ),
      ],
    );
  }
}

class _AvatarButton extends StatelessWidget {
  const _AvatarButton({
    required this.initials,
    required this.color,
    required this.onTap,
  });
  final String initials;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Semantics(
      // Its own node: otherwise the greeting beside it merges into this button.
      container: true,
      button: true,
      label: s.strings.home.a11y_accounts,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        onTap: onTap,
        scale: 0.95,
        // The 44px avatar sits in a 48×48 tap target: as its own node the
        // button must meet the minimum size by itself.
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Avatar(initials: initials, color: color, fontSize: FontSizes.body, ar: s.rtl),
                // The canvas's status dot: 12px in the accent, ringed in the
                // screen colour so it reads as cut out of the circle.
                PositionedDirectional(
                  bottom: 0,
                  end: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: s.accent.main,
                      shape: BoxShape.circle,
                      border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 2),
                    ),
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

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // One button of its own: the card alone read as plain text with a tap.
    return Semantics(
      container: true,
      button: true,
      child: PCard(
        margin: const EdgeInsetsDirectional.only(top: 14),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        onTap: onTap,
        child: Row(
          children: [
            IconSquare(icon, bg: iconBg, fg: iconFg),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                  ),
                ],
              ),
            ),
            Chevron(rtl: s.rtl),
          ],
        ),
      ),
    );
  }
}

/// The check-in card: today's state, the streak and the last seven days, all
/// from real check-in history.
class _CheckInSection extends ConsumerWidget {
  const _CheckInSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final history = ref.watch(checkInHistoryProvider).value ?? const <CheckIn>[];
    return HomeCheckInCard(
      done: todayCheckIn(history) != null,
      streak: checkInStreak(history),
      week: checkInDays(history, 7),
      onStart: () => openCheckin(context),
      onReview: () => s.setTab(AppTab.trends),
    );
  }
}

/// `.h2-shortcuts` — care team, nearby care and records, each with its real
/// count: the patient's own care team, the directory, their documents.
class _Shortcuts extends ConsumerWidget {
  const _Shortcuts({this.row = false});

  /// List rows for the two-column home instead of three tiles across.
  final bool row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final team = (ref.watch(careTeamProvider).value ?? const <CareProvider>[]).length;
    final nearby = (ref.watch(careDirectoryProvider).value?.entities ?? const <CareEntity>[]).length;
    final records = (ref.watch(recordListProvider).value ?? const <RecordDocument>[]).length;
    final tiles = [
      HomeShortcutTile(
        icon: LucideIcons.stethoscope,
        iconBg: AppColors.hueMint50,
        iconFg: AppColors.hueMint600,
        label: s.strings.profile.p_care,
        count: team,
        unit: s.strings.home.sc_providers_n(team),
        onTap: () => openCareTeam(context),
        row: row,
      ),
      HomeShortcutTile(
        icon: LucideIcons.mapPin,
        iconBg: AppColors.hueBlue50,
        iconFg: AppColors.hueBlue,
        label: s.strings.care.map_nearby,
        count: nearby,
        unit: s.strings.home.sc_places_n(nearby),
        onTap: () => s.setTab(AppTab.map),
        row: row,
      ),
      HomeShortcutTile(
        icon: LucideIcons.folderHeart,
        iconBg: AppColors.hueViolet50,
        iconFg: AppColors.hueViolet,
        label: s.strings.home.sc_records,
        count: records,
        unit: s.strings.home.sc_documents_n(records),
        onTap: () => s.setTab(AppTab.records),
        row: row,
      ),
    ];
    // Large text: three tiles across leave each label a few characters, so
    // they stack full width instead.
    if (row || BalsmWindow.isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...tiles.indexed.expand((e) => [if (e.$1 > 0) const SizedBox(height: 8), e.$2]),
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...tiles.indexed.expand((e) => [if (e.$1 > 0) const SizedBox(width: 8), Expanded(child: e.$2)]),
        ],
      ),
    );
  }
}

/// `.h2-vitals` — the newest value of each reading across check-ins. Hidden
/// until at least one check-in exists, so a new patient sees no empty card.
class _LatestMetrics extends ConsumerWidget {
  const _LatestMetrics();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final history = ref.watch(checkInHistoryProvider).value ?? const <CheckIn>[];
    if (history.isEmpty) return const SizedBox.shrink();
    final r = LatestReadings.from(history);
    final glucose = r.glucose;
    final hasBp = r.systolic != null && r.diastolic != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHead(
          s.strings.checkin.latest,
          action: s.strings.common.see_all,
          onAction: () => s.setTab(AppTab.trends),
        ),
        HomeVitalsCard(
          bp: hasBp ? '${r.systolic}/${r.diastolic}' : null,
          bpHigh: hasBp && VitalLimits.bloodPressureElevated(r.systolic!, r.diastolic!),
          glucose: glucose?.toString(),
          glucoseHigh:
              glucose != null && VitalLimits.glucoseElevated(glucose, r.glucoseContext ?? GlucoseContext.random),
          spo2: r.spo2?.toString(),
          mood: switch (r.mood) { final mood? => moodLabel(s, mood.score), _ => null },
          pain: r.pain == null ? null : '${r.pain!.value}/10',
        ),
      ],
    );
  }
}

/// Last three days with check-ins — Claude Design "recent reports"; one row
/// per day, so several logs on the same date share it. Each row opens
/// [DayRecordsScreen]. Hidden until the patient has logged at least once.
class _RecentReports extends ConsumerWidget {
  const _RecentReports();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final history = ref.watch(checkInHistoryProvider).value ?? const <CheckIn>[];
    if (history.isEmpty) return const SizedBox.shrink();
    final recent = groupCheckInsByDay(history).take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHead(
          s.strings.common.recent,
          action: s.strings.common.see_all,
          onAction: () => s.setTab(AppTab.trends),
        ),
        PCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: recent.indexed
                .map(
                  (e) => CheckInDayRow(
                    day: e.$2,
                    first: e.$1 == 0,
                    onTap: () => DayRecordsScreen.open(context, e.$2),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

/// The design's active-account chrome, told truthfully.
///
/// `selectFamilyMember` is a session-only visual switch — the readings below
/// belong to the signed-in patient whatever the switcher says. Rather than
/// dress the screen in the member's identity (which asserted their data was
/// on screen), this names the member, carries their accent, and states the
/// limit outright. It retires when profile switching actually re-points the
/// data (P00X, which `currentProfileIdProvider` is already shaped for).
class _ViewingBanner extends StatelessWidget {
  const _ViewingBanner({required this.member});
  final FamilyMemberPreview member;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        // The member's own tone, as the design's 3px accent rule does.
        border: BorderDirectional(start: BorderSide(color: member.color, width: 3)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.users, size: 17, color: member.color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.strings.home.viewing_member(member.name),
                  style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  s.strings.home.viewing_own_data(s.gender),
                  style: Typo.metaOf(context, ar: s.rtl).copyWith(height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PButton(
            s.strings.home.viewing_switch_back,
            variant: BtnVariant.ghost,
            size: BtnSize.sm,
            accent: s.accent,
            ar: s.rtl,
            onTap: () => s.selectFamilyMember(null),
          ),
        ],
      ),
    );
  }
}

/// The Home header's greeting by local time (morning until noon, afternoon
/// until 17:00, then evening) in meta size above the account holder's first
/// name (19px bold, display face). With no name — a device-only account can
/// have none — the greeting stands alone.
class HomeGreeting extends StatelessWidget {
  const HomeGreeting({required this.firstName, this.now, super.key});
  final String firstName;

  /// The clock, for tests; the device's local time when null.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final name = firstName.trim();
    final home = s.strings.home;
    final greeting = switch ((now ?? DateTime.now()).hour) {
      >= 5 && < 12 => home.greet_morning,
      >= 12 && < 17 => home.greet_afternoon,
      _ => home.greet_evening,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(greeting, style: Typo.metaOf(context, ar: s.rtl)),
        if (name.isNotEmpty)
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Typo.heading(ar: s.rtl).copyWith(fontSize: _greetingNameFontSize, height: 1.25),
          ),
      ],
    );
  }
}
