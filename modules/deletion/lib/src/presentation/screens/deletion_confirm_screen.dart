import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/use_cases/cancel_deletion_use_case.dart';
import '../../application/use_cases/delete_account_now_use_case.dart';
import '../../application/use_cases/deletion_status_use_cases.dart';
import '../../application/use_cases/request_deletion_use_case.dart';
import '../../domain/value_objects/deletion_status.dart';
import '../i18n/i18n.dart';
import '../widgets/deletion_reauth_sheet.dart';

/// How long Resend stays disabled after an email goes out.
const kResendCooldown = Duration(seconds: 60);

/// Final "Are you sure?" confirmation with a live grace countdown.
///
/// Opens on whatever the server says (`GET /account/deletion/status`), read on
/// open and again whenever the app returns to the foreground — the person
/// usually leaves to open the email:
/// - nothing pending: "Are you sure?". Submitting calls `POST /deletion/intake`;
///   when the server asks for a recent sign-in (403 `ReauthRequired`) the
///   re-auth sheet opens and the request goes again with the proof.
/// - awaiting the emailed link: "Check your email" with the masked address,
///   Resend (with a cooldown) and Cancel request.
/// - scheduled: the grace countdown, with Cancel deletion.
///
/// Dev-flavor builds also offer "Delete now (dev)" (`POST /deletion/immediate`),
/// behind the same re-authentication; [onDeletedNow] then signs the user out.
/// Staging and prod builds never show it, whatever the server allows.
class DeletionConfirmScreen extends ConsumerStatefulWidget {
  const DeletionConfirmScreen({super.key, this.onDeletedNow, this.deleteNowEnabled = false});

  /// The host's `account_delete_now` feature flag. "Delete now (dev)" shows
  /// only in dev-flavor builds with this on.
  final bool deleteNowEnabled;

  /// Clears the local session after an immediate deletion (the host app owns
  /// sign-out; this module does not depend on auth).
  final Future<void> Function()? onDeletedNow;

  @override
  ConsumerState<DeletionConfirmScreen> createState() => _DeletionConfirmScreenState();
}

class _DeletionConfirmScreenState extends ConsumerState<DeletionConfirmScreen> {
  bool _submitting = false;
  String? _error;
  String? _info;
  DateTime? _graceUntil;

  /// The server's answer; null until it arrives, or when this server has no
  /// status endpoint (then this session's own answer decides).
  DeletionStatus? _status;

  /// Bumped by every status read and every action: a read whose number is no
  /// longer current lands after something newer and is dropped.
  int _statusGeneration = 0;

