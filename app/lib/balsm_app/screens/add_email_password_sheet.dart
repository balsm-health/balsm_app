import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../auth/add_email_password_controller.dart';
import '../widgets/auth_fields.dart';

/// Opens the add-email-and-password sheet: address → emailed code → password.
/// Answers the account's sign-in methods once the email is added, or null
/// when the sheet closes first.
Future<List<SignInMethod>?> showAddEmailPasswordSheet(BuildContext context) {
  final s = AppScope.of(context);
  return showAppSheet<List<SignInMethod>>(
    context,
    name: 'profile/add_email_password',
    textDirection: s.dir,
    builder: (_) => AddEmailPasswordSheet(s: s),
  );
}

/// Adds email + password to an account that signs in with Apple or Google.
/// The same code and password rules as email sign-up: a six-digit code
/// emailed to the address, a password of at least
/// [OfflineAccountService.minPasswordLength] characters.
///
/// PHI constraint: never log the address, code or password.
class AddEmailPasswordSheet extends ConsumerStatefulWidget {
  const AddEmailPasswordSheet({super.key, required this.s});
  final PatientAppState s;

  @override
  ConsumerState<AddEmailPasswordSheet> createState() => _AddEmailPasswordSheetState();
}

class _AddEmailPasswordSheetState extends ConsumerState<AddEmailPasswordSheet> {
  static const _resendSecs = 28;

  // View state only: text controllers, focus, the eye toggle and the resend
  // countdown. The steps live in [AddEmailPasswordController].
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _codeFocus = FocusNode();
  bool _showPw = false;
  int _secs = 0;
  Timer? _timer;

  PatientAppState get s => widget.s;
  AddEmailPasswordController get _controller => ref.read(addEmailPasswordControllerProvider.notifier);

