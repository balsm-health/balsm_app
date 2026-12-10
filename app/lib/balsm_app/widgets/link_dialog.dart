import 'dart:async';
import 'dart:math' as math;

import 'package:auth/auth.dart' show LinkProvider;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../routes.dart';

/// The verified-address shortcut (linking.jsx `LnLinkDialog`): [provider]
/// (Google for a Gmail / Workspace address, Apple for iCloud, Gmail, Outlook…)
/// signed the person straight in to the existing account that address uses,
/// and the server linked it. [email] is that account's address, where the
/// heads-up went; empty when Apple did not share it this time. Display only —
/// never logged.
@immutable
class LinkNotice {
  const LinkNotice({required this.provider, required this.email, required this.serial});
  final LinkProvider provider;
  final String email;

  /// Tells one notice from the next.
  final int serial;

  @override
  bool operator ==(Object other) =>
      other is LinkNotice && other.provider == provider && other.email == email && other.serial == serial;

  @override
  int get hashCode => Object.hash(provider, email, serial);
}

/// A notice waiting to be shown. Set after sign-in; [LinkDialogHost] opens the
/// dialog once the app is on screen and clears it when the dialog closes.
class LinkNoticeController extends Notifier<LinkNotice?> {
  int _serial = 0;

  @override
  LinkNotice? build() => null;

  void show(LinkProvider provider, String email) =>
      state = LinkNotice(provider: provider, email: email, serial: ++_serial);

  void dismiss() => state = null;
}

final NotifierProvider<LinkNoticeController, LinkNotice?> linkNoticeProvider =
    NotifierProvider<LinkNoticeController, LinkNotice?>(LinkNoticeController.new);

/// How long the dialog takes to rise in.
const _riseDuration = Duration(milliseconds: 380);

/// Reduce Motion: a plain fade.
const _fadeDuration = Duration(milliseconds: 200);

/// The marks sliding together, the link, then the check drawing.
const _markDuration = Duration(milliseconds: 1350);

/// Whether the person asked for less motion (or uses a screen reader).
bool _reduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) || MediaQuery.accessibleNavigationOf(context);

/// Opens the alert dialog over whatever [context]'s navigator shows. It is
/// modal (the screen behind is inert and hidden from screen readers), closes
/// on Continue, Escape or Back, and never on its own or by tapping outside.
Future<void> showLinkDialog(BuildContext context, {required LinkProvider provider, required String email}) {
  final reduce = _reduceMotion(context);
  return showGeneralDialog<void>(
    context: context,
    routeSettings: const RouteSettings(name: 'auth/link_dialog'),
    barrierColor: AppColors.scrimHeavy,
    transitionDuration: reduce ? _fadeDuration : _riseDuration,
    pageBuilder: (_, __, ___) => LinkDialog(provider: provider, email: email),
    transitionBuilder: (context, animation, _, child) {
      if (reduce) return FadeTransition(opacity: animation, child: child);
      final curved = CurvedAnimation(parent: animation, curve: const Cubic(0.2, 0.8, 0.2, 1));
      return FadeTransition(
        opacity: curved,
        child: AnimatedBuilder(
          animation: curved,
          builder: (_, c) => Transform.translate(
            offset: Offset(0, 24 * (1 - curved.value)),
            child: Transform.scale(scale: 0.96 + 0.04 * curved.value, child: c),
          ),
          child: child,
        ),
      );
    },
  );
}

/// Opens the dialog over the app once a sign-in left a [LinkNotice] and the
/// app (past any disclosure gate) is on screen. Sits over the app navigator,
/// whose key it is given.
class LinkDialogHost extends ConsumerStatefulWidget {
  const LinkDialogHost({required this.navigatorKey, required this.child, super.key});
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<LinkDialogHost> createState() => _LinkDialogHostState();
}

class _LinkDialogHostState extends ConsumerState<LinkDialogHost> {
  bool _open = false;

