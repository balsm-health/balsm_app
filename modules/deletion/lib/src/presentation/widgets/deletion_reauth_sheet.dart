import 'dart:async';

import 'package:balsm_api/balsm_api.dart' show DeletionReauth, EmailCodeReauth, PasswordReauth;
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/ports/deletion_reauth_port.dart';
import '../../application/use_cases/deletion_failures.dart';
import '../../application/use_cases/send_reauth_code_use_case.dart';
import '../i18n/i18n.dart';

/// How long "Resend code" stays disabled after a code goes out.
const kReauthCodeCooldown = Duration(seconds: 60);

/// Sends a deletion request, asking for a recent sign-in only when the server
/// wants one.
///
/// The first attempt goes without proof: accounts the server exempts (device
/// only) go straight through. A 403 `ReauthRequired` opens the sheet with the
/// methods the server listed for this account — the password, "Continue with
/// Apple/Google" through the sign-in credential ports, or a code by email —
/// and the request is sent once more with that proof. Returns null when the
/// person closed the sheet: say nothing. [onSheet] runs as the sheet opens and
/// [onProof] once a proof is in hand, so the caller can stop and restart its
/// spinner.
Future<AppResult<T>?> sendWithReauth<T>(
  BuildContext context,
  WidgetRef ref,
  Future<AppResult<T>> Function(DeletionReauth? proof) send, {
  VoidCallback? onSheet,
  VoidCallback? onProof,
}) async {
  final first = await send(null);
  if (first case AppFailureResult(:final failure) when isReauthRequired(failure)) {
    final port = ref.read(deletionReauthPortProvider);
    if (!port.isRequired || !context.mounted) return first;
    onSheet?.call();
    final proof = await showModalBottomSheet<DeletionReauth>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.cream50,
      builder: (_) => DeletionReauthSheet(port: port, methods: reauthMethodsOf(failure)),
    );
    if (proof == null) return null;
    onProof?.call();
    return send(proof);
  }
  return first;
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

class _DeletionReauthSheetState extends ConsumerState<DeletionReauthSheet> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  /// Set once a code went out: the sheet then asks for it.
  bool _codeSent = false;
  String? _codeSentTo;

  /// Seconds before another code can be asked for.
  int _codeWait = 0;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    _password.dispose();
    _code.dispose();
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
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.port.obtain(provider);
    if (!mounted) return;
    switch (result) {
      case SocialReauthProof(:final proof):
        Navigator.of(context).pop<DeletionReauth>(proof);
      case SocialReauthCancelled():
        // The person backed out of the provider sheet: stay here, say nothing.
        setState(() => _busy = false);
      case SocialReauthFailed():
        setState(() {
          _busy = false;
          _error = ref.read(deletionStringsProvider).reauthSocialFailed;
        });
    }
  }

  Future<void> _sendCode() async {
    final m = ref.read(deletionStringsProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    final outcome = await ref.read(sendDeletionReauthCodeUseCaseProvider).call();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (outcome) {
      case ReauthCodeSent(:final sentTo):
        setState(() {
          _codeSent = true;
          _codeSentTo = sentTo;
        });
        _startCooldown(kReauthCodeCooldown);
      case ReauthCodeRateLimited(:final retryAfter):
        setState(() => _error = m.tooManyAttempts);
        _startCooldown(retryAfter ?? kReauthCodeCooldown);
      case ReauthCodeNoEmail():
        setState(() => _error = m.reauthNoEmail);
      case ReauthCodeFailed(:final failure):
        setState(() => _error = failure.message);
    }
  }

  void _startCooldown(Duration wait) {
    _ticker?.cancel();
    setState(() => _codeWait = wait.inSeconds);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _codeWait--);
      if (_codeWait <= 0) {
        t.cancel();
        _ticker = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(deletionStringsProvider);
    final password = _offers(DeletionReauthMethod.password);
    final providers = [
      for (final p in widget.port.providers)
        if (_offers(_methodOf(p))) p,
    ];
    final emailCode = _offers(DeletionReauthMethod.emailCode);
    final others = providers.isNotEmpty || emailCode;
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              m.reauthTitle,
              style: const TextStyle(
                fontSize: FontSizes.subhead,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              password || others ? m.reauthBody : m.reauthUnavailable,
              style: const TextStyle(fontSize: FontSizes.description, color: AppColors.textTertiary),
            ),
            if (password) ...[
              const SizedBox(height: 16),
              BalsmTextField(
                key: const ValueKey('deletion-reauth-password'),
                label: m.reauthPasswordLabel,
                controller: _password,
                obscureText: true,
                keyboardType: TextInputType.visiblePassword,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              BalsmButton(
                label: m.reauthContinue,
                onPressed: _password.text.isNotEmpty && !_busy ? _submitPassword : null,
              ),
            ],
            if (password && others) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
                    child: Text(m.reauthOr, style: const TextStyle(color: AppColors.textTertiary)),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),
            ],
            for (final provider in providers) ...[
              const SizedBox(height: 12),
              BalsmButton(
                label: switch (provider) {
                  DeletionReauthProvider.apple => m.reauthApple,
                  DeletionReauthProvider.google => m.reauthGoogle,
                },
                icon: switch (provider) {
                  DeletionReauthProvider.apple => Icons.apple,
                  DeletionReauthProvider.google => Icons.account_circle_outlined,
                },
                variant: BalsmButtonVariant.secondary,
                onPressed: _busy ? null : () => _social(provider),
              ),
            ],
            if (emailCode) ...[
              const SizedBox(height: 12),
              if (_codeSent)
                ..._codeEntry(m)
              else
                BalsmButton(
                  label: m.reauthEmailCode,
                  icon: Icons.mail_outline,
                  variant: BalsmButtonVariant.secondary,
                  loading: _busy,
                  onPressed: _busy || _codeWait > 0 ? null : _sendCode,
                ),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 16),
              BalsmErrorBanner(message: error),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _codeEntry(Messages m) {
    final sentTo = _codeSentTo;
    final wait = _codeWait;
    return [
      Text(
        // The address is Latin inside Arabic text: isolate it so the bidi
        // algorithm cannot reorder it.
        sentTo == null ? m.reauthCodeSent : m.reauthCodeSentTo('\u2066$sentTo\u2069'),
        style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 12),
      BalsmTextField(
        key: const ValueKey('deletion-reauth-code'),
        label: m.reauthCodeLabel,
        controller: _code,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      BalsmButton(
        label: m.reauthContinue,
        onPressed: _code.text.length == 6 && !_busy ? _submitCode : null,
      ),
      const SizedBox(height: 10),
      BalsmButton(
        label: wait > 0 ? m.reauthResendCodeIn(_clock(wait)) : m.reauthResendCode,
        variant: BalsmButtonVariant.secondary,
        loading: _busy,
        onPressed: _busy || wait > 0 ? null : _sendCode,
      ),
    ];
  }
}

/// `m:ss`.
String _clock(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