  /// Seconds before Resend works again; counted down by the ticker.
  int _resendLeft = 0;
  Timer? _ticker;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _loadStatus);
    unawaited(_loadStatus());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    // A request in flight decides the state when it answers; a read now would
    // race it.
    if (_submitting) return;
    final generation = ++_statusGeneration;
    final result = await ref.read(loadDeletionStatusUseCaseProvider).call();
    // Stale: an action (or a later read) happened while this one was out.
    if (!mounted || generation != _statusGeneration) return;
    // A failed read changes nothing: the screen keeps what it already knows.
    if (result case AppSuccess(:final value)) _apply(value);
  }

  void _apply(DeletionStatus status) {
    final awaiting = ref.read(deletionAwaitingEmailProvider.notifier);
    if (status.state == DeletionStatusState.awaitingEmailConfirmation) {
      awaiting.markAwaiting();
    } else {
      awaiting.clear();
    }
    setState(() {
      _status = status;
      _graceUntil = status.state == DeletionStatusState.scheduled ? status.graceUntil : null;
    });
    _syncTicker();
  }

  /// One timer drives both the grace countdown and the resend cooldown.
  void _syncTicker() {
    final needed = _graceUntil != null || _resendLeft > 0;
    if (needed && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          if (_resendLeft > 0) _resendLeft--;
        });
        if (_graceUntil == null && _resendLeft == 0) {
          _ticker?.cancel();
          _ticker = null;
        }
      });
    } else if (!needed) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _startCooldown([Duration? wait]) {
    setState(() => _resendLeft = (wait ?? kResendCooldown).inSeconds);
    _syncTicker();
  }

  bool get _scheduled => _status?.state == DeletionStatusState.scheduled;

  bool get _awaitingEmail => switch (_status) {
        final s? => s.state == DeletionStatusState.awaitingEmailConfirmation,
        null => ref.watch(deletionAwaitingEmailProvider),
      };

  void _begin() {
    // Whatever a read still out would say is older than this action's answer.
    _statusGeneration++;
    setState(() {
      _submitting = true;
      _error = null;
      _info = null;
    });
  }

  void _fail(String message) => setState(() {
        _submitting = false;
        _error = message;
      });

  Future<void> _confirm() async {
    _begin();
    final useCase = ref.read(requestDeletionUseCaseProvider);
    final result = await sendWithReauth(
      context,
      ref,
      (proof) => useCase.call(reauth: proof),
      onSheet: () => setState(() => _submitting = false),
      onProof: _begin,
    );
    if (!mounted) return;
    if (result == null) return setState(() => _submitting = false);
    result.fold(
      (intake) {
        if (intake.awaitsEmailConfirmation) {
          ref.read(deletionAwaitingEmailProvider.notifier).markAwaiting();
          setState(() {
            _submitting = false;
            _status = const DeletionStatus(state: DeletionStatusState.awaitingEmailConfirmation);
          });
          _startCooldown();
          // Picks up the masked address the email went to.
          unawaited(_loadStatus());
          return;
        }
        setState(() {
          _submitting = false;
          _graceUntil = intake.graceUntil;
          _status = DeletionStatus(state: DeletionStatusState.scheduled, graceUntil: intake.graceUntil);
        });
        _syncTicker();
      },
      (failure) => _fail(failure.message),
    );
  }

  Future<void> _resend() async {
    final m = ref.read(deletionStringsProvider);
    _begin();
    final outcome = await ref.read(resendDeletionEmailUseCaseProvider).call();
    if (!mounted) return;
    switch (outcome) {
      case ResendSent(:final status):
        _apply(status);
        setState(() {
          _submitting = false;
          _info = m.resendSent;
        });
        _startCooldown();
      case ResendRateLimited(:final retryAfter):
        _fail(m.resendLimited);
        _startCooldown(retryAfter);
      case ResendNothingPending():
        setState(() => _submitting = false);
        await _loadStatus();
      case ResendFailed(:final failure):
        _fail(failure.message);
    }
  }

  Future<void> _cancelPending() async {
    final m = ref.read(deletionStringsProvider);
    _begin();
    final result = await ref.read(cancelPendingDeletionUseCaseProvider).call();
    if (!mounted) return;
    result.fold(
      (status) {
        _apply(status);
        setState(() {
          _resendLeft = 0;
          _submitting = false;
          _info = m.safeBody;
        });
      },
      (failure) => _fail(failure.message),
    );
  }

  Future<void> _cancel() async {
    _begin();
    final result = await ref.read(cancelDeletionUseCaseProvider).call();
    if (!mounted) return;
    result.fold(
      (_) => context.goNamed('deletion.cancelled'),
      (failure) => _fail(failure.message),
    );
  }

  bool get _showDeleteNow => widget.deleteNowEnabled && FlavorConfig.currentOrNull?.flavor == Flavor.dev;

  Future<void> _deleteNow() async {
    final m = ref.read(deletionStringsProvider);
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
    if (confirmed != true || !mounted) return;

    _begin();
    final useCase = ref.read(deleteAccountNowUseCaseProvider);
    final result = await sendWithReauth(
      context,
      ref,
      (proof) => useCase.call(reauth: proof),
      onSheet: () => setState(() => _submitting = false),
      onProof: _begin,
    );
    if (!mounted) return;
    if (result == null) return setState(() => _submitting = false);
    await result.fold(
      (deleted) async {
        if (deleted) {
          // The account is gone: nothing about its deletion is pending.
          ref.read(deletionAwaitingEmailProvider.notifier).clear();
          await widget.onDeletedNow?.call();
          return;
        }
        _fail(m.deleteNowUnavailable);
      },
      (failure) async => _fail(failure.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(deletionStringsProvider);
    final grace = _graceUntil;
    // Scheduled with or without a readable date: never "Are you sure?" again.
    final scheduled = _scheduled;
    final awaitingEmail = !scheduled && _awaitingEmail;
    final sentTo = _status?.emailSentTo;
    final wait = _resendLeft;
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
                  if (_info case final info?) ...[
                    const SizedBox(height: 20),
                    Text(
                      info,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: FontSizes.bodySm, color: AppColors.textSecondary),
                    ),
                  ],
                  if (_error case final error?) ...[
                    const SizedBox(height: 20),
                    BalsmErrorBanner(message: error),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
              child: awaitingEmail
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BalsmButton(
                          label: wait == 0 ? m.resendEmail : m.resendIn(_clock(wait)),
                          variant: BalsmButtonVariant.secondary,
                          loading: _submitting,
                          onPressed: _submitting || wait > 0 ? null : _resend,
                        ),
                        const SizedBox(height: 10),
                        BalsmButton(
                          label: m.cancelRequest,
                          variant: BalsmButtonVariant.secondary,
                          onPressed: _submitting ? null : _cancelPending,
                        ),
                        const SizedBox(height: 10),
                        BalsmButton(
                          label: coreMessagesOf(context).common.done,
                          onPressed: () => context.go('/'),
                        ),
                      ],
                    )
                  : scheduled
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BalsmButton(
                              label: m.publicCancelAction,
                              loading: _submitting,
                              onPressed: _submitting ? null : _cancel,
                            ),
                            const SizedBox(height: 10),
                            BalsmButton(
                              label: coreMessagesOf(context).common.done,
                              variant: BalsmButtonVariant.secondary,
                              onPressed: () => context.go('/'),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BalsmButton(
                              label: m.confirmAction,
                              variant: BalsmButtonVariant.danger,
                              loading: _submitting,
                              onPressed: _submitting ? null : _confirm,
                            ),
                            if (_showDeleteNow) ...[
                              const SizedBox(height: 10),
                              BalsmButton(
                                label: m.deleteNowAction,
                                variant: BalsmButtonVariant.secondary,
                                onPressed: _submitting ? null : _deleteNow,
                              ),
                            ],
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `m:ss`.
String _clock(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

class _GraceCountdownCard extends ConsumerWidget {
  const _GraceCountdownCard({required this.graceUntil});

  final DateTime graceUntil;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(deletionStringsProvider);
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
