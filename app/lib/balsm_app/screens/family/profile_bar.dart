import 'dart:async';
import 'package:core/core.dart';
import 'package:family/family.dart';
import 'package:family_link/family_link.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../flags.dart';
import '../../kit.dart';
import 'family_kit.dart';
import 'family_screen.dart';

/// Active-profile bar (mother-child.jsx `MCProfileBar`): under the Home header
/// and on the Meds and Records tabs, so it is always clear whose data is on
/// screen. A pill — bordered on your own profile, the member's tone on theirs —
/// with a 30px avatar, "Viewing `<whose>`", the other members' avatars and
/// "Family ⌄" ([family]) or "Change ⌄". Tapping it opens the people picker.
class ProfileBar extends ConsumerWidget {
  const ProfileBar({super.key, this.family = false});
  final bool family;

  /// Avatar size and overlap of the other members' stack (`size 22`,
  /// `marginInlineStart: -8`).
  static const _stackSize = 22.0;
  static const _stackStep = 14.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final f = s.strings.family;
    final m = ref.watch(activeFamilyMemberProvider);
    final tone = m == null ? null : toneColors(m.tone);
    // The other people you look after, as a small overlapping stack before
    // the label, so the bar says there is someone else to switch to.
    final others = (ref.watch(familyMembersProvider).value ?? const <FamilyMember>[])
        .where((x) => x.kind == ProfileKind.dependent && x.id != m?.id)
        .take(3)
        .toList();
    // The ring separating the stacked avatars is the bar's own background.
    final ring = m == null ? AppColors.ink50 : s.accent.bg;
    // A link request waiting for this account's answer (pulled — no push).
    final waiting = familyLinkOn(s.flags) && (ref.watch(familyLinksProvider).value?.awaitingMe.isNotEmpty ?? false);
    // The avatar's own "Your account" image and the trailing "Family" /
    // "Change" word are drawn only: the button's label already says both.
    final avatar = ExcludeSemantics(child: m == null ? const SelfAvatar() : MemberAvatar(m));
    // Large text: the "Change" action goes under the label and the decorative
    // avatar stack is left out, so who is on screen reads in whole words.
    final large = BalsmWindow.isLargeText(context);
    final change = ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              family ? f.bar_family : f.bar_change,
              style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: tone?.ink ?? s.accent.d),
            ),
          ),
          const SizedBox(width: 2),
          Icon(LucideIcons.chevronDown, size: 16, color: tone?.ink ?? s.accent.d),
        ],
      ),
    );
    return Semantics(
      container: true,
      button: true,
      label: waiting ? '${f.bar_a11y}. ${f.link_dot_a11y}' : f.bar_a11y,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 14),
        child: Pressable(
          onTap: () => showProfilePicker(context),
          scale: 0.99,
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(5, 5, 14, 5),
            decoration: BoxDecoration(
              color: tone?.bg ?? AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(
                color: m == null ? ContrastPalette.of(context).border : Colors.transparent,
                width: ContrastPalette.of(context).borderWidth,
              ),
            ),
            child: Row(
              children: [
                if (!waiting)
                  avatar
                else
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      avatar,
                      PositionedDirectional(
                        top: -2,
                        end: -2,
                        child: Container(
                          key: const ValueKey('family-link-dot'),
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: AppColors.danger,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.white, width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '${f.bar_viewing(s.gender)} '),
                            TextSpan(
                              text: m == null
                                  ? f.bar_your_profile
                                  : '${m.shortName} · ${relationLabel(s, m.relationship, m.sex)}',
                              // "·" is read aloud as "dot".
                              semanticsLabel:
                                  m == null ? null : '${m.shortName} ${relationLabel(s, m.relationship, m.sex)}',
                              style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                            ),
                          ],
                        ),
                        // Whose record is on screen is never cut short; it wraps.
                        style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
                      ),
                      if (large) ...[const SizedBox(height: 2), change],
                    ],
                  ),
                ),
                if (others.isNotEmpty && !large) ...[
                  const SizedBox(width: 10),
                  ExcludeSemantics(
                    child: SizedBox(
                      width: _stackSize + _stackStep * (others.length - 1),
                      height: _stackSize,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          ...others.indexed.map((e) {
                            final (i, x) = e;
                            return PositionedDirectional(
                              start: _stackStep * i,
                              top: 0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [BoxShadow(color: ring, spreadRadius: 2)],
                                ),
                                child: MemberAvatar(x, size: _stackSize),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ],
                if (!large) ...[const SizedBox(width: 10), change],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// People picker (`MCPickerSheet`) — lists people, never accounts. Choosing
/// one re-points the active profile, so every profile-scoped screen follows.
Future<void> showProfilePicker(BuildContext context) {
  final s = AppScope.of(context);
  return showAppSheet<void>(
    context,
    name: 'family/profile_picker',
    textDirection: s.dir,
    builder: (_) => const _PickerSheet(),
  );
}

class _PickerSheet extends ConsumerWidget {
  const _PickerSheet();

  Future<void> _pick(BuildContext context, WidgetRef ref, HealthProfileId? id) async {
    final switcher = ref.read(activeProfileSwitcherProvider);
    Navigator.pop(context);
    if (id == null) {
      await switcher.selectSelf();
    } else {
      await switcher.select(id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final f = s.strings.family;
    final active = ref.watch(activeFamilyMemberProvider);
    final sections = ref.watch(familySectionsProvider) ?? const [];
    final name = (ref.watch(accountSummaryProvider).value?.displayName ?? '').trim();
    final now = DateTime.now();
    return FamilySheet(
      title: f.picker_title(s.gender),
      sub: f.picker_sub(s.gender),
      children: [
        _Card([
          _PickRow(
            avatar: const SelfAvatar(size: 40),
            name: name,
            sub: f.picker_you(s.gender),
            subLabel: f.picker_you_a11y(s.gender),
            on: active == null,
            onTap: () => _pick(context, ref, null),
          ),
        ]),
        ...sections.expand(
          (section) => [
            GroupHead(label: groupLabel(s, section.group), count: section.members.length),
            _Card(
              section.members
                  .map<Widget>(
                    (m) => _PickRow(
                      avatar: MemberAvatar(m, size: 40),
                      name: m.displayName,
                      sub: memberSubtitle(s, m, now),
                      on: active?.id == m.id,
                      onTap: () => _pick(context, ref, m.id),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
        const SizedBox(height: 14),
        PButton(
          f.manage_family,
          icon: LucideIcons.users,
          variant: BtnVariant.secondary,
          large: true,
          block: true,
          ar: s.rtl,
          onTap: () {
            Navigator.pop(context);
            unawaited(openFamily(context));
          },
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.repeat, size: 15, color: ContrastPalette.of(context).textTertiary),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(f.picker_note(s.gender), style: Typo.metaOf(context, ar: s.rtl).copyWith(height: 1.5)),
            ),
          ],
        ),
      ],
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.avatar,
    required this.name,
    required this.sub,
    required this.on,
    required this.onTap,
    this.subLabel,
  });
  final Widget avatar;
  final String name;
  final String sub;

  /// [sub] as spoken, where it differs (no "·" read as "dot").
  final String? subLabel;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Semantics(
      container: true,
      selected: on,
      button: true,
      child: PressHighlight(
        onTap: onTap,
        child: Container(
          color: on ? s.accent.bg : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              // The name says who; the avatar's own "image" role took over the
              // row.
              ExcludeSemantics(child: avatar),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (name.isNotEmpty)
                      Text(
                        name,
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                    Text(sub, semanticsLabel: subLabel, style: Typo.metaOf(context, ar: s.rtl)),
                  ],
                ),
              ),
              if (on)
                Icon(LucideIcons.checkCircle2, size: 22, color: ContrastPalette.of(context).accent(s.accent).main),
            ],
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card(this.rows);
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => PCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: Column(children: rows),
        ),
      );
}