  @override
  void dispose() {
    _timer?.cancel();
    ContextMenuController.removeAny();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  bool get _emailOk => isPlausibleEmail(_email.text);
  bool get _codeOk => _code.text.length == 6;
  bool get _passwordOk => _password.text.length >= OfflineAccountService.minPasswordLength;

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secs = _resendSecs);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _secs <= 1) {
        t.cancel();
        if (mounted) setState(() => _secs = 0);
        return;
      }
      setState(() => _secs--);
    });
  }

  Future<void> _send() async {
    if (!_emailOk) return;
    await _controller.sendCode(_email.text);
  }

  Future<void> _resend() async {
    await _controller.sendCode(ref.read(addEmailPasswordControllerProvider).email);
    if (!mounted || ref.read(addEmailPasswordControllerProvider).error != null) return;
    setState(_code.clear);
    _startCountdown();
  }

  void _showCodeKeyboard() {
    ContextMenuController.removeAny();
    reopenCodeKeyboard(_codeFocus, mounted: () => mounted);
  }

  Future<void> _pasteCode() async {
    final code = await clipboardCode();
    if (code == null || !mounted) return;
    setState(() => _code.text = code);
  }

  void _next() {
    if (!_codeOk) return;
    _controller.enterCode(_code.text);
  }

  Future<void> _save() async {
    if (!_passwordOk) return;
    await _controller.complete(_password.text);
  }

  /// What to say about [failure]: the use case's messages are already in the
  /// app's language for the cases it names; anything else says it failed.
  String _message(AppFailure failure) => switch (failure) {
        ConflictFailure() || ValidationFailure() || UnauthorizedFailure() => failure.message,
        _ => s.strings.privacy.pv_email_add_failed,
      };

  @override
  Widget build(BuildContext context) {
    ref.listen(addEmailPasswordControllerProvider, (prev, next) {
      if (prev?.step == next.step) return;
      switch (next.step) {
        case AddEmailStep.code:
          _code.clear();
          // A fresh code was just sent; back from the password step it was not.
          if (prev?.step == AddEmailStep.email) _startCountdown();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _codeFocus.requestFocus();
          });
        case AddEmailStep.email:
          _email.text = next.email;
        case AddEmailStep.password:
          break;
        case AddEmailStep.done:
          _timer?.cancel();
          unawaited(HapticFeedback.lightImpact());
          Navigator.pop(context, next.methods);
      }
    });
    final state = ref.watch(addEmailPasswordControllerProvider);
    final p = s.strings.privacy;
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: SheetGrab()),
              const SizedBox(height: 16),
              Text(p.pv_email_add_title, style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ...switch (state.step) {
                AddEmailStep.email || AddEmailStep.done => _emailStep(),
                AddEmailStep.code => _codeStep(state),
                AddEmailStep.password => _passwordStep(state),
              },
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
              _primary(state),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _emailStep() => [
        Text(
          s.strings.privacy.pv_email_add_help,
          style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
        ),
        const SizedBox(height: 16),
        AuthInput(
          id: 'addEmailField',
          semanticsLabel: s.strings.emergency.em_label,
          controller: _email,
          hint: s.strings.emergency.em_ph,
          keyboard: TextInputType.emailAddress,
          forceLtr: true,
          accent: s.accent,
          autofillHints: const [AutofillHints.email],
          onChanged: (_) => setState(() {}),
        ),
      ];

  /// The address the code went to, after [help]; tapping it goes back to change it.
  Widget _sentTo(AddEmailState state, String help) {
    final onTap = state.busy ? null : _controller.editEmail;
    return Semantics(
      button: true,
      enabled: onTap != null,
      hint: s.strings.privacy.pv_email_add_change,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: RichText(
          text: TextSpan(
            style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textSecondary),
            children: [
              TextSpan(text: '$help '),
              TextSpan(
                text: state.email,
                style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _codeStep(AddEmailState state) {
    final code = _code.text;
    return [
      _sentTo(state, s.strings.privacy.pv_email_add_code_help),
      const SizedBox(height: 20),
      // The sign-in code screen's shape: six painted boxes over one hidden
      // field; the group carries the label and the digit count.
      Semantics(
        textField: true,
        label: s.strings.common.a11y_code_field,
        value: s.strings.common.a11y_code_progress('${code.length}'),
        onTap: _showCodeKeyboard,
        onPaste: _pasteCode,
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showCodeKeyboard,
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
            key: const Key('addEmailCodeField'),
            controller: _code,
            focusNode: _codeFocus,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 6,
            inputFormatters: const [CodeInputFormatter()],
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Center(
        child: _secs > 0
            ? RichText(
                text: TextSpan(
                  style: Typo.metaOf(context, ar: s.rtl),
                  children: [
                    TextSpan(text: '${s.strings.auth.otp_in} '),
                    TextSpan(
                      text: '${_secs}s',
                      style: Typo.num(
                        size: FontSizes.meta,
                        weight: FontWeight.w700,
                        color: ContrastPalette.of(context).textTertiary,
                      ),
                    ),
                  ],
                ),
              )
            : PButton(
                s.strings.privacy.pv_email_add_resend,
                variant: BtnVariant.ghost,
                accent: s.accent,
                ar: s.rtl,
                onTap: state.busy ? null : () => unawaited(_resend()),
              ),
      ),
    ];
  }

  List<Widget> _passwordStep(AddEmailState state) => [
        _sentTo(state, s.strings.privacy.pv_email_add_pw_help),
        const SizedBox(height: 16),
        // The field below carries this as its own name: drawn, read once.
        ExcludeSemantics(
          child: Text(
            s.strings.privacy.pv_email_add_pw_label,
            style: Typo.meta(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
          ),
        ),
        const SizedBox(height: 8),
        AuthInput(
          id: 'addEmailPasswordField',
          semanticsLabel: s.strings.privacy.pv_email_add_pw_label,
          controller: _password,
          hint: s.strings.auth.pw_ph,
          obscure: !_showPw,
          forceLtr: true,
          accent: s.accent,
          autofillHints: const [AutofillHints.newPassword],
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
        const SizedBox(height: 6),
        Text(s.strings.auth.pw_min_hint, style: Typo.metaOf(context, ar: s.rtl)),
      ];

  Widget _primary(AddEmailState state) {
    final p = s.strings.privacy;
    final (label, ready, onTap) = switch (state.step) {
      AddEmailStep.email || AddEmailStep.done => (p.pv_email_add_send, _emailOk, _send),
      AddEmailStep.code => (p.pv_email_add_next, _codeOk, () async => _next()),
      AddEmailStep.password => (p.pv_email_add_save, _passwordOk, _save),
    };
    final enabled = ready && !state.busy;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: PButton(
        label,
        large: true,
        block: true,
        accent: s.accent,
        ar: s.rtl,
        onTap: enabled ? () => unawaited(onTap()) : null,
      ),
    );
  }
}
