import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../widgets/backup_password_sheet.dart';
import '../widgets/backup_ui.dart';

/// How the patient chose to lock a backup being turned on: with the phone's
/// key alone ([password] null) or with a backup password too, and whether to
/// save a recovery key once backup is on ([recoveryKey]).
@immutable
class BackupProtection {
  const BackupProtection({this.password, this.recoveryKey = false});

  /// Never logged or kept; handed to `BackupService.setPassword`.
  final String? password;
  final bool recoveryKey;
}

/// The lock step of turning backup on (`backup.jsx` BkProtect, BkPassword;
/// frames 1.5–1.9). Null when the patient went back: nothing is saved.
///
/// - Android: the password is always required (see
///   `BackupService.passwordRequired`), so the required password sheet opens
///   straight away, as before.
/// - iPhone with the key in iCloud Keychain: "Locked with your phone's key"
///   (1.5), with "Add a password too" (1.8, optional) and "Moving between
///   iPhone and Android?" (1.9, a recovery key once backup is on).
/// - iPhone whose key does not sync: "Turn on iCloud Keychain to skip the
///   password" (1.6), or a required password (1.7).
Future<BackupProtection?> chooseBackupProtection(
  BuildContext context, {
  required Messages m,
  required BackupService service,
  Accent? accent,
}) async {
  final required = await service.passwordRequired();
  if (!context.mounted) return null;
  if (defaultTargetPlatform == TargetPlatform.android) {
    final password = await showBackupPasswordSheet(context, required: true, m: m, accent: accent);
    return password == null ? null : BackupProtection(password: password);
  }
  // The caller's direction: the process locale is not reliable here.
  final dir = Directionality.of(context);
  // The page sits on the navigator, above the caller's scope: carry the
  // accent over, or its buttons fall back to the kit's blue.
  final pageAccent = accent ?? AccentScope.of(context);
  return Navigator.of(context).push<BackupProtection>(
    MaterialPageRoute<BackupProtection>(
      settings: const RouteSettings(name: 'backup/protect'),
      builder: (_) => Directionality(
        textDirection: dir,
        child: AccentScope(
          accent: pageAccent,
          child: BackupProtectScreen(m: m, required: required, recheck: service.passwordRequired),
        ),
      ),
    ),
  );
}

/// "Locked with your phone's key", or, while the key does not sync, the
/// way to a lock (1.6). Checks again when the patient comes back to the app
/// (from Settings) or taps "Turn on iCloud Keychain".
class BackupProtectScreen extends StatefulWidget {
  const BackupProtectScreen({required this.m, required this.required, required this.recheck, super.key});

  final Messages m;

  /// Whether a password is required when the screen opens.
  final bool required;

  /// Asks again whether a password is required.
  final Future<bool> Function() recheck;

  @override
  State<BackupProtectScreen> createState() => _BackupProtectScreenState();
}

