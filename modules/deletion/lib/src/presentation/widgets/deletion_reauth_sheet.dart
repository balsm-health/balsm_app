import 'package:balsm_api/balsm_api.dart' show DeletionReauth, PasswordReauth;
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/ports/deletion_reauth_port.dart';
import '../../application/use_cases/deletion_failures.dart';
import '../i18n/i18n.dart';

/// Sends a deletion request, asking for a recent sign-in only when the server
/// wants one.
///
/// The first attempt goes without proof: accounts the server exempts (device
/// only, or an email account that never set a password) go straight through.
/// A 403 `ReauthRequired` opens the sheet — the password, or "Continue with
/// Apple/Google" through the sign-in credential ports — and the request is
/// sent once more with that proof. Returns null when the person closed the
/// sheet: say nothing. [onSheet] runs as the sheet opens and [onProof] once a
/// proof is in hand, so the caller can stop and restart its spinner.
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
      builder: (_) => DeletionReauthSheet(port: port),
    );
    if (proof == null) return null;
    onProof?.call();
    return send(proof);
  }
  return first;
}

class DeletionReauthSheet extends ConsumerStatefulWidget {
  const DeletionReauthSheet({required this.port, super.key});

  final DeletionReauthPort port;

  @override
  ConsumerState<DeletionReauthSheet> createState() => _DeletionReauthSheetState();
}

class _DeletionReauthSheetState extends ConsumerState<DeletionReauthSheet> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submitPassword() {
    final password = _password.text;
    if (password.isEmpty) return;
    Navigator.of(context).pop<DeletionReauth>(PasswordReauth(password));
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

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(deletionStringsProvider);
    final providers = widget.port.providers;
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
              m.reauthBody,
              style: const TextStyle(fontSize: FontSizes.description, color: AppColors.textTertiary),
            ),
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
            if (providers.isNotEmpty) ...[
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
}
