import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/use_cases/request_deletion_use_case.dart';
import '../i18n/i18n.dart';
import '../providers/deletion_flow.dart';
import '../widgets/deletion_reauth_sheet.dart';

/// Final "Are you sure?" confirmation with a live grace countdown.
///
/// Opens on whatever the server says (`GET /account/deletion/status`), read on
/// open and again whenever the app returns to the foreground — the person
/// usually leaves to open the email:
/// - nothing pending: "Are you sure?". Submitting calls `POST /deletion/intake`
///   (via [RequestDeletionUseCase]); when the server asks for a recent sign-in
///   (403 `ReauthRequired`) the re-auth sheet opens and the request goes again
///   with the proof.
/// - awaiting the emailed link: "Check your email" with the masked address,
///   Resend (with a cooldown) and Cancel request.
/// - scheduled: the grace countdown, with Cancel deletion.
///
/// Dev-flavor builds also offer "Delete now (dev)" (`POST /deletion/immediate`),
/// behind the same re-authentication; [onDeletedNow] then signs the user out.
/// Staging and prod builds never show it, whatever the server allows.
///
/// All of this lives in [deletionFlowProvider]; this widget only owns the app
/// lifecycle listener that re-reads the status on resume.
class DeletionConfirmScreen extends ConsumerStatefulWidget {
  const DeletionConfirmScreen({super.key, this.onDeletedNow, this.deleteNowEnabled = false});

  /// The host's `account_delete_now` feature flag. "Delete now (dev)" shows
  /// only in dev-flavor builds with this on.
  final bool deleteNowEnabled;

  /// Clears the local session after an immediate deletion (the host app owns
  /// sign-out; this module does not depend on auth).
  final Future<void> Function()? onDeletedNow;

  static const DeletionEntry _entry = DeletionEntry.confirm;

  @override
  ConsumerState<DeletionConfirmScreen> createState() => _DeletionConfirmScreenState();
}

class _DeletionConfirmScreenState extends ConsumerState<DeletionConfirmScreen> {
  static final NotifierProvider<DeletionFlowNotifier, DeletionFlow> _provider =
      deletionFlowProvider(DeletionConfirmScreen._entry);

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(ref.read(_provider.notifier).loadStatus()));
    unawaited(ref.read(_provider.notifier).loadStatus());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(deletionStringsProvider);
    ref
      ..listen(_provider.select((f) => f.stage), (_, stage) {
        if (stage == DeletionStage.cancelled) context.goNamed('deletion.cancelled');
      })
      ..listen(_provider.select((f) => f.deletedNow), (_, deleted) {
        if (deleted) unawaited(widget.onDeletedNow?.call());
      });
    final flow = ref.watch(_provider);
    // Scheduled with or without a readable date: never "Are you sure?" again.
    final scheduled = flow.stage == DeletionStage.scheduled;
    // Without a status endpoint this session's own answer decides.
    final awaitingEmail =
        !scheduled && (flow.status == null ? ref.watch(deletionAwaitingEmailProvider) : flow.awaitingEmail);
    final sentTo = flow.status?.emailSentTo;
    final grace = flow.graceUntil;
    final info = switch (flow.notice) {
      DeletionNotice.resendSent => m.resendSent,
      DeletionNotice.pendingCancelled => m.safeBody,
      null => null,
    };
    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BalsmAppBar.withBack(
              title: m.confirm,
              onBack: () => context.pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
                children: [
                  Icon(
                    awaitingEmail ? Icons.mark_email_unread_outlined : Icons.warning_amber_rounded,
                    size: 48,
                    color: AppColors.danger,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    scheduled
                        ? m.scheduledTitle
                        : awaitingEmail
                            ? m.checkEmailTitle
                            : m.areYouSure,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: FontSizes.headline,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    scheduled
                        ? m.scheduledBody
                        : awaitingEmail
                            // The address is Latin inside Arabic text: isolate
                            // it so the bidi algorithm cannot reorder it.
                            ? (sentTo == null ? m.checkEmailBody : m.checkEmailSentTo('\u2066$sentTo\u2069'))
                            : m.confirmBody,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: FontSizes.description,
                      color: AppColors.textTertiary,
                    ),
                  ),
                  if (scheduled) ...[
                    const SizedBox(height: 24),
                    if (grace != null)
                      _GraceCountdownCard(graceUntil: grace)
                    else
                      Text(
                        m.scheduledDateUnknown,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textSecondary),
                      ),
                  ],
                  if (info != null) ...[
                    const SizedBox(height: 20),
                    Text(
                      info,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textSecondary),
                    ),
                  ],
                  if (flow.failure case final failure?) ...[
                    const SizedBox(height: 20),
                    BalsmErrorBanner(message: failure.message),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
              child: awaitingEmail
                  ? const _AwaitingEmailActions()
                  : scheduled
                      ? const _ScheduledActions()
                      : _ConfirmActions(deleteNowEnabled: widget.deleteNowEnabled),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nothing pending: the danger confirm button, and the dev-only Delete now.
class _ConfirmActions extends ConsumerWidget {
  const _ConfirmActions({required this.deleteNowEnabled});

  final bool deleteNowEnabled;

  bool get _showDeleteNow => deleteNowEnabled && FlavorConfig.currentOrNull?.flavor == Flavor.dev;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(deletionStringsProvider);
    final provider = _DeletionConfirmScreenState._provider;
    final submitting = ref.watch(provider.select((f) => f.submitting));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BalsmButton(
          label: m.confirmAction,
          variant: BalsmButtonVariant.danger,
          loading: submitting,
          onPressed: submitting
              ? null
              : () => unawaited(
                    sendWithReauth(context, ref, (proof) => ref.read(provider.notifier).requestDeletion(proof: proof)),
                  ),
        ),
        if (_showDeleteNow) ...[
          const SizedBox(height: 10),
          BalsmButton(
            label: m.deleteNowAction,
            variant: BalsmButtonVariant.secondary,
            onPressed: submitting ? null : () => unawaited(_deleteNow(context, ref)),
          ),
        ],
      ],
    );
  }

  Future<void> _deleteNow(BuildContext context, WidgetRef ref) async {
    final m = ref.read(deletionStringsProvider);
    // Read before the dialog: this widget may be gone when it closes.
    final notifier = ref.read(_DeletionConfirmScreenState._provider.notifier);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(m.deleteNowTitle),
        content: Text(m.deleteNowBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(coreMessagesOf(ctx).common.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(m.deleteNowConfirm, style: const TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await sendWithReauth(context, ref, (proof) => notifier.deleteNow(proof: proof));
  }
}

/// Waiting for the emailed link: Resend (after its cooldown), Cancel request.
class _AwaitingEmailActions extends ConsumerWidget {
  const _AwaitingEmailActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(deletionStringsProvider);
    final provider = _DeletionConfirmScreenState._provider;
    final (:submitting, :wait) = ref.watch(provider.select((f) => (submitting: f.submitting, wait: f.resendLeft)));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BalsmButton(
          label: wait == 0 ? m.resendEmail : m.resendIn(_clock(wait)),
          variant: BalsmButtonVariant.secondary,
          loading: submitting,
          onPressed: submitting || wait > 0 ? null : () => unawaited(ref.read(provider.notifier).resendEmail()),
        ),
        const SizedBox(height: 10),
        BalsmButton(
          label: m.cancelRequest,
          variant: BalsmButtonVariant.secondary,
          onPressed: submitting ? null : () => unawaited(ref.read(provider.notifier).cancelPending()),
        ),
        const SizedBox(height: 10),
        BalsmButton(
          label: coreMessagesOf(context).common.done,
          onPressed: () => context.go('/'),
        ),
      ],
    );
  }
}