class _BackupProtectScreenState extends State<BackupProtectScreen> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  late final _required = ValueNotifier<bool>(widget.required);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_recheck()));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _required.dispose();
    super.dispose();
  }

  Future<bool> _recheck() async {
    try {
      final required = await widget.recheck();
      if (mounted) _required.value = required;
      return required;
    } on Object {
      return true;
    }
  }

  Future<void> _password({required bool required}) async {
    final password = await showBackupPasswordSheet(context, required: required, m: widget.m);
    if (password == null || !mounted) return;
    Navigator.pop(context, BackupProtection(password: password));
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: ValueListenableBuilder<bool>(
          valueListenable: _required,
          builder: (context, required, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BalsmAppBar.withBack(onBack: () => Navigator.maybePop(context)),
              Expanded(
                child: ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 16),
                  children: required ? _noSync(m) : _synced(m),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: required
                      ? [
                          Semantics(
                            identifier: 'backup.protectRecheck',
                            container: true,
                            child: PButton(
                              m.keyCardTurnOn,
                              block: true,
                              size: BtnSize.lg,
                              icon: LucideIcons.externalLink,
                              // iOS cannot open the iCloud Keychain setting for an app; the note
                              // above says where it is, and this checks again.
                              onTap: () => unawaited(_recheck()),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Semantics(
                            identifier: 'backup.protectUsePassword',
                            container: true,
                            child: PButton(
                              m.noSyncUsePassword,
                              block: true,
                              variant: BtnVariant.ghost,
                              onTap: () => unawaited(_password(required: true)),
                            ),
                          ),
                        ]
                      : [
                          Semantics(
                            identifier: 'backup.protectTurnOn',
                            container: true,
                            child: PButton(
                              m.protectTurnOn,
                              block: true,
                              size: BtnSize.lg,
                              icon: LucideIcons.cloudUpload,
                              onTap: () => Navigator.pop(context, const BackupProtection()),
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

  /// 1.6: the key cannot be kept, and how to fix that.
  List<Widget> _noSync(Messages m) => [
        const _Hero(icon: LucideIcons.shieldAlert),
        _Heading(title: m.noSyncTitle, body: m.noSyncBody),
        BackupNote(body: m.noSyncNote),
      ];

  /// 1.5: locked with the phone's key; a password and a recovery key are
  /// optional.
  List<Widget> _synced(Messages m) => [
        const _Hero(icon: LucideIcons.keyRound),
        _Heading(title: m.protectTitle, body: m.protectBody),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(2, 0, 2, 6),
          child: Text(
            m.protectNewPhone,
            style:
                const TextStyle(fontSize: FontSizes.meta, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
          ),
        ),
        _Steps(
          steps: [
            (LucideIcons.userRound, m.protectStepAccount),
            (LucideIcons.scanFace, m.protectStepUnlock),
          ],
        ),
        const SizedBox(height: 14),
        BackupNote(icon: LucideIcons.lock, tone: BackupTone.ok, title: m.privacyTitle, body: m.privacyKeychain),
        const SizedBox(height: 14),
        BackupRowCard(
          rows: [
            BackupRowData(
              id: 'backup.protectAddPassword',
              icon: LucideIcons.lock,
              label: m.protectAddPassword,
              sublabel: m.passwordAddSub,
              onTap: () => unawaited(_password(required: false)),
            ),
            BackupRowData(
              id: 'backup.protectRecoveryKey',
              icon: LucideIcons.keySquare,
              label: m.protectRecoveryTitle,
              sublabel: m.protectRecoverySub,
              onTap: () => Navigator.pop(context, const BackupProtection(recoveryKey: true)),
            ),
          ],
        ),
      ];
}

/// `BkHero`: the step's glyph on the app accent's wash.
class _Hero extends StatelessWidget {
  const _Hero({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ExcludeSemantics(
        child: Container(
          width: 64,
          height: 64,
          margin: const EdgeInsetsDirectional.only(bottom: 18),
          decoration: BoxDecoration(color: accent.bg, borderRadius: BorderRadius.circular(AppRadii.xl)),
          child: Icon(icon, size: 30, color: accent.d),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final ar = Directionality.of(context) == TextDirection.rtl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(title, style: Typo.title(ar: ar))),
        const SizedBox(height: 8),
        Text(body, style: Typo.body(ar: ar)),
        const SizedBox(height: 18),
      ],
    );
  }
}

/// "On a new phone": the steps, each with its glyph, in one card.
class _Steps extends StatelessWidget {
  const _Steps({required this.steps});

  final List<(IconData, String)> steps;

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: steps.indexed
            .map(
              (e) => Container(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  border: e.$1 == 0 ? null : const Border(top: BorderSide(color: AppColors.border)),
                ),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(color: accent.bg, borderRadius: BorderRadius.circular(AppRadii.md)),
                        child: Icon(e.$2.$1, size: 17, color: accent.d),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        e.$2.$2,
                        style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.45, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}
