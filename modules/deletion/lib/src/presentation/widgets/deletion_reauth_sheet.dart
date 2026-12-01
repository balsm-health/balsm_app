import 'package:balsm_api/balsm_api.dart' show DeletionReauth, PasswordReauth;
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/ports/deletion_reauth_port.dart';
import '../i18n/i18n.dart';

/// What happened when the person was asked to prove it is them.
sealed class ReauthStep {
  const ReauthStep();
}

/// Go ahead. [proof] is null only when the account has nothing to prove
/// (device-only).
final class ReauthReady extends ReauthStep {
  const ReauthReady(this.proof);
  final DeletionReauth? proof;
}

/// The person closed the sheet. Show nothing.
final class ReauthDismissed extends ReauthStep {
  const ReauthDismissed();
}

/// Asks for a recent sign-in before a deletion request: the password, or
/// "Continue with Apple/Google" through the same credential ports as sign-in.
///
/// Device-only accounts skip straight to [ReauthReady] with no proof.
Future<ReauthStep> obtainDeletionReauth(BuildContext context, WidgetRef ref) async {
  final port = ref.read(deletionReauthPortProvider);
  if (!port.isRequired) return const ReauthReady(null);
  final proof = await showModalBottomSheet<DeletionReauth>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.cream50,
    builder: (_) => DeletionReauthSheet(port: port),
  );
  return proof == null ? const ReauthDismissed() : ReauthReady(proof);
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
