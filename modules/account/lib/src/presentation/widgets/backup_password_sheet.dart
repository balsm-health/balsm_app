import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../backup_format.dart';
import '../i18n/i18n.dart';
import 'backup_ui.dart';

/// Asks for the backup password (`backup.jsx` BkPassword, set and change).
///
/// Returns the password, or null when the user skipped or cancelled. With
/// [required] there is no "Continue without a password" (the backup cannot
/// be written without one), only Cancel; without it ("Not now", the
/// optional second lock of `BkProtect`), the backup stays locked with the
/// phone's key alone. [change] words the sheet
/// for replacing a password already set, and never offers the skip. [body]
/// says why it is asked for, when that is not the backup alone.
///
/// [m] is the caller's copy, so the sheet speaks the language of the screen
/// that opened it (the process locale is not reliable here).
///
/// Save stays off until the password is at least [kMinBackupPasswordLength]
/// characters, typed twice the same, and the user ticked that it is saved
/// somewhere safe (Balsm cannot reset it). It is never logged or stored; the
/// caller hands it to `BackupService.setPassword`.
Future<String?> showBackupPasswordSheet(
  BuildContext context, {
  required bool required,
  required Messages m,
  bool change = false,
  Accent? accent,
  String? body,
}) =>
    showAppSheet<String>(
      context,
      name: 'backup/password',
      accent: accent,
      isDismissible: !required,
      enableDrag: !required,
      builder: (_) => _BackupPasswordSheet(required: required, change: change, m: m, body: body),
    );

class _BackupPasswordSheet extends StatefulWidget {
  const _BackupPasswordSheet({required this.required, required this.change, required this.m, this.body});
  final bool required;
  final bool change;
  final Messages m;
  final String? body;

  @override
  State<_BackupPasswordSheet> createState() => _BackupPasswordSheetState();
}

class _BackupPasswordSheetState extends State<_BackupPasswordSheet> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  // Not setState: view state lives in listenables (CODING_STANDARDS §7).
  final _saved = ValueNotifier<bool>(false);
  late final Listenable _form = Listenable.merge([_password, _confirm, _saved]);

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _saved.dispose();
    super.dispose();
  }

  bool get _longEnough => _password.text.length >= kMinBackupPasswordLength;
  bool get _match => _confirm.text.isNotEmpty && _password.text == _confirm.text;

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final skippable = !widget.required && !widget.change;
    final body = widget.body ??
        (widget.change
            ? m.pwChangeBody
            : widget.required
                // iPhone: only when iCloud Keychain does not keep the key.
                ? (defaultTargetPlatform == TargetPlatform.iOS ? m.passwordRequiredBodyIos : m.passwordRequiredBody)
                : m.passwordOptionalBody);
    // `BkHero`'s heading: the display face (Montserrat, Cairo in Arabic).
    final ar = Directionality.of(context) == TextDirection.rtl;
    return Material(
      color: AppColors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.fromSTEB(
          20,
          10,
          20,
          MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetGrab(),
            const SizedBox(height: 16),
            const Align(alignment: AlignmentDirectional.centerStart, child: _Hero()),
            const SizedBox(height: 18),
            Semantics(
              header: true,
              child: Text(
                widget.change ? m.pwChangeTitle : m.passwordSheetTitle,
                style: Typo.title(ar: ar),
              ),
            ),
            const SizedBox(height: 8),
            Text(body, style: Typo.body(ar: ar)),
            const SizedBox(height: 18),
            Semantics(
              identifier: 'backup.password',
              container: true,
              child: BackupPasswordField(
                label: m.passwordField,
                controller: _password,
                showLabel: m.pwShow,
                hideLabel: m.pwHide,
              ),
            ),
            const SizedBox(height: 14),
            Semantics(
              identifier: 'backup.passwordConfirm',
              container: true,
              child: BackupPasswordField(
                label: m.passwordConfirmField,
                controller: _confirm,
                showLabel: m.pwShow,
                hideLabel: m.pwHide,
              ),
            ),
            const SizedBox(height: 10),
            ListenableBuilder(
              listenable: _form,
              builder: (_, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Rule(ok: _longEnough, text: m.pwRuleLength(formatBackupCount(m, kMinBackupPasswordLength))),
                  const SizedBox(height: 6),
                  _Rule(ok: _match, text: m.pwRuleMatch),
                  const SizedBox(height: 14),
                  BackupNote(
                    icon: LucideIcons.triangleAlert,
                    tone: BackupTone.warn,
                    title: m.pwWarnTitle,
                    body: m.pwWarnBody,
                  ),
                  const SizedBox(height: 10),
                  BackupCheckRow(
                    id: 'backup.passwordSaved',
                    label: m.pwSavedAck,
                    value: _saved.value,
                    onChanged: (v) => _saved.value = v,
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    identifier: 'backup.passwordSave',
                    container: true,
                    child: PButton(
                      widget.change ? m.pwSaveNew : m.passwordSave,
                      block: true,
                      size: BtnSize.lg,
                      onTap:
                          _longEnough && _match && _saved.value ? () => Navigator.pop(context, _password.text) : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              identifier: skippable ? 'backup.passwordSkip' : 'backup.passwordCancel',
              container: true,
              child: PButton(
                skippable ? m.passwordSkip : m.passwordCancel,
                block: true,
                variant: BtnVariant.ghost,
                onTap: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `BkHero`: key-round on the app accent's wash.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context);
    return ExcludeSemantics(
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(color: accent.bg, borderRadius: BorderRadius.circular(AppRadii.xl)),
        child: Icon(LucideIcons.keyRound, size: 30, color: accent.d),
      ),
    );
  }
}

/// `BkPwRules`: one rule, ticked once it holds. The tick is paired with a
/// change of icon, never colour alone.
class _Rule extends StatelessWidget {
  const _Rule({required this.ok, required this.text});

  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.onSuccessBackground : AppColors.textTertiary;
    return Semantics(
      checked: ok,
      child: Row(
        children: [
          Icon(ok ? LucideIcons.circleCheck : LucideIcons.circle, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: TextStyle(fontSize: FontSizes.meta, color: color))),
        ],
      ),
    );
  }
}
