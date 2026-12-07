import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// What TalkBack and VoiceOver hear when nothing on screen would tell them:
/// announcements, and moving their focus to a title.
///
/// Every call is silent when no screen reader is listening. Messages are UI
/// text (an error line, a place name the patient picked); never pass PHI that
/// is not already on screen, and never log what is spoken.
abstract final class ScreenReader {
  /// How long a spoken message counts as "just said": a blocked Save speaks
  /// its first error, and the error line that appears with it would say it
  /// again.
  static const repeatWindow = Duration(milliseconds: 1500);

  static String? _lastMessage;
  static DateTime? _lastAt;

  /// Whether a screen reader (or another semantics client) is attached.
  static bool get listening => SemanticsBinding.instance.semanticsEnabled;

  /// Speaks [message] now. [assertive] interrupts what is being read — for a
  /// critical error, never for a status line.
  static void announce(BuildContext context, String message, {bool assertive = false}) {
    if (message.isEmpty) return;
    _remember(message);
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        Directionality.maybeOf(context) ?? TextDirection.ltr,
        assertiveness: assertive ? Assertiveness.assertive : Assertiveness.polite,
      ),
    );
  }

  /// [announce], unless the same [message] was spoken within [repeatWindow].
  static void announceOnce(BuildContext context, String message, {bool assertive = false}) {
    if (spokeRecently(message)) return;
    announce(context, message, assertive: assertive);
  }

  /// Whether [message] was spoken (or shown in a live region) within
  /// [repeatWindow].
  static bool spokeRecently(String message) {
    final at = _lastAt;
    return _lastMessage == message && at != null && DateTime.now().difference(at) < repeatWindow;
  }

  /// Records [message] as spoken without sending it — a live region that
  /// Android reads by itself.
  static void markSpoken(String message) => _remember(message);

  static void _remember(String message) {
    _lastMessage = message;
    _lastAt = DateTime.now();
  }

  /// Forgets the last message, so one test cannot silence the next.
  @visibleForTesting
  static void reset() {
    _lastMessage = null;
    _lastAt = null;
  }

  /// Moves screen-reader focus to the semantics node [context] draws (or the
  /// nearest one above it). Android and iOS only; a no-op elsewhere.
  static void focus(BuildContext context) {
    if (!listening || !context.mounted) return;
    context.findRenderObject()?.sendSemanticsEvent(const FocusSemanticEvent());
  }

  /// Moves screen-reader focus to the first heading under [context] — the
  /// title of a screen, sheet or dialog — or, when nothing is marked a
  /// heading, to its first line of text (most sheets open on their title).
  /// Returns whether there was anything to focus.
  static bool focusFirstHeading(BuildContext context) {
    if (!listening || !context.mounted) return false;
    final target = _first(context, _isHeading) ?? _first(context, (w) => w is RichText);
    if (target == null) return false;
    target.findRenderObject()?.sendSemanticsEvent(const FocusSemanticEvent());
    return true;
  }

  static bool _isHeading(Widget w) => w is Semantics && w.properties.header == true;

  /// The first element under [root], in build order, whose widget passes
  /// [test]. Subtrees a screen reader cannot reach (excluded, offstage) are
  /// skipped.
  static Element? _first(BuildContext root, bool Function(Widget) test) {
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      final w = e.widget;
      if (w is ExcludeSemantics && w.excluding) return;
      if (w is Offstage && w.offstage) return;
      if (w is Visibility && !w.visible) return;
      if (test(w)) {
        found = e;
        return;
      }
      e.visitChildren(visit);
    }

    root.visitChildElements(visit);
    return found;
  }
}

/// Whether a title should also name its route ([SemanticsProperties.namesRoute]).
///
/// As Material's `AppBar` does: Android announces the route by that name when it
/// opens. iOS speaks the name and then reads the focused title, so there the
/// heading alone is enough.
bool? get titleNamesRoute => switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => null,
      _ => true,
    };

