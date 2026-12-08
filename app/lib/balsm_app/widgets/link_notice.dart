import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';

/// The Gmail / Workspace shortcut's notice (linking.jsx `LnNotice`): Google
/// signed the person straight in to the existing account that address uses,
/// and the server linked it. [email] is that account's address (where the
/// heads-up email went). Display only — never logged.
@immutable
class LinkNotice {
  const LinkNotice({required this.email, required this.serial});
  final String email;

  /// Tells one notice from the next, so a second shortcut restarts the timer.
  final int serial;

  @override
  bool operator ==(Object other) => other is LinkNotice && other.email == email && other.serial == serial;

  @override
  int get hashCode => Object.hash(email, serial);
}

/// Whether the notice is up. Set after sign-in; [LinkNoticeHost] shows it over
/// whatever screen comes next and clears it.
class LinkNoticeController extends Notifier<LinkNotice?> {
  int _serial = 0;

  @override
  LinkNotice? build() => null;

  void show(String email) => state = LinkNotice(email: email, serial: ++_serial);

  void dismiss() => state = null;
}

final NotifierProvider<LinkNoticeController, LinkNotice?> linkNoticeProvider =
    NotifierProvider<LinkNoticeController, LinkNotice?>(LinkNoticeController.new);

/// How long the notice stays when nobody is touching or focusing it.
const kLinkNoticeDuration = Duration(seconds: 12);

/// Lays the notice over [child] (the app's navigator), at the top under the
/// safe area. It stays [kLinkNoticeDuration], longer while touched or focused
/// (the clock restarts when let go), and always has a close button.
class LinkNoticeHost extends ConsumerStatefulWidget {
  const LinkNoticeHost({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<LinkNoticeHost> createState() => _LinkNoticeHostState();
}

class _LinkNoticeHostState extends ConsumerState<LinkNoticeHost> {
  Timer? _timer;
  bool _touched = false;
  bool _focused = false;

  void _restart() {
    _timer?.cancel();
    if (_touched || _focused || ref.read(linkNoticeProvider) == null) return;
    _timer = Timer(kLinkNoticeDuration, ref.read(linkNoticeProvider.notifier).dismiss);
  }

  void _hold({bool? touched, bool? focused}) {
    _touched = touched ?? _touched;
    _focused = focused ?? _focused;
    if (_touched || _focused) {
      _timer?.cancel();
    } else {
      _restart();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(linkNoticeProvider, (_, next) {
      if (next == null) {
        _timer?.cancel();
        _touched = false;
        _focused = false;
      } else {
        _restart();
      }
    });
    final notice = ref.watch(linkNoticeProvider);
    final s = AppScope.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (notice != null)
          Directionality(
            textDirection: s.dir,
            child: PositionedDirectional(
              start: 12,
              end: 12,
              top: MediaQuery.paddingOf(context).top + 6,
              child: Listener(
                onPointerDown: (_) => _hold(touched: true),
                onPointerUp: (_) => _hold(touched: false),
                onPointerCancel: (_) => _hold(touched: false),
                child: Focus(
                  skipTraversal: true,
                  onFocusChange: (focused) => _hold(focused: focused),
                  // Never taller than the screen: under very large text its words
                  // scroll inside the card rather than run off the bottom.
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).vertical - 18)
                          .clamp(BalsmWindow.touchTarget, double.infinity),
                    ),
                    child: LinkNoticeCard(
                      key: ValueKey(notice.serial),
                      email: notice.email,
                      onClose: ref.read(linkNoticeProvider.notifier).dismiss,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The card itself (linking.jsx `LnNoticeCard`): a check, what happened, where
/// the heads-up went, and a close button. Spoken once as it appears (polite).
class LinkNoticeCard extends StatelessWidget {
  const LinkNoticeCard({required this.email, required this.onClose, super.key});
  final String email;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    // The address stays left to right inside an Arabic sentence.
    final headsUp = t.notice_heads_up('\u2066$email\u2069');
    return Material(
      type: MaterialType.transparency,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 6, 12),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: AppColors.borderStrong),
          boxShadow: AppShadows.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(
              child: IconSquare(
                LucideIcons.check,
                bg: AppColors.successBackground,
                fg: AppColors.onSuccessBackground,
                size: 36,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SingleChildScrollView(
                // The words are the live region (said once, politely); the
                // close button is a node of its own beside it.
                child: LiveMessage(
                  message: '${t.notice_title} $headsUp',
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.notice_title,
                          style: Typo.bodySm(ar: s.rtl)
                              .copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary, height: 1.4),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          headsUp,
                          style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              container: true,
              button: true,
              label: t.notice_dismiss,
              onTap: onClose,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                child: const SizedBox(
                  width: BalsmWindow.touchTarget,
                  height: BalsmWindow.touchTarget,
                  child: Icon(LucideIcons.x, size: 18, color: AppColors.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
