import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../auth/set_password_controller.dart';

/// Opens the Set password sheet. Answers true once the password is set, or
/// null when the sheet closes first.
Future<bool?> showSetPasswordSheet(BuildContext context) {
  final s = AppScope.of(context);
  return showAppSheet<bool>(
    context,
    name: 'profile/set_password',
    textDirection: s.dir,
    builder: (_) => SetPasswordSheet(s: s),
  );
}

/// Sets a password on an account whose email identity has none (a Google /
/// Apple sign-up). The password and a confirmation, at least
/// [OfflineAccountService.minPasswordLength] characters, the same rule as
/// email sign-up.
///
/// PHI constraint: never log the password.
class SetPasswordSheet extends ConsumerStatefulWidget {
  const SetPasswordSheet({super.key, required this.s});
  final PatientAppState s;

  @override
  ConsumerState<SetPasswordSheet> createState() => _SetPasswordSheetState();
}

class _SetPasswordSheetState extends ConsumerState<SetPasswordSheet> {
  // View state only: the text controllers. The request and the eye toggle live
  // in [SetPasswordController]; the button redraws from the controllers.
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late final Listenable _fields = Listenable.merge([_password, _confirm]);

  PatientAppState get s => widget.s;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _longEnough => _password.text.length >= OfflineAccountService.minPasswordLength;
  bool get _matches => _password.text == _confirm.text;

  /// What to say about [failure]: a refused password (`WeakPassword`) carries
  /// its message in the app's language (the use case's, never the server's);
  /// no email identity (404) and an ended session (401) have their own lines;
  /// anything else says it failed.
  String _message(AppFailure failure) => switch (failure) {
        ValidationFailure() => failure.message,
        NotFoundFailure() => s.strings.privacy.pv_set_pw_no_email,
        UnauthorizedFailure() => s.strings.privacy.pv_set_pw_signed_out,
        _ => s.strings.privacy.pv_set_pw_failed,
      };

  @override
  Widget build(BuildContext context) {
    ref.listen(setPasswordControllerProvider, (prev, next) {
      if (next.done && prev?.done != true) {
        unawaited(HapticFeedback.lightImpact());
        Navigator.pop(context, true);
      }
    });
    final state = ref.watch(setPasswordControllerProvider);
    final controller = ref.read(setPasswordControllerProvider.notifier);
    final p = s.strings.privacy;
    final eye = Semantics(
      button: true,
      label: state.obscured ? s.strings.common.a11y_show_pw : s.strings.common.a11y_hide_pw,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: controller.toggleObscured,
        child: Icon(
          state.obscured ? LucideIcons.eye : LucideIcons.eyeOff,
          size: 18,
          color: ContrastPalette.of(context).textTertiary,
        ),
      ),
    );
    final label = Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary);
    return Directionality(
      textDirection: s.dir,
      child: Padding(
        padding: EdgeInsetsDirectional.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadiusDirectional.vertical(top: Radius.circular(AppRadii.xl)),
          ),
          padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 28),
          child: ListenableBuilder(
            listenable: _fields,
            builder: (context, _) {
              final mismatch = _confirm.text.isNotEmpty && !_matches;
              final enabled = _longEnough && _matches && !state.busy;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(child: SheetGrab()),
                  const SizedBox(height: 16),
                  Text(p.pv_set_pw_title, style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    p.pv_set_pw_help,
                    style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
                  ),
                  const SizedBox(height: 16),
                  // The field below carries this as its own name.
                  ExcludeSemantics(child: Text(p.pv_email_add_pw_label, style: label)),
                  const SizedBox(height: 8),
                  AuthInput(
                    id: 'setPasswordField',
                    semanticsLabel: p.pv_email_add_pw_label,
                    controller: _password,
                    hint: s.strings.auth.pw_ph,
                    obscure: state.obscured,
                    forceLtr: true,
                    accent: s.accent,
                    autofillHints: const [AutofillHints.newPassword],
                    suffixIcon: eye,
                  ),
                  const SizedBox(height: 6),
                  Text(s.strings.auth.pw_min_hint, style: Typo.metaOf(context, ar: s.rtl)),
                  const SizedBox(height: 16),
                  // The field below carries this as its own name.
                  ExcludeSemantics(child: Text(p.pv_set_pw_confirm_label, style: label)),
                  const SizedBox(height: 8),
                  AuthInput(
                    id: 'setPasswordConfirmField',
                    semanticsLabel: p.pv_set_pw_confirm_label,
                    controller: _confirm,
                    hint: s.strings.auth.pw_ph,
                    obscure: state.obscured,
                    forceLtr: true,
                    accent: s.accent,
                    autofillHints: const [AutofillHints.newPassword],
                  ),
                  if (mismatch)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 6),
                      // Said once as it appears, not only drawn in red.
                      child: LiveMessage(
                        message: p.pv_set_pw_mismatch,
                        child: Text(
                          p.pv_set_pw_mismatch,
                          style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger),
                        ),
                      ),
                    ),
                  if (state.error case final error?)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 12),
                      child: LiveMessage(
                        message: _message(error),
                        assertive: true,
                        child: Text(
                          _message(error),
                          style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  Opacity(
                    opacity: enabled ? 1 : 0.4,
                    child: PButton(
                      p.pv_set_pw_save,
                      large: true,
                      block: true,
                      accent: s.accent,
                      ar: s.rtl,
                      onTap: enabled ? () => unawaited(controller.save(_password.text)) : null,
                      // Disabled while a rule is unmet; a screen reader hears which.
                      blockedReason: switch ((_longEnough, _matches)) {
                        (false, _) => s.strings.auth.a11y_need_password('${OfflineAccountService.minPasswordLength}'),
                        (true, false) => p.pv_set_pw_mismatch,
                        _ => null,
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
