import 'dart:async';

import 'package:balsm_api/balsm_api.dart' show DeletionReauth, EmailCodeReauth, PasswordReauth;
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/ports/deletion_reauth_port.dart';
import '../../application/use_cases/deletion_failures.dart';
import '../i18n/i18n.dart';
import '../providers/deletion_flow.dart' show DeletionReauthRequest;
import '../providers/deletion_reauth_sheet_state.dart';

/// Sends a deletion request, asking for a recent sign-in only when the server
/// wants one.
///
/// [send] goes first without proof: accounts the server exempts (device only)
/// go straight through. When it returns a [DeletionReauthRequest] (403
/// `ReauthRequired`) the sheet opens with the methods the server listed for
/// this account — the password, "Continue with Apple/Google" through the
/// sign-in credential ports, or a code by email — and [send] runs once more
/// with that proof. Closing the sheet says nothing.
Future<void> sendWithReauth(
  BuildContext context,
  WidgetRef ref,
  Future<DeletionReauthRequest?> Function(DeletionReauth? proof) send,
) async {
  final ask = await send(null);
  if (ask == null || !context.mounted) return;
  final port = ref.read(deletionReauthPortProvider);
  final proof = await showAppSheet<DeletionReauth>(
    context,
    name: 'profile/delete_reauth',
    builder: (_) => DeletionReauthSheet(port: port, methods: ask.methods),
  );
  if (proof == null) return;
  await send(proof);
}

class DeletionReauthSheet extends ConsumerStatefulWidget {
  const DeletionReauthSheet({required this.port, this.methods, super.key});

  final DeletionReauthPort port;

  /// What the server listed for this account. Null (an older server that
  /// lists nothing): the password and every provider this device can run.
  final Set<DeletionReauthMethod>? methods;

  @override
  ConsumerState<DeletionReauthSheet> createState() => _DeletionReauthSheetState();
}

