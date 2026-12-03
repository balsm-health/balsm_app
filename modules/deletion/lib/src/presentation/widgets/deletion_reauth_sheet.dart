import 'dart:async';

import 'package:balsm_api/balsm_api.dart' show DeletionReauth, EmailCodeReauth, PasswordReauth;
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  final proof = await showModalBottomSheet<DeletionReauth>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.cream50,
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

/// Owns the two text fields; everything else is [deletionReauthSheetProvider].
class _DeletionReauthSheetState extends ConsumerState<DeletionReauthSheet> {
  final _password = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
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
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: _password,
                builder: (_, __) => BalsmButton(
                  label: m.reauthContinue,
                  onPressed: _password.text.isNotEmpty && !busy ? _submitPassword : null,
                ),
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
                onPressed: busy ? null : () => unawaited(_social(provider)),
              ),
            ],
            if (emailCode) ...[
              const SizedBox(height: 12),
              if (sheet.codeSent)
                ..._codeEntry(m, sheet)
              else
                BalsmButton(
                  label: m.reauthEmailCode,
                  icon: Icons.mail_outline,
                  variant: BalsmButtonVariant.secondary,
                  loading: busy,
                  onPressed: busy || sheet.codeWait > 0 ? null : _sendCode,
                ),
            ],
            if (sheet.failure case final failure?) ...[
              const SizedBox(height: 16),
              BalsmErrorBanner(message: failure.message),
            ],
          ],
        ),
      ),
    );
  }

  void _sendCode() => unawaited(ref.read(deletionReauthSheetProvider.notifier).sendCode());

  List<Widget> _codeEntry(Messages m, DeletionReauthSheetState sheet) {
    final sentTo = sheet.codeSentTo;
    final wait = sheet.codeWait;
    final busy = sheet.busy;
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
      ),
      const SizedBox(height: 12),
      ListenableBuilder(
        listenable: _code,
        builder: (_, __) => BalsmButton(
          label: m.reauthContinue,
          onPressed: _code.text.length == 6 && !busy ? _submitCode : null,
        ),
      ),
      const SizedBox(height: 10),
      BalsmButton(
        label: wait > 0 ? m.reauthResendCodeIn(_clock(wait)) : m.reauthResendCode,
        variant: BalsmButtonVariant.secondary,
        loading: busy,
        onPressed: busy || wait > 0 ? null : _sendCode,
      ),
    ];
  }
}

/// `m:ss`.
String _clock(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
