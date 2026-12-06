import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

/// Asks for the backup password.
///
/// Returns the password, or null when the user skipped or cancelled. With
/// [required] there is no Skip (the backup cannot be written without a
/// password), only Cancel; without it, Skip carries on with the key kept in
/// the platform keychain alone.
///
/// [m] is the caller's copy, so the sheet speaks the language of the screen
/// that opened it (the process locale is not reliable here).
///
/// The password is at least [kMinBackupPasswordLength] characters and typed
/// twice. It is never logged or stored; the caller hands it to
/// `BackupService.setPassword`.
Future<String?> showBackupPasswordSheet(
  BuildContext context, {
  required bool required,
  required Messages m,
}) =>
    showAppSheet<String>(
      context,
      name: 'backup/password',
      isDismissible: !required,
      enableDrag: !required,
      builder: (_) => _BackupPasswordSheet(required: required, m: m),
    );

class _BackupPasswordSheet extends StatefulWidget {
  const _BackupPasswordSheet({required this.required, required this.m});
  final bool required;
  final Messages m;

  @override
  State<_BackupPasswordSheet> createState() => _BackupPasswordSheetState();
}

class _BackupPasswordSheetState extends State<_BackupPasswordSheet> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  // Not setState: validation state lives in a notifier (CODING_STANDARDS §7).
  final _errors = ValueNotifier<({String? tooShort, String? mismatch})>((tooShort: null, mismatch: null));

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _errors.dispose();
    super.dispose();
  }

  void _save(Messages m) {
    final tooShort = _password.text.length < kMinBackupPasswordLength;
    final mismatch = !tooShort && _password.text != _confirm.text;
    if (tooShort || mismatch) {
      _errors.value = (
        tooShort: tooShort ? m.passwordTooShort('$kMinBackupPasswordLength') : null,
        mismatch: mismatch ? m.passwordMismatch : null,
      );
      return;
    }
    Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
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
            Text(
              m.passwordSheetTitle,
              style: const TextStyle(fontSize: FontSizes.subhead, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              widget.required ? m.passwordRequiredBody : m.passwordOptionalBody,
              style: const TextStyle(fontSize: FontSizes.bodySm, height: 1.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ValueListenableBuilder(
              valueListenable: _errors,
              builder: (_, errors, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BalsmTextField(
                    label: m.passwordField,
                    controller: _password,
                    obscureText: true,
                    errorText: errors.tooShort,
                    onChanged: (_) => _errors.value = (tooShort: null, mismatch: errors.mismatch),
                  ),
                  const SizedBox(height: 12),
                  BalsmTextField(
                    label: m.passwordConfirmField,
                    controller: _confirm,
                    obscureText: true,
                    errorText: errors.mismatch,
                    onChanged: (_) => _errors.value = (tooShort: errors.tooShort, mismatch: null),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            PButton(m.passwordSave, block: true, onTap: () => _save(m)),
            const SizedBox(height: 8),
            PButton(
              widget.required ? m.passwordCancel : m.passwordSkip,
              block: true,
              variant: BtnVariant.ghost,
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