/// A screen's title as a screen reader needs it: a heading of its own that
/// names the route, so TalkBack says the screen's name when it opens and a
/// swipe by headings lands on it. [RouteHeadingFocus] then moves focus to it.
class RouteTitle extends StatelessWidget {
  const RouteTitle({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, header: true, namesRoute: titleNamesRoute, child: child);
}

/// Moves screen-reader focus to the title of every screen, sheet and dialog
/// pushed on the navigator it observes, once its entrance has finished
/// (MASTER §7.3: "after page transition, focus moves to main content").
///
/// Install one per navigator (`MaterialApp.navigatorObservers`). Going back
/// needs nothing: the navigator already returns focus to where it was.
class RouteHeadingFocus extends NavigatorObserver {
  /// Android re-focuses on its own after a window change; a focus sent sooner
  /// is dropped. The navigator waits the same time before restoring focus.
  static const androidSettle = Duration(milliseconds: 300);

  /// The first route — the app opening — is left alone: the reader starts at
  /// the top by itself.
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _whenShown(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) _whenShown(newRoute);
  }

  void _whenShown(Route<dynamic> route) {
    if (route is! ModalRoute || !ScreenReader.listening) return;
    final animation = route.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      _afterFrame(route);
      return;
    }
    void onStatus(AnimationStatus status) {
      if (status == AnimationStatus.forward || status == AnimationStatus.reverse) return;
      animation.removeStatusListener(onStatus);
      if (status == AnimationStatus.completed) _afterFrame(route);
    }

    animation.addStatusListener(onStatus);
  }

  void _afterFrame(ModalRoute<dynamic> route) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (defaultTargetPlatform == TargetPlatform.android) {
        Timer(androidSettle, () => _focus(route));
      } else {
        _focus(route);
      }
    });
  }

  void _focus(ModalRoute<dynamic> route) {
    if (!route.isCurrent) return;
    if (route.subtreeContext case final context?) ScreenReader.focusFirstHeading(context);
  }
}

/// Moves screen-reader focus to the first heading under it when it appears —
/// for content swapped in place rather than pushed (the shell's tabs). Pushed
/// routes are covered by [RouteHeadingFocus].
class FocusHeadingOnShow extends StatefulWidget {
  const FocusHeadingOnShow({required this.child, super.key, this.enabled = true});
  final Widget child;

  /// False skips the move — the first screen at launch, where the reader
  /// starts at the top by itself.
  final bool enabled;

  @override
  State<FocusHeadingOnShow> createState() => _FocusHeadingOnShowState();
}

class _FocusHeadingOnShowState extends State<FocusHeadingOnShow> {
  @override
  void initState() {
    super.initState();
    if (!widget.enabled || !ScreenReader.listening) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Behind a sheet or a pushed screen, the reader stays where it is.
      if (ModalRoute.of(context)?.isCurrent == false) return;
      ScreenReader.focusFirstHeading(context);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A message — usually a form error — that a screen reader speaks when it
/// appears or changes, once, not on every rebuild (MASTER §7.3: inline errors
/// polite, critical ones assertive).
///
/// A polite message is a live region: Android reads it as it appears, and on
/// iOS, where live regions are not read, it is announced. An [assertive] one
/// is announced on both and interrupts. A message that was just spoken — the
/// blocked Save that said it a moment ago — is not repeated.
class LiveMessage extends StatefulWidget {
  const LiveMessage({required this.message, required this.child, super.key, this.assertive = false});

  /// What is spoken; usually the text [child] shows.
  final String message;
  final Widget child;
  final bool assertive;

  @override
  State<LiveMessage> createState() => _LiveMessageState();
}

class _LiveMessageState extends State<LiveMessage> {
  /// Whether Android should read this as a live region. False when the same
  /// words were just announced, so the region does not say them again.
  bool _live = true;
  String? _spoken;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _speak();
  }

  @override
  void didUpdateWidget(LiveMessage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message) _speak();
  }

  void _speak() {
    final message = widget.message;
    if (message == _spoken) return;
    _spoken = message;
    if (ScreenReader.spokeRecently(message)) {
      _live = false;
      return;
    }
    _live = !widget.assertive;
    if (widget.assertive || defaultTargetPlatform == TargetPlatform.iOS) {
      ScreenReader.announce(context, message, assertive: widget.assertive);
    } else {
      ScreenReader.markSpoken(message);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(container: true, liveRegion: _live, child: widget.child);
}