/// Scheduled: cancel, or done.
class _ScheduledActions extends ConsumerWidget {
  const _ScheduledActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(deletionStringsProvider);
    final provider = _DeletionConfirmScreenState._provider;
    final submitting = ref.watch(provider.select((f) => f.submitting));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BalsmButton(
          label: m.publicCancelAction,
          loading: submitting,
          onPressed: submitting ? null : () => unawaited(ref.read(provider.notifier).cancelDeletion()),
        ),
        const SizedBox(height: 10),
        BalsmButton(
          label: coreMessagesOf(context).common.done,
          variant: BalsmButtonVariant.secondary,
          onPressed: () => context.go('/'),
        ),
      ],
    );
  }
}

/// `m:ss`.
String _clock(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Counts down to the purge once a second; the ticker is this card's own.
class _GraceCountdownCard extends ConsumerStatefulWidget {
  const _GraceCountdownCard({required this.graceUntil});

  final DateTime graceUntil;

  @override
  ConsumerState<_GraceCountdownCard> createState() => _GraceCountdownCardState();
}

class _GraceCountdownCardState extends ConsumerState<_GraceCountdownCard> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(deletionStringsProvider);
    final graceUntil = widget.graceUntil;
    final remaining = graceUntil.difference(DateTime.now().toUtc());
    final formatted = DateFormat.yMMMMd().add_jm().format(graceUntil.toLocal());
    return Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: AppColors.dangerBackground,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.danger.withAlpha(60)),
      ),
      child: Column(
        children: [
          Text(
            m.scheduledFor,
            style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            formatted,
            style: const TextStyle(
              fontSize: FontSizes.body,
              fontWeight: FontWeight.w700,
              color: AppColors.danger,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _formatRemaining(m, remaining),
            style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textTertiary),
          ),
        ],
      ),
    );
  }

  String _formatRemaining(Messages m, Duration d) {
    if (d.isNegative) return m.graceEnded;
    final days = d.inDays;
    final hours = d.inHours % 24;
    final minutes = d.inMinutes % 60;
    final seconds = d.inSeconds % 60;
    if (days > 0) return m.remainingDays(days, hours);
    return m.remainingTime(hours, minutes, seconds);
  }
}
