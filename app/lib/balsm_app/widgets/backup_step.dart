import 'package:account/account.dart'
    show BackupCloudIcon, accountMessagesOf, formatBackupBytes, formatBackupDate, isolateBackupToken;
import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';

/// A full-screen backup step (`backup.jsx` BkStep): the onboarding layout,
/// cream page, a top row (Back at the start, [top] at the end), the
/// scrolling [children] and the buttons in [foot] pinned below.
class BackupStep extends StatelessWidget {
  const BackupStep({required this.s, required this.children, super.key, this.onBack, this.top, this.foot = const []});

  final PatientAppState s;
  final List<Widget> children;

  /// Null hides the Back button (a step that cannot be left that way).
  final VoidCallback? onBack;

  /// The top row's end ("Not now", "Stop").
  final Widget? top;
  final List<Widget> foot;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.cream50,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 0),
                  child: Row(
                    children: [
                      if (onBack case final back?)
                        Semantics(
                          identifier: 'backup.stepBack',
                          container: true,
                          child: RoundBtn(
                            icon: backArrow(context),
                            semanticLabel: s.strings.common.a11y_back,
                            onTap: back,
                          ),
                        ),
                      const Spacer(),
                      if (top case final top?) top,
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
              if (foot.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: foot),
                ),
            ],
          ),
        ),
      );
}

/// The washes behind a step's hero icon (`BkHero` tones).
enum BackupHeroTone {
  violet(AppColors.hueViolet50, AppColors.hueViolet600),
  mint(AppColors.hueMint50, AppColors.hueMint600),
  aqua(AppColors.hueAqua50, AppColors.hueAqua600),
  emerald(AppColors.hueEmerald50, AppColors.hueEmerald600),
  blue(AppColors.hueBlue50, AppColors.hueBlue600),
  warn(AppColors.warningBackground, AppColors.warningInk),
  danger(AppColors.dangerBackground, AppColors.danger),
  neutral(AppColors.ink50, AppColors.textSecondary);

  const BackupHeroTone(this.background, this.ink);
  final Color background;
  final Color ink;
}

/// `BkHero`: the step's icon on a 64 px rounded tile.
class BackupHero extends StatelessWidget {
  const BackupHero({required this.icon, super.key, this.tone = BackupHeroTone.violet});

  final IconData icon;
  final BackupHeroTone tone;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 4, 0, 18),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ExcludeSemantics(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: tone.background, borderRadius: BorderRadius.circular(AppRadii.xl)),
              child: Icon(icon, size: 30, color: tone.ink),
            ),
          ),
        ),
      );
}

/// A step's title and body (`h1.title` + `p.body`).
class BackupStepHeading extends StatelessWidget {
  const BackupStepHeading({required this.s, required this.title, super.key, this.body});

  final PatientAppState s;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: Typo.title(ar: s.rtl))),
          if (body case final body?)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 8),
              child: Text(body, style: Typo.body(ar: s.rtl)),
            ),
          const SizedBox(height: 18),
        ],
      );
}

/// When a backup was made, in the app's language: "2 Dec 2026, 9:14 AM",
/// Arabic month names and digits in Arabic, never truncated.
String backupWhen(PatientAppState s, DateTime at) => formatBackupDate(accountMessagesOf(s.lang.value), at);

/// "iCloud" / "Google Drive" in the app's bundle.
String backupCloudName(PatientAppState s, BackupTarget t) => switch (t) {
      BackupTarget.icloud => s.strings.storage.store_icloud,
      BackupTarget.drive => s.strings.storage.store_gdrive,
    };

/// `BkBackupCard`: a backup found in the cloud, with what is really known
/// about it: where, when, the phone it came from and whether a password
/// locks it. Nothing here is a sample: a part that is unknown is left out.
class BackupFoundCard extends StatelessWidget {
  const BackupFoundCard({
    required this.s,
    required this.target,
    super.key,
    this.header,
    this.onTap,
    this.id,
    this.thisDevice = false,
    this.selected = false,
    this.other = false,
  });

  final PatientAppState s;
  final BackupTarget target;

  /// The backup's header; null when only its existence is known.
  final ManifestHeader? header;

  /// Makes the card a radio (choosing among several backups).
  final VoidCallback? onTap;

  /// The picked one of several: accent border and wash, the radio filled
  /// (Where's cloud cards).
  final bool selected;

  /// Semantics identifier when tappable.
  final String? id;

  /// The backup this installation last wrote ("This phone").
  final bool thisDevice;

  /// Listed under "Other backups" (another account's, or of unknown owner):
  /// titled "Backup", not "Your backup".
  final bool other;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    final h = header;
    final size = formatBackupBytes(h?.sizeBytes, m: accountMessagesOf(s.lang.value));
    final where = [
      backupCloudName(s, target),
      if (h != null) backupWhen(s, h.createdAt),
      if (size.isNotEmpty) size,
    ].join(' · ');
    final from = [
      if (h != null && h.deviceModel.isNotEmpty) r.card_from(isolateBackupToken(h.deviceModel)),
      if (thisDevice) r.card_this_phone,
      if (h?.wrappedKey != null) r.card_locked,
    ].join(' · ');
    final accent = s.accent;
    final card = Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: selected ? accent.bg : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: selected ? Border.all(color: accent.main, width: 1.5) : Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          BackupCloudIcon(target: target),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  other ? r.card_title_other : r.card_title,
                  style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 2),
                // Wraps, never ellipsized: an Arabic date is longer.
                Text(where, style: Typo.meta(ar: s.rtl)),
                if (from.isNotEmpty) Text(from, style: Typo.meta(ar: s.rtl)),
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surface,
                  border: selected
                      ? Border.all(color: accent.main, width: 7)
                      : Border.all(color: AppColors.textTertiary, width: 1.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) return card;
    return Semantics(
      identifier: id,
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(onTap: tap, borderRadius: BorderRadius.circular(AppRadii.lg), child: card),
      ),
    );
  }
}

/// A full-width step button under a Semantics identifier.
class BackupStepButton extends StatelessWidget {
  const BackupStepButton({
    required this.s,
    required this.id,
    required this.label,
    required this.onTap,
    super.key,
    this.variant = BtnVariant.primary,
    this.icon,
    this.loading = false,
    this.color,
  });

  final PatientAppState s;
  final String id;
  final String label;
  final VoidCallback? onTap;
  final BtnVariant variant;
  final IconData? icon;
  final bool loading;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: id,
        container: true,
        child: PButton(
          label,
          icon: icon,
          variant: variant,
          block: true,
          large: variant == BtnVariant.primary,
          accent: s.accent,
          ar: s.rtl,
          loading: loading,
          color: color,
          onTap: onTap,
        ),
      );
}