/// Owns the two text fields and the password's show/hide toggle; everything
/// else is [deletionReauthSheetProvider].
///
/// Drawn with the sign-in screen's parts from core — [AuthInput], [PButton],
/// [OrDivider], [SocialButton] — inside [showAppSheet], so re-authenticating
/// looks like signing in, not like a stock Material form.
class _DeletionReauthSheetState extends ConsumerState<DeletionReauthSheet> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _showPassword = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    _showPassword.dispose();
    super.dispose();
  }

  bool _offers(DeletionReauthMethod method) =>
      widget.methods?.contains(method) ?? method != DeletionReauthMethod.emailCode;

  static DeletionReauthMethod _methodOf(DeletionReauthProvider p) => switch (p) {
        DeletionReauthProvider.apple => DeletionReauthMethod.apple,
        DeletionReauthProvider.google => DeletionReauthMethod.google,
      };

  void _submitPassword() {
    final password = _password.text;
    if (password.isEmpty) return;
    Navigator.of(context).pop<DeletionReauth>(PasswordReauth(password));
  }

  void _submitCode() {
    final code = _code.text;
    if (code.length != 6) return;
    Navigator.of(context).pop<DeletionReauth>(EmailCodeReauth(code));
  }

  Future<void> _social(DeletionReauthProvider provider) async {
    final proof = await ref.read(deletionReauthSheetProvider.notifier).social(widget.port, provider);
    if (proof == null || !mounted) return;
    Navigator.of(context).pop<DeletionReauth>(proof);
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(deletionStringsProvider);
    final sheet = ref.watch(deletionReauthSheetProvider);
    final busy = sheet.busy;
    final password = _offers(DeletionReauthMethod.password);
    final providers = widget.port.providers.where((p) => _offers(_methodOf(p))).toList();
    final emailCode = _offers(DeletionReauthMethod.emailCode);
    final others = providers.isNotEmpty || emailCode;
    final accent = AccentScope.of(context);
    final ar = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadiusDirectional.vertical(top: Radius.circular(AppRadii.xl)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetGrab(),
              const SizedBox(height: 16),
              Text(m.reauthTitle, style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                password || others ? m.reauthBody : m.reauthUnavailable,
                style: Typo.body(ar: ar).copyWith(color: ContrastPalette.of(context).textSecondary),
              ),
              if (password) ...[
                const SizedBox(height: 16),
                ValueListenableBuilder<bool>(
                  valueListenable: _showPassword,
                  builder: (_, show, __) => AuthInput(
                    id: 'deletion-reauth-password',
                    semanticsLabel: m.reauthPasswordLabel,
                    controller: _password,
                    hint: m.reauthPasswordLabel,
                    accent: accent,
                    obscure: !show,
                    keyboard: TextInputType.visiblePassword,
                    autofillHints: const [AutofillHints.password],
                    suffixIcon: Semantics(
                      button: true,
                      label: show ? m.reauthHidePassword : m.reauthShowPassword,
                      excludeSemantics: true,
                      onTap: () => _showPassword.value = !show,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _showPassword.value = !show,
                        child: Icon(
                          show ? LucideIcons.eyeOff : LucideIcons.eye,
                          size: 18,
                          color: ContrastPalette.of(context).textTertiary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ListenableBuilder(
                  listenable: _password,
                  builder: (_, __) => PButton(
                    m.reauthContinue,
                    key: const ValueKey('deletion-reauth-continue'),
                    block: true,
                    onTap: _password.text.isNotEmpty && !busy ? _submitPassword : null,
                  ),
                ),
              ],
              if (password && others) ...[
                const SizedBox(height: 16),
                OrDivider(label: m.reauthOr),
              ],
              ...providers.expand(
                (provider) => [
                  const SizedBox(height: 12),
                  SocialButton(
                    brand: switch (provider) {
                      DeletionReauthProvider.apple => SocialBrand.apple,
                      DeletionReauthProvider.google => SocialBrand.google,
                    },
                    label: switch (provider) {
                      DeletionReauthProvider.apple => m.reauthApple,
                      DeletionReauthProvider.google => m.reauthGoogle,
                    },
                    onTap: busy ? null : () => unawaited(_social(provider)),
                  ),
                ],
              ),
              if (emailCode) ...[
                const SizedBox(height: 12),
                if (sheet.codeSent)
                  ..._codeEntry(m, sheet, accent, ar)
                else
                  PButton(
                    m.reauthEmailCode,
                    icon: LucideIcons.mail,
                    variant: BtnVariant.secondary,
                    block: true,
                    loading: busy,
                    onTap: busy || sheet.codeWait > 0 ? null : _sendCode,
                  ),
              ],
              if (sheet.failure case final failure?) ...[
                const SizedBox(height: 16),
                BalsmErrorBanner(message: failure.message),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _sendCode() => unawaited(ref.read(deletionReauthSheetProvider.notifier).sendCode());

  List<Widget> _codeEntry(Messages m, DeletionReauthSheetState sheet, Accent accent, bool ar) {
    final sentTo = sheet.codeSentTo;
    final wait = sheet.codeWait;
    final busy = sheet.busy;
    return [
      Text(
        // The address is Latin inside Arabic text: isolate it so the bidi
        // algorithm cannot reorder it.
        sentTo == null ? m.reauthCodeSent : m.reauthCodeSentTo('\u2066$sentTo\u2069'),
        style: Typo.bodySm(ar: ar).copyWith(color: ContrastPalette.of(context).textSecondary),
      ),
      const SizedBox(height: 12),
      AuthInput(
        id: 'deletion-reauth-code',
        semanticsLabel: m.reauthCodeLabel,
        controller: _code,
        hint: m.reauthCodeLabel,
        accent: accent,
        mono: true,
        forceLtr: true,
        keyboard: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
      ),
      const SizedBox(height: 12),
      ListenableBuilder(
        listenable: _code,
        builder: (_, __) => PButton(
          m.reauthContinue,
          key: const ValueKey('deletion-reauth-code-continue'),
          block: true,
          onTap: _code.text.length == 6 && !busy ? _submitCode : null,
        ),
      ),
      const SizedBox(height: 10),
      PButton(
        wait > 0 ? m.reauthResendCodeIn(_clock(wait)) : m.reauthResendCode,
        variant: BtnVariant.secondary,
        block: true,
        loading: busy,
        onTap: busy || wait > 0 ? null : _sendCode,
      ),
    ];
  }
}

/// `m:ss`.
String _clock(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
