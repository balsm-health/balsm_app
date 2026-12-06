import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/use_cases/deletion_status_use_cases.dart';
import '../i18n/i18n.dart';
import '../providers/deletion_link_flow.dart';

/// Opened by an emailed deletion link (`/deletion/confirm?token=…` or
/// `/deletion/cancel?token=…`). Nothing happens on open — mail scanners and
/// link previews open links too — the person taps the button, exactly as on
/// the web page. Works signed in or not: the token is the proof.
///
/// When the app cannot finish (offline, an older server), [onOpenInBrowser]
/// hands the same link to the browser, where the server's own page works.
class DeletionLinkScreen extends ConsumerStatefulWidget {
  const DeletionLinkScreen({
    required this.action,
    required this.token,
    super.key,
    this.onOpenInBrowser,
    this.onClose,
  });

  final DeletionLinkAction action;

  /// Single-use link token. Never logged.
  final String token;

  final VoidCallback? onOpenInBrowser;
  final VoidCallback? onClose;

  @override
  ConsumerState<DeletionLinkScreen> createState() => _DeletionLinkScreenState();
}

class _DeletionLinkScreenState extends ConsumerState<DeletionLinkScreen> {
  bool get _confirming => widget.action == DeletionLinkAction.confirm;

  Future<void> _go() => ref.read(deletionLinkProvider.notifier).follow(widget.action, widget.token);

  void _close() => widget.onClose != null ? widget.onClose!() : Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(deletionStringsProvider);
    final (:busy, :outcome) = ref.watch(deletionLinkProvider.select((s) => (busy: s.busy, outcome: s.outcome)));
    final (String title, String body) = switch (outcome) {
      null => _confirming ? (m.linkConfirmTitle, m.linkConfirmBody) : (m.linkCancelTitle, m.linkCancelBody),
      LinkDone(:final graceUntil) => _confirming
          ? (
              m.linkConfirmedTitle,
              graceUntil == null
                  ? m.scheduledBody
                  : '${m.deletedOn(DateFormat.yMMMMd().format(graceUntil.toLocal()))} ${m.changedMind}',
            )
          : (m.cancelled, m.safeBody),
      LinkGone() => (_confirming ? m.linkConfirmTitle : m.linkCancelTitle, m.linkExpired),
      LinkFailed() => (_confirming ? m.linkConfirmTitle : m.linkCancelTitle, ''),
    };
    final error = switch (outcome) {
      LinkFailed(:final message) => message,
      _ => null,
    };
    final finished = outcome is LinkDone || outcome is LinkGone;
    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BalsmAppBar.withBack(title: m.title, onBack: _close),
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
                children: [
                  Icon(
                    outcome is LinkDone || !_confirming ? Icons.verified_user_outlined : Icons.warning_amber_rounded,
                    size: 48,
                    color: outcome is LinkDone && !_confirming
                        ? AppColors.success
                        : _confirming
                            ? AppColors.danger
                            : AppColors.hueBlue,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: FontSizes.headline,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: FontSizes.description, color: ContrastPalette.of(context).textTertiary),
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 20),
                    BalsmErrorBanner(message: error),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!finished)
                    PButton(
                      _confirming ? m.confirm : m.keepAccount,
                      block: true,
                      variant: _confirming ? BtnVariant.danger : BtnVariant.primary,
                      loading: busy,
                      onTap: busy ? null : () => unawaited(_go()),
                    ),
                  if (error != null && widget.onOpenInBrowser != null) ...[
                    const SizedBox(height: 10),
                    PButton(
                      m.openInBrowser,
                      block: true,
                      variant: BtnVariant.secondary,
                      icon: Icons.open_in_new,
                      onTap: widget.onOpenInBrowser,
                    ),
                  ],
                  if (finished)
                    PButton(
                      coreMessagesOf(context).common.done,
                      block: true,
                      variant: BtnVariant.secondary,
                      onTap: _close,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