  void _maybeOpen(LinkNotice? notice, String route) {
    if (_open || notice == null || route != AppRoutes.app) return;
    _open = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final nav = widget.navigatorKey.currentContext;
      if (!mounted || nav == null || !nav.mounted) {
        _open = false;
        return;
      }
      await showLinkDialog(nav, provider: notice.provider, email: notice.email);
      _open = false;
      if (mounted) ref.read(linkNoticeProvider.notifier).dismiss();
    });
  }

  @override
  Widget build(BuildContext context) {
    final notice = ref.watch(linkNoticeProvider);
    _maybeOpen(notice, AppScope.of(context).route);
    return widget.child;
  }
}

/// The dialog itself: the provider's and Balsm's marks linking with a check,
/// what happened, where the heads-up went, and Continue. Read as a dialog
/// named by its title; focus lands on Continue.
class LinkDialog extends StatefulWidget {
  const LinkDialog({required this.provider, required this.email, super.key});
  final LinkProvider provider;
  final String email;

  @override
  State<LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<LinkDialog> with SingleTickerProviderStateMixin {
  late final AnimationController _marks = AnimationController(vsync: this, duration: _markDuration);
  final FocusNode _continue = FocusNode(debugLabel: 'link dialog continue');
  final GlobalKey _continueKey = GlobalKey();
  bool _started = false;
  Timer? _focusTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_reduceMotion(context)) {
      _marks.value = 1;
    } else {
      _marks.forward();
    }
    _focusContinueWhenShown();
  }

  /// A screen reader lands on Continue once the dialog is up — after the
  /// navigator's own move to the first heading, which this follows.
  void _focusContinueWhenShown() {
    final animation = ModalRoute.of(context)?.animation;
    void focus() => WidgetsBinding.instance.addPostFrameCallback((_) {
          final delay = defaultTargetPlatform == TargetPlatform.android
              ? RouteHeadingFocus.androidSettle + const Duration(milliseconds: 50)
              : Duration.zero;
          _focusTimer = Timer(delay, () {
            if (!mounted) return;
            _continue.requestFocus();
            if (_continueKey.currentContext case final c?) ScreenReader.focus(c);
          });
        });
    if (animation == null || animation.isCompleted) {
      focus();
      return;
    }
    void onStatus(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      animation.removeStatusListener(onStatus);
      focus();
    }

    animation.addStatusListener(onStatus);
  }

  @override
  void dispose() {
    _focusTimer?.cancel();
    _marks.dispose();
    _continue.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final p = widget.provider.displayName;
    final body = widget.email.isEmpty ? t.dialog_body_plain(p) : t.dialog_body(p, '\u2066${widget.email}\u2069');
    final text = CurvedAnimation(parent: _marks, curve: const Interval(0.26, 0.52, curve: Curves.easeOut));
    return Directionality(
      textDirection: s.dir,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: Center(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Semantics(
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  label: t.dialog_title,
                  child: Material(
                    color: AppColors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.hero),
                      side: const BorderSide(color: AppColors.borderStrong),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(
                      padding: const EdgeInsetsDirectional.fromSTEB(22, 26, 22, 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ExcludeSemantics(child: _LinkMarks(provider: widget.provider, progress: _marks)),
                          const SizedBox(height: 18),
                          FadeTransition(
                            opacity: text,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    t.dialog_title,
                                    textAlign: TextAlign.center,
                                    style: Typo.title(ar: s.rtl).copyWith(fontSize: FontSizes.headline, height: 1.25),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  t.dialog_linked(p),
                                  textAlign: TextAlign.center,
                                  style: Typo.body(ar: s.rtl).copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  body,
                                  textAlign: TextAlign.center,
                                  style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          // Never waits for the animation.
                          Focus(
                            focusNode: _continue,
                            onKeyEvent: (_, event) {
                              final enter = event.logicalKey == LogicalKeyboardKey.enter ||
                                  event.logicalKey == LogicalKeyboardKey.space;
                              if (event is! KeyDownEvent || !enter) return KeyEventResult.ignored;
                              _close();
                              return KeyEventResult.handled;
                            },
                            child: PButton(
                              s.strings.common.continue_,
                              key: _continueKey,
                              large: true,
                              block: true,
                              accent: s.accent,
                              ar: s.rtl,
                              onTap: _close,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The provider and Balsm sliding together from either side, the link popping
/// in between, then the check drawing on the Balsm mark. Mirrors in Arabic.
/// Decorative: the text says the same.
class _LinkMarks extends AnimatedWidget {
  const _LinkMarks({required this.provider, required Animation<double> progress}) : super(listenable: progress);

  final LinkProvider provider;

  Animation<double> get _t => listenable as Animation<double>;

  /// The progress mapped through the part of the timeline [start]–[end] (seconds of
  /// [_markDuration]).
  double _at(double start, double end, {Curve curve = const Cubic(0.2, 0.8, 0.2, 1)}) {
    final total = _markDuration.inMilliseconds / 1000;
    return curve.transform(Interval(start / total, math.min(end / total, 1)).transform(_t.value));
  }

  /// lnPop: 0.3 → 1.15 → 1.
  static double _pop(double v) => v < 0.7 ? 0.3 + (1.15 - 0.3) * (v / 0.7) : 1.15 - 0.15 * ((v - 0.7) / 0.3);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final a = s.accent;
    final dir = s.rtl ? -1.0 : 1.0;
    final slide = _at(0.18, 0.63);
    final link = _at(0.55, 0.9, curve: Curves.linear);
    final check = _at(0.8, 1.15, curve: Curves.linear);
    final draw = _at(1, 1.35, curve: Curves.easeOut);
    return SizedBox(
      height: 64,
      child: Center(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: slide,
                  child: Transform.translate(
                    offset: Offset(-28 * dir * (1 - slide), 0),
                    child: _ProviderMark(provider),
                  ),
                ),
                const SizedBox(width: 8),
                Opacity(
                  opacity: link.clamp(0, 1),
                  child: Transform.scale(
                    scale: _pop(link),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(color: a.bg, shape: BoxShape.circle),
                      child: Icon(LucideIcons.link2, size: 16, color: a.d),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Opacity(
                  opacity: slide,
                  child: Transform.translate(
                    offset: Offset(28 * dir * (1 - slide), 0),
                    child: IconSquare(
                      LucideIcons.flower2,
                      bg: a.bg,
                      fg: a.d,
                      size: 46,
                      iconSize: 26,
                      radius: AppRadii.control,
                    ),
                  ),
                ),
              ],
            ),
            PositionedDirectional(
              end: -10,
              top: -4,
              child: Opacity(
                opacity: check.clamp(0, 1),
                child: Transform.scale(
                  scale: _pop(check),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: AppColors.hueMintInk,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.white, width: 3),
                    ),
                    child: CustomPaint(painter: _CheckPainter(draw)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The provider's mark as its sign-in button draws it: the Google "G" on
/// white, the white Apple on near-black.
class _ProviderMark extends StatelessWidget {
  const _ProviderMark(this.provider);
  final LinkProvider provider;

  @override
  Widget build(BuildContext context) {
    final apple = provider == LinkProvider.apple;
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: apple ? AppColors.nearBlack : AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: apple ? null : Border.all(color: AppColors.ink100),
      ),
      child: SvgPicture.string(apple ? kAppleSvg : kGoogleGSvg, width: 22, height: 22),
    );
  }
}

/// The check stroke (`M5 12.5l4.5 4.5L19 7.5` in a 24 box), drawn up to
/// [progress].
class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 24;
    final full = Path()
      ..moveTo(5 * unit, 12.5 * unit)
      ..lineTo(9.5 * unit, 17 * unit)
      ..lineTo(19 * unit, 7.5 * unit);
    final drawn = full.computeMetrics().fold<Path>(
          Path(),
          (out, m) => out..addPath(m.extractPath(0, m.length * progress), Offset.zero),
        );
    canvas.drawPath(
      drawn,
      Paint()
        ..color = AppColors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4 * unit
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}
