import 'package:core/core.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// The strip under a page that scrolls, where the arrow sits.
const double _kStrip = 36;

/// Less than this left to scroll is a rounding error or bare padding, not
/// something the reader is missing.
const double _kWorthTelling = 12;

/// Shows that [child], a vertical scroll view, goes on past its bottom edge:
/// a small arrow in a strip of its own under the page, until the end is
/// reached. The arrow never lies over the page, so it covers nothing that can
/// be read or tapped.
///
/// For a page that is designed to fit and scrolls only when large system text
/// makes it longer: iOS and Android hide the scrollbar until a touch, so text
/// cut at the edge otherwise reads as the end of the page. While everything
/// fits there is no strip and the page has the whole height.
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
  /// `scrolls`: the page is longer than the whole height, so the strip is
  /// there. `more`: the end is not reached yet, so the arrow is in it.
  final _view = ValueNotifier<({bool scrolls, bool more})>((scrolls: false, more: false));

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  bool _read(ScrollMetrics m) {
    if (m.axis != Axis.vertical) return false;
    // Measured without the strip, so the strip never keeps itself there. It
    // stays at the end of the page too: the page does not move under a finger.
    final strip = _view.value.scrolls ? _kStrip : 0;
    final scrolls = m.maxScrollExtent - m.minScrollExtent - strip > _kWorthTelling;
    final next = (scrolls: scrolls, more: scrolls && m.extentAfter > _kWorthTelling);
    // Metrics change after layout and scrolls between frames; only a jump made
    // while a frame is being built has to wait for it to end.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _view.value = next;
      });
    } else {
      _view.value = next;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => n.depth == 0 && _read(n.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) => n.depth == 0 && _read(n.metrics),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: widget.child),
              ValueListenableBuilder(
                valueListenable: _view,
                builder: (_, view, __) => SizedBox(
                  height: view.scrolls ? _kStrip : 0,
                  child: view.more ? const _Arrow() : null,
                ),
              ),
            ],
          ),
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
