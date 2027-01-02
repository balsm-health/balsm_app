import 'package:account/account.dart' show BackupNote, BackupTone;
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../widgets/backup_step.dart';

/// What the patient chose on "This backup belongs to someone else".
enum MismatchChoice {
  /// Sign in as the backup's owner, so the data goes back to their account.
  signIn,

  /// Keep the data here as a separate family profile, never merged.
  family,

  /// Leave the backup alone (or, once restored, remove it from this phone).
  cancel,
}

/// The name the backup knows its owner by: the account's name, else its
/// email.
String restoredOwnerName(ManifestAccount a) {
  final name = a.displayName.trim();
  return name.isNotEmpty ? name : (a.email ?? '');
}

/// `BkRestoreMismatch`: the backup is another account's. Says whose it is and
/// who is signed in, and asks what to do; nothing happens until Continue.
///
/// [restored]: the data is already on this phone (a restore made before
/// signing in to another account), so the copy says nothing was added to the
/// account yet, and Don't restore removes it from the phone. [canSignIn]:
/// the owner has an account to sign in to and the current one can be signed
/// out of.
class RestoreMismatchPage extends ConsumerStatefulWidget {
  const RestoreMismatchPage({
    required this.s,
    required this.owner,
    required this.onChoose,
    super.key,
    this.restored = false,
    this.canSignIn = true,
    this.onBack,
  });

  final PatientAppState s;
  final ManifestAccount owner;
  final bool restored;
  final bool canSignIn;
  final ValueChanged<MismatchChoice> onChoose;

  /// Null hides Back (the choice has to be made).
  final VoidCallback? onBack;

  @override
  ConsumerState<RestoreMismatchPage> createState() => _RestoreMismatchPageState();
}

class _RestoreMismatchPageState extends ConsumerState<RestoreMismatchPage> {
  /// View-local: which option is ticked before Continue.
  final _picked = ValueNotifier<MismatchChoice?>(null);

  @override
  void dispose() {
    _picked.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MismatchChoice?>(
        valueListenable: _picked,
        builder: (context, picked, _) => _page(picked),
      );

  Widget _page(MismatchChoice? picked) {
    final s = widget.s;
    final r = s.strings.restore;
    final name = restoredOwnerName(widget.owner);
    final me = ref.watch(accountSummaryProvider).value;
    final meName = (me?.displayName ?? '').trim();
    final meHandle = me?.handle;
    final options = [
      if (widget.canSignIn) (MismatchChoice.signIn, LucideIcons.logIn, r.mm_signin(name), r.mm_signin_body),
      (MismatchChoice.family, LucideIcons.users, r.mm_family(name), r.mm_family_body),
      (
        MismatchChoice.cancel,
        LucideIcons.circleX,
        r.mm_cancel,
        widget.restored ? r.mm_cancel_body_restored : r.mm_cancel_body,
      ),
    ];
    return BackupStep(
      s: s,
      onBack: widget.onBack,
      foot: [
        BackupStepButton(
          s: s,
          id: 'restore.mismatchContinue',
          label: picked == MismatchChoice.cancel ? r.mm_cancel : s.strings.common.continue_,
          onTap: picked == null ? null : () => widget.onChoose(picked),
        ),
      ],
      children: [
        const BackupHero(icon: LucideIcons.userRoundSearch, tone: BackupHeroTone.warn),
        BackupStepHeading(s: s, title: r.mm_title, body: widget.restored ? r.mm_body_restored : r.mm_body),
        RestoreWhoCard(
          s: s,
          name: name,
          detail: widget.owner.email,
          color: AppColors.hueAqua,
          tag: r.mm_owner,
        ),
        const SizedBox(height: 8),
        RestoreWhoCard(
          s: s,
          name: meName.isNotEmpty ? meName : s.authEmail,
          detail: (meHandle != null && meHandle.isNotEmpty) ? '@$meHandle' : null,
          color: AppColors.hueViolet,
          tag: r.mm_me,
        ),
        const SizedBox(height: 18),
        Semantics(
          label: r.mm_group,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: options
                .map(
                  (o) => _Option(
                    s: s,
                    id: 'restore.mismatch.${o.$1.name}',
                    icon: o.$2,
                    title: o.$3,
                    body: o.$4,
                    selected: picked == o.$1,
                    onTap: () => _picked.value = o.$1,
                  ),
                )
                .toList(),
          ),
        ),
        if (picked == MismatchChoice.family) ...[
          const SizedBox(height: 14),
          BackupNote(icon: LucideIcons.triangleAlert, tone: BackupTone.warn, body: r.mm_family_warn(name)),
        ],
      ],
    );
  }
}

/// `BkWhoCard`: a person as the restore knows them: initials, name, a line
/// under it (email or handle, left to right; or words, with [detailLtr]
/// false) and an optional tag.
class RestoreWhoCard extends StatelessWidget {
  const RestoreWhoCard({
    required this.s,
    required this.name,
    required this.color,
    super.key,
    this.detail,
    this.detailLtr = true,
    this.tag,
  });

  final PatientAppState s;
  final String name;
  final String? detail;
  final bool detailLtr;
  final Color color;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final line = detail;
    final badge = tag;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.tile),
        border: Border.all(color: AppColors.ink100),
      ),
      child: Row(
        children: [
          Avatar(initials: accountInitials(name), color: color, size: 42, fontSize: FontSizes.bodyLg, ar: s.rtl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                if (line != null && line.isNotEmpty)
                  Text(
                    line,
                    textDirection: detailLtr ? TextDirection.ltr : null,
                    style: Typo.meta(ar: s.rtl).copyWith(fontSize: FontSizes.meta),
                  ),
              ],
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 8),
            Text(
              badge,
              style: Typo.bodyFace(s.rtl).copyWith(
                fontSize: FontSizes.meta,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A radio card: icon tile, title and line, the radio dot (`BkRestoreMismatch`
/// options).
class _Option extends StatelessWidget {
  const _Option({
    required this.s,
    required this.id,
    required this.icon,
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
  });

  final PatientAppState s;
  final String id;
  final IconData icon;
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = s.accent.main;
    return Semantics(
      identifier: id,
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '$title. $body',
      // The excluded InkWell's tap goes with it; the node carries its own.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? s.accent.bg : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.tile),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.tile),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.tile),
              border: Border.all(color: selected ? accent : AppColors.ink100, width: 1.5),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.ink50, borderRadius: BorderRadius.circular(AppRadii.md)),
                  child: Icon(icon, size: 18, color: AppColors.textSecondary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(body, style: Typo.meta(ar: s.rtl).copyWith(height: 1.45)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surface,
                    border: selected
                        ? Border.all(color: accent, width: 7)
                        : Border.all(color: AppColors.textTertiary, width: 1.5),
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
