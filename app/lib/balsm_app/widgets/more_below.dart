import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// How much of the bottom edge fades while there is more below.
const double _kFade = 40;

/// Less than this left to scroll is a rounding error or bare padding, not
/// something the reader is missing.
const double _kWorthTelling = 12;

/// Shows that [child], a vertical scroll view, goes on past its bottom edge:
/// the last lines fade and a small arrow sits over them until the end is
/// reached.
///
/// For a page that is designed to fit and scrolls only when large system text
/// makes it longer: iOS and Android hide the scrollbar until a touch, so text
/// cut at the edge otherwise reads as the end of the page. Nothing is drawn
/// while everything fits.
///
/// The arrow is a picture, not a control: a screen reader already hears that
/// the page scrolls, from the scroll view itself.
class MoreBelow extends StatefulWidget {
  const MoreBelow({required this.child, super.key});
  final Widget child;

  @override
  State<MoreBelow> createState() => _MoreBelowState();
}

class _MoreBelowState extends State<MoreBelow> {
  // Not setState: view state lives in a listenable (CODING_STANDARDS §7).
  final _more = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _more.dispose();
    super.dispose();
  }

  bool _read(ScrollMetrics m) {
    if (m.axis != Axis.vertical) return false;
    final more = m.extentAfter > _kWorthTelling;
    // Metrics change after layout and scrolls between frames; only a jump made
    // while a frame is being built has to wait for it to end.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _more.value = more;
      });
    } else {
      _more.value = more;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => n.depth == 0 && _read(n.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) => n.depth == 0 && _read(n.metrics),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              _Fade(more: _more, child: widget.child),
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 4,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _more,
                  builder: (_, more, __) => more ? const _Arrow() : const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        ),
      );
}

/// Fades the bottom [_kFade] of [child] while [more]; the child keeps its
/// place in the tree, so its scroll position survives the change.
class _Fade extends StatelessWidget {
  const _Fade({required this.more, required this.child});
  final ValueListenable<bool> more;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: more,
        child: child,
        builder: (_, more, child) => ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            // Only the alpha counts (dstIn).
            colors: [AppColors.white, if (more) Colors.transparent else AppColors.white],
            stops: [math.max(0, 1 - _kFade / math.max(1, r.height)), 1],
          ).createShader(r),
          child: child,
        ),
      );
}

class _Arrow extends StatelessWidget {
  const _Arrow();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: Center(
            child: Container(
              key: const Key('moreBelow'),
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: ContrastPalette.of(context).boxBorder,
              ),
              child: const Icon(LucideIcons.chevronDown, size: 18, color: AppColors.textPrimary),
            ),
          ),
        ),
      );
}
