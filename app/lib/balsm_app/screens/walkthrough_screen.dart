import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../i18n/strings.i69n.dart';
import '../kit.dart';
import '../responsive.dart';
import '../routes.dart';
import '../tokens.dart';
import '../widgets/balsm_mark.dart';
import '../widgets/language_pill.dart';
import '../widgets/more_below.dart';

// The 28pt icon tile in a walkthrough demo row.
const _iconTileRadius = 8.0;
// The demo tab bar, drawn at the scale of the mock phone.
const _tabLabelFontSize = 11.5;
// A demo row, drawn at the scale of the mock phone.
const _demoRowFontSize = 12.5;
// The illustration's box, and what it shrinks to at large system text, where
// the copy needs the room more.
const _stageSize = 208.0;
const _stageSizeLargeText = 132.0;
// One cycle of the looping walkthrough demo.
const _demoLoop = Duration(milliseconds: 2700);

// Walkthrough-only shadows (`walkthrough.css`). Their alpha and blur differ from the shared
// AppShadows scale, so they stay local to this screen rather than aliased to it.
const List<BoxShadow> _tileShadow = [
  BoxShadow(color: Color(0x1A14202B), blurRadius: 36, offset: Offset(0, 16)), // rgba(20,32,43,0.10)
  BoxShadow(color: Color(0x0F14202B), blurRadius: 8, offset: Offset(0, 3)), // rgba(20,32,43,0.06)
];
const List<BoxShadow> _demoShadow = [
  BoxShadow(color: Color(0x1F14202B), blurRadius: 36, offset: Offset(0, 16)), // rgba(20,32,43,0.12)
  BoxShadow(color: Color(0x0F14202B), blurRadius: 8, offset: Offset(0, 3)), // rgba(20,32,43,0.06)
];
const List<BoxShadow> _tabOnShadow = [
  BoxShadow(color: Color(0x1F14202B), blurRadius: 4, offset: Offset(0, 1)), // rgba(20,32,43,0.12)
];

/// How wide [label] is on one line in [style], at the reader's text size and
/// weight: what decides whether labels fit side by side.
double _lineWidth(BuildContext context, String label, TextStyle style) {
  final merged = DefaultTextStyle.of(context).style.merge(style);
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: MediaQuery.boldTextOf(context) ? merged.copyWith(fontWeight: FontWeight.bold) : merged,
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width.ceilToDouble() + 1;
}

/// First-run onboarding walkthrough — Treatment **A · Petal** from the live
/// Claude Design (`wt-treatments.jsx`, skin `petal`), picked over the
/// Watercolor and Editorial alternatives: calm, cream-surfaced, centered,
/// matching the Welcome screen's existing light aesthetic most closely.
///
/// Three narrative slides (vision → an interactive "day with Balsm" demo →
/// data ownership), swipe or tap through. Ends by handing off straight to
/// Welcome — the prototype's separate end/replay card only existed to
/// *demonstrate* that handoff in a standalone comparison harness; the real
/// app does the handoff directly, same pattern as `_UnderEighteenScreen` in
/// auth_flow.dart diverging from prototype-only chrome.
///
/// Shown once per device: [PatientAppState.go] marks `walkthroughSeen` the
/// moment this route is left, so a returning (never-signed-in) user who
/// closed the app mid-flow lands on Welcome next time, not back here.
class WalkthroughScreen extends StatefulWidget {
  const WalkthroughScreen({super.key});
  @override
  State<WalkthroughScreen> createState() => _WalkthroughScreenState();
}

class _Slide {
  const _Slide({
    required this.accent,
    required this.ink,
    required this.eyebrow,
    required this.title,
    required this.body,
    this.demo = false,
    this.note,
  });
  final Accent accent;

  /// The accent's ink, for the eyebrow: the bright hue and its darker shade
  /// are both under 4.5:1 on the cream ground.
  final Color ink;
  final String eyebrow;
  final String title;
  final String body;
  final bool demo;

  /// A quieter line under [body]. Used by the data-ownership slide to disclose
  /// analytics before it starts collecting — product analytics is opt-OUT, so
  /// the first run is the only honest place to say so.
  final String? note;
}

class _WalkthroughScreenState extends State<WalkthroughScreen> {
  int _index = 0;
  int _dir = 1; // last-move direction: +1 forward, -1 back — drives slide-in offset
  double _dx = 0; // live drag offset, px — resets on release
  double? _dragStartX;

  List<_Slide> _slides(PatientAppState s) {
    final wt = s.strings.walkthrough;
    return [
      _Slide(
        accent: Accent.emerald,
        ink: AppColors.hueEmeraldInk,
        eyebrow: wt.wt_eyebrow_1,
        title: wt.wt_title_1,
        body: wt.wt_body_1,
      ),
      _Slide(
        accent: Accent.blue,
        ink: AppColors.hueBlueInk,
        eyebrow: wt.wt_eyebrow_2,
        title: wt.wt_title_2,
        body: wt.wt_body_2,
        demo: true,
      ),
      _Slide(
        accent: Accent.aqua,
        ink: AppColors.hueAquaInk,
        eyebrow: wt.wt_eyebrow_3,
        title: wt.wt_title_3,
        body: wt.wt_body_3,
        note: wt.wt_analytics_note,
      ),
    ];
  }

  void _finish(PatientAppState s) => s.go(AppRoutes.welcome);

  void _next(int total, PatientAppState s) {
    if (_index >= total - 1) {
      _finish(s);
      return;
    }
    setState(() {
      _dir = 1;
      _index += 1;
    });
  }

  void _prev() {
    if (_index <= 0) return;
    setState(() {
      _dir = -1;
      _index -= 1;
    });
  }

  void _goTo(int i) {
    if (i < 0 || i == _index) return;
    setState(() {
      _dir = i > _index ? 1 : -1;
      _index = i;
    });
  }

  void _onDragStart(DragStartDetails d) => _dragStartX = d.globalPosition.dx;

  void _onDragUpdate(DragUpdateDetails d) {
    final start = _dragStartX;
    if (start == null) return;
    setState(() => _dx = d.globalPosition.dx - start);
  }

  void _onDragEnd(DragEndDetails d, bool rtl, int total, PatientAppState s) {
    final dx = _dx;
    _dragStartX = null;
    setState(() => _dx = 0);
    const threshold = 46.0;
    if (dx.abs() < threshold) return;
    // Dragged toward the leading edge → forward (mirrored under RTL, same as
    // the design's `useWtSwipe`).
    var forward = dx < 0;
    if (rtl) forward = !forward;
    // A swipe only moves between slides. Past the last one it does nothing:
    // leaving the walkthrough is a deliberate press of Get started (or Skip),
    // never a stray gesture.
    if (forward) {
      if (_index < total - 1) _next(total, s);
    } else {
      _prev();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final slides = _slides(s);
    final total = slides.length;
    final slide = slides[_index];
    final wt = s.strings.walkthrough;
    final rtl = s.rtl;

    return DecoratedBox(
      decoration: const BoxDecoration(color: AppColors.cream50),
      child: SafeArea(
        child: ContentColumn(
          maxWidth: 440,
          child: GestureDetector(
            onHorizontalDragStart: _onDragStart,
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: (d) => _onDragEnd(d, rtl, total, s),
            behavior: HitTestBehavior.translucent,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 5, 20, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // The same switch as the welcome screen, at the start edge
                      // opposite Skip, so a reader can change language before
                      // reading a word of the story.
                      const LanguagePill(),
                      _SkipButton(label: wt.wt_skip, onTap: () => _finish(s)),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Motion.base,
                    switchInCurve: Motion.easeOut,
                    switchOutCurve: Motion.easeOut,
                    // `wtSlideIn`: the incoming slide enters from ±26px (data-dir),
                    // fading in as it settles — no exit animation on the outgoing
                    // one, matching the design's key-remount (not cross-fade).
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween(begin: Offset(_dir * 0.08, 0), end: Offset.zero).animate(anim),
                        child: child,
                      ),
                    ),
                    layoutBuilder: (current, previous) => current ?? const SizedBox.shrink(),
                    child: Padding(
                      key: ValueKey(_index),
                      padding: const EdgeInsetsDirectional.fromSTEB(30, 8, 30, 8),
                      child: Transform.translate(
                        offset: Offset(_dx * 0.05, 0),
                        child: _MarkSlide(slide: slide, ar: rtl, strings: wt),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 30),
                  child: Column(
                    children: [
                      _Dots(
                        total: total,
                        index: _index,
                        accent: slide.accent,
                        onGo: _goTo,
                        label: wt.a11y_step(_index + 1, total),
                      ),
                      const SizedBox(height: 18),
                      _WtActions(
                        showBack: _index > 0,
                        backLabel: s.strings.common.back,
                        nextLabel: _index == total - 1 ? wt.wt_start : wt.wt_next,
                        ar: rtl,
                        onBack: _prev,
                        onNext: () => _next(total, s),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Slide body — icon/aura stage or the interactive demo, then copy ───
class _MarkSlide extends StatelessWidget {
  const _MarkSlide({required this.slide, required this.ar, required this.strings});
  final _Slide slide;
  final bool ar;
  final WalkthroughStrings strings;
  @override
  Widget build(BuildContext context) {
    // Centred in the space the slide has, and scrolling when large system
    // text makes the copy taller than that space.
    return LayoutBuilder(
      builder: (context, box) => MoreBelow(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // The mark and its aura are illustration; the copy below says it all.
                if (slide.demo)
                  _WtDayDemo(accent: slide.accent, ar: ar, strings: strings)
                else
                  ExcludeSemantics(child: _MarkStage(slide: slide)),
                const SizedBox(height: 34),
                // `.wt-mark-copy { max-width: 332px }` constrains the whole copy
                // block, not just the body line — eyebrow and title share the cap too.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 332),
                  child: Column(
                    children: [
                      // `.eyebrow-l { text-transform: uppercase }` — a no-op on Arabic.
                      Text(
                        slide.eyebrow.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: Typo.eyebrow(slide.ink, ar: ar),
                      ),
                      const SizedBox(height: 13),
                      Semantics(
                        container: true,
                        header: true,
                        child: Text(
                          slide.title,
                          textAlign: TextAlign.center,
                          style: Typo.display(ar: ar)
                              .copyWith(fontSize: FontSizes.title, height: 1.16, letterSpacing: ar ? 0 : -0.52),
                        ),
                      ),
                      const SizedBox(height: 13),
                      Text(slide.body, textAlign: TextAlign.center, style: Typo.bodyOf(context, ar: ar)),
                      if (slide.note case final note?) ...[
                        const SizedBox(height: 12),
                        Text(note, textAlign: TextAlign.center, style: Typo.metaOf(context, ar: ar)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft hue-tinted aura behind a white icon tile (`.wt-aura` + `.wt-mark-tile`).
class _MarkStage extends StatelessWidget {
  const _MarkStage({required this.slide});
  final _Slide slide;
  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: BalsmWindow.isLargeText(context) ? _stageSizeLargeText : _stageSize,
        child: FittedBox(
          child: SizedBox.square(
            dimension: _stageSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // `.wt-aura { position: absolute; inset: -16px; }` on the 208px
                // stage — the aura box is 240px, overflowing the stage by design.
                OverflowBox(
                  maxWidth: 240,
                  maxHeight: 240,
                  child: _MarkAura(color: slide.accent.main),
                ),
                Container(
                  width: 132,
                  height: 132,
                  alignment: Alignment.center,
                  decoration:
                      const BoxDecoration(color: AppColors.white, shape: BoxShape.circle, boxShadow: _tileShadow),
                  child: _slideGlyph(context, slide),
                ),
              ],
            ),
          ),
        ),
      );
}

Widget _slideGlyph(BuildContext context, _Slide slide) {
  // Vision slide (emerald) shows the ring brand mark at markSize=104;
  // the data-ownership slide (aqua) shows a single accent icon at size=50 —
  // both per `<WtGlyph slide={slide} size={50} markSize={104} .../>` in
  // wt-treatments.jsx's Petal skin.
  if (slide.accent == Accent.emerald) return const BalsmFlower(size: 104);
  return Icon(LucideIcons.shieldCheck, size: 50, color: ContrastPalette.of(context).accent(slide.accent).main);
}

/// `.wt-aura` — four offset, blurred radial-gradient blobs arranged in a
/// diagonal "petal" pattern (not a single centered halo), breathing
/// 0.96→1.04 scale over 5.4s ease-in-out (`@keyframes wtBreathe`). Positions/
/// sizes/alphas below are converted from the CSS multi-background-layer
/// declaration (background-position % against a 240×240 box).
class _MarkAura extends StatefulWidget {
  const _MarkAura({required this.color});
  final Color color;
  @override
  State<_MarkAura> createState() => _MarkAuraState();
}

class _MarkAuraState extends State<_MarkAura> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: _demoLoop)..repeat(reverse: true);
  late final Animation<double> _scale = Tween(begin: 0.96, end: 1.04).animate(
    CurvedAnimation(parent: _c, curve: Curves.easeInOut),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static const List<({double alpha, double dx, double dy, double size})> _blobs = [
    (dx: 0.363, dy: 0.340, size: 0.62, alpha: 0.34), // 14% 8% / 62% 62%
    (dx: 0.644, dy: 0.380, size: 0.60, alpha: 0.26), // 86% 20% / 60% 60%
    (dx: 0.643, dy: 0.660, size: 0.58, alpha: 0.22), // 84% 88% / 58% 58%
    (dx: 0.378, dy: 0.652, size: 0.62, alpha: 0.28), // 18% 90% / 62% 62%
  ];

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final blur = ImageFiltered(
      imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
      child: SizedBox(
        width: 240,
        height: 240,
        child: Stack(
          children: [
            ..._blobs.map(
              (b) => PositionedDirectional(
                start: 240 * b.dx - 240 * b.size / 2,
                top: 240 * b.dy - 240 * b.size / 2,
                width: 240 * b.size,
                height: 240 * b.size,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [widget.color.withValues(alpha: b.alpha), widget.color.withValues(alpha: 0)],
                      stops: const [0, 0.72], // radial-gradient(closest-side, color, transparent 72%)
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (reduce) return blur;
    return AnimatedBuilder(
      animation: _scale,
      builder: (_, child) => Transform.scale(scale: _scale.value, child: child),
      child: blur,
    );
  }
}

// ── Interactive "day with Balsm" demo (shared marketing preview, non-PHI) ──
class _WtDayDemo extends StatefulWidget {
  const _WtDayDemo({required this.accent, required this.ar, required this.strings});
  final Accent accent;
  final bool ar;
  final WalkthroughStrings strings;
  @override
  State<_WtDayDemo> createState() => _WtDayDemoState();
}

class _WtDayDemoState extends State<_WtDayDemo> {
  int _tab = 0;
  int _mood = 2;
  int _pin = 0;
  bool _auto = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 3400), (_) {
      if (_auto && mounted) setState(() => _tab = (_tab + 1) % 3);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _pick(int i) {
    _auto = false;
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final wt = widget.strings;
    final tabs = [
      (LucideIcons.fileText, wt.wt_demo_record),
      (LucideIcons.activity, wt.wt_demo_checkin),
      (LucideIcons.mapPin, wt.wt_demo_nearby),
    ];
    return GestureDetector(
      // Absorb horizontal drags so tapping/scrubbing the demo never swipes
      // the walkthrough slide underneath it.
      onHorizontalDragStart: (_) {},
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 332),
        child: Container(
          // 12 all round as drawn; the tab bar's own 4 of touch room is part of it.
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 12),
          decoration: const BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.xl)),
            boxShadow: _demoShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DemoTabBar(tabs: tabs, current: _tab, accent: widget.accent, ar: widget.ar, onPick: _pick),
              const SizedBox(height: 6),
              // `.wt-demo-panel { min-height: 108px }` — a floor, not a fixed
              // height: the Record tab's two rows render slightly taller than
              // 108px with real font metrics, so a hard SizedBox clipped/
              // overflowed here. ConstrainedBox lets it grow instead.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 108),
                child: AnimatedSwitcher(
                  duration: Motion.base,
                  child: KeyedSubtree(
                    key: ValueKey(_tab),
                    child: switch (_tab) {
                      0 => _DemoRecords(accent: widget.accent, ar: widget.ar, strings: wt),
                      1 => _DemoCheckin(
                          accent: widget.accent,
                          mood: _mood,
                          strings: wt,
                          onMood: (i) => setState(() {
                            _auto = false;
                            _mood = i;
                          }),
                        ),
                      _ => _DemoMap(
                          accent: widget.accent,
                          pin: _pin,
                          ar: widget.ar,
                          strings: wt,
                          onPin: (i) => setState(() {
                            _auto = false;
                            _pin = i;
                          }),
                        ),
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The demo's three tabs. Equal shares of one row as designed; where a name is
/// wider than its share (large system text, a narrow phone) each tab takes the
/// width its name needs and they go onto as many lines as that takes.
class _DemoTabBar extends StatelessWidget {
  const _DemoTabBar({
    required this.tabs,
    required this.current,
    required this.accent,
    required this.ar,
    required this.onPick,
  });
  final List<(IconData, String)> tabs;
  final int current;
  final Accent accent;
  final bool ar;
  final ValueChanged<int> onPick;

  static const double _gap = 4;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final share = (box.maxWidth - 2 * _gap - (tabs.length - 1) * _gap) / tabs.length;
          final needed = tabs.map((t) => _DemoTab.widthOf(context, t.$2, ar: ar)).reduce(math.max);
          final items = tabs.indexed
              .map(
                (e) => _DemoTab(
                  icon: e.$2.$1,
                  label: e.$2.$2,
                  on: e.$1 == current,
                  accent: accent,
                  ar: ar,
                  onTap: () => onPick(e.$1),
                ),
              )
              .toList();
          return Stack(
            children: [
              // The bar as drawn, 4 in from the tabs' 48dp touch height.
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.cream100,
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _gap),
                child: needed <= share
                    ? Row(spacing: _gap, children: items.map((t) => Expanded(child: t)).toList())
                    : SizedBox(
                        width: double.infinity,
                        child: Wrap(alignment: WrapAlignment.center, spacing: _gap, children: items),
                      ),
              ),
            ],
          );
        },
      );
}

class _DemoTab extends StatelessWidget {
  const _DemoTab({
    required this.icon,
    required this.label,
    required this.on,
    required this.accent,
    required this.ar,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool on;
  final Accent accent;
  final bool ar;
  final VoidCallback onTap;

  static const double _iconSize = 14;
  static const double _iconGap = 5;
  static const double _inset = 6;

  static TextStyle _style({required bool ar}) =>
      Typo.body(ar: ar).copyWith(fontSize: _tabLabelFontSize, fontWeight: FontWeight.w600);

  /// The width a tab named [label] needs to show it on one line.
  static double widthOf(BuildContext context, String label, {required bool ar}) =>
      _lineWidth(context, label, _style(ar: ar)) + _iconSize + _iconGap + 2 * _inset;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    return Pressable(
      onTap: onTap,
      button: true,
      selected: on,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget, minWidth: BalsmWindow.touchTarget),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: AnimatedContainer(
            duration: Motion.base,
            curve: Motion.easeOut,
            // 32 as drawn; taller when large system text needs it.
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: _inset),
            decoration: BoxDecoration(
              color: on ? AppColors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.lg - 3),
              boxShadow: on ? _tabOnShadow : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: _iconSize, color: on ? palette.accent(accent).main : palette.textTertiary),
                const SizedBox(width: _iconGap),
                Text(
                  label,
                  style: _style(ar: ar).copyWith(color: on ? palette.accent(accent).d : palette.textTertiary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Record tab — two non-PHI marketing preview rows (matches the design's mock
/// `WT_DAY_RECORDS`; never real patient data, shown before any account exists).
class _DemoRecords extends StatelessWidget {
  const _DemoRecords({required this.accent, required this.ar, required this.strings});
  final Accent accent;
  final bool ar;
  final WalkthroughStrings strings;
  @override
  Widget build(BuildContext context) {
    final rows = [
      (LucideIcons.flaskConical, strings.wt_demo_rec1_t, strings.wt_demo_rec1_d),
      (LucideIcons.fileText, strings.wt_demo_rec2_t, strings.wt_demo_rec2_d),
    ];
    return Column(
      children: [
        ...rows.indexed.map((e) {
          final (i, r) = e;
          return Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(color: AppColors.cream100, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: accent.bg, borderRadius: BorderRadius.circular(_iconTileRadius)),
                    child: Icon(r.$1, size: 15, color: ContrastPalette.of(context).accent(accent).main),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.$2,
                          style: Typo.body(ar: ar).copyWith(
                            fontSize: _demoRowFontSize,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          r.$3,
                          style: Typo.body(ar: ar).copyWith(
                            fontSize: FontSizes.eyebrow,
                            color: ContrastPalette.of(context).textHint,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

/// Check-in tab — a tiny trend sparkline (decorative, not real vitals) + the
/// four mood buttons from the real daily check-in flow's vocabulary.
class _DemoCheckin extends StatelessWidget {
  const _DemoCheckin({required this.accent, required this.mood, required this.strings, required this.onMood});
  final Accent accent;
  final int mood;
  final WalkthroughStrings strings;
  final ValueChanged<int> onMood;
  @override
  Widget build(BuildContext context) {
    final moods = [
      (LucideIcons.frown, strings.wt_demo_mood_low),
      (LucideIcons.meh, strings.wt_demo_mood_okay),
      (LucideIcons.smile, strings.wt_demo_mood_good),
      (LucideIcons.laugh, strings.wt_demo_mood_great),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 52, // <svg className="wt-demo-chart" ... height="52">
            width: double.infinity,
            child: CustomPaint(painter: _SparklinePainter(color: accent.main)),
          ),
          // 12 above and 8 between as drawn, less the buttons' touch room.
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ...moods.indexed.map((e) {
                final (i, m) = e;
                return _MoodButton(icon: m.$1, label: m.$2, on: i == mood, accent: accent, onTap: () => onMood(i));
              }),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoodButton extends StatelessWidget {
  const _MoodButton({
    required this.icon,
    required this.label,
    required this.on,
    required this.accent,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool on;
  final Accent accent;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AnimatedScale(
        // `.wt-demo-mood.on { transform: scale(1.08) }` — selected-state
        // grow, layered under Pressable's own press-scale.
        scale: on ? 1.08 : 1.0,
        duration: Motion.base,
        curve: Motion.easeOut,
        child: Pressable(
          onTap: onTap,
          scale: 0.94,
          button: true,
          selected: on,
          child: MinTapTarget(
            child: AnimatedContainer(
              duration: Motion.base,
              curve: Motion.easeOut,
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? accent.bg : AppColors.white,
                border: Border.all(
                  color: on ? ContrastPalette.of(context).accent(accent).main : AppColors.ink100,
                  width: 1.5,
                ),
              ),
              child: Icon(
                icon,
                size: 18,
                color: on ? ContrastPalette.of(context).accent(accent).main : ContrastPalette.of(context).textHint,
                semanticLabel: label,
              ),
            ),
          ),
        ),
      );
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    // Same 6-point shape as the design's `.wt-demo-chart polyline`, scaled to
    // this box's size (source viewBox 200×60).
    const pts = [
      Offset(6, 46),
      Offset(42, 36),
      Offset(78, 40),
      Offset(114, 20),
      Offset(150, 26),
      Offset(194, 10),
    ];
    final sx = size.width / 200;
    final sy = size.height / 60;
    final path = Path()..addPolygon(pts.map((p) => Offset(p.dx * sx, p.dy * sy)).toList(), false);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => old.color != color;
}

/// Nearby tab — three tappable pins over a flat map-tint background
/// (decorative positions, matches the design's mock `WT_DAY_PINS`).
class _DemoMap extends StatelessWidget {
  const _DemoMap({
    required this.accent,
    required this.pin,
    required this.ar,
    required this.strings,
    required this.onPin,
  });
  final Accent accent;
  final int pin;
  final bool ar;
  final WalkthroughStrings strings;
  final ValueChanged<int> onPin;
  @override
  Widget build(BuildContext context) {
    final pins = [
      (0.20, 0.66, strings.wt_demo_pin1),
      (0.56, 0.30, strings.wt_demo_pin2),
      (0.82, 0.62, strings.wt_demo_pin3),
    ];
    // `.wt-demo-map { height: 108px }` — fixed, unlike the panel's own
    // min-height: pin positions are percentages of this box, so it can't be
    // allowed to inherit an unbounded height from the now-flexible parent.
    return SizedBox(
      height: 108,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: ColoredBox(
          color: AppColors.cream100,
          child: LayoutBuilder(
            builder: (context, c) {
              return Stack(
                children: [
                  ...List.generate(
                    pins.length,
                    (i) => PositionedDirectional(
                      // The pin as drawn, centred in its touch target, which
                      // stays inside the map.
                      start: pins[i].$1 * c.maxWidth - BalsmWindow.touchTarget / 2,
                      top: math.max(0, pins[i].$2 * c.maxHeight - 10 - BalsmWindow.touchTarget / 2),
                      child: Pressable(
                        onTap: () => onPin(i),
                        scale: 0.9,
                        button: true,
                        selected: i == pin,
                        semanticLabel: pins[i].$3,
                        child: SizedBox.square(
                          dimension: BalsmWindow.touchTarget,
                          child: Icon(
                            LucideIcons.mapPin,
                            size: i == pin ? 20 : 16,
                            color: i == pin
                                ? ContrastPalette.of(context).accent(accent).main
                                : ContrastPalette.of(context).textHint,
                          ),
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    bottom: 8,
                    start: 8,
                    end: 8,
                    // The chosen pin says its own name.
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                          child: Text(
                            pins[pin].$3,
                            textAlign: TextAlign.center,
                            style: Typo.body(ar: ar).copyWith(
                              fontSize: FontSizes.eyebrow,
                              fontWeight: FontWeight.w600,
                              color: ContrastPalette.of(context).textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ── Chrome: skip button, dots, next/get-started CTA ────────────────────
class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        child: Pressable(
          onTap: onTap,
          // `.wt-skip { padding: 8px 8px; min-height: 40px; border-radius: pill }`,
          // raised to the 48dp touch-target floor.
          child: Container(
            constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget, minWidth: BalsmWindow.touchTarget),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(8),
            child: Text(
              label,
              style:
                  Typo.bodySm().copyWith(fontWeight: FontWeight.w600, color: ContrastPalette.of(context).textTertiary),
            ),
          ),
        ),
      );
}

class _Dots extends StatelessWidget {
  const _Dots({
    required this.total,
    required this.index,
    required this.accent,
    required this.onGo,
    required this.label,
  });
  final int total;
  final int index;
  final Accent accent;
  final ValueChanged<int> onGo;

  /// "Step 2 of 3". The dots are a picture of the position; a screen reader
  /// hears it in words, and again whenever the slide changes (live region).
  /// Next and Back move between slides, so the 7px dots are not offered as
  /// separate targets.
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        liveRegion: true,
        excludeSemantics: true,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ...List.generate(
              total,
              (i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: GestureDetector(
                  onTap: () => onGo(i),
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    // `.wt-dot { transition: width 0.3s var(--ease-out), ... }`
                    // — an explicit 300ms, not the --dur-base (200ms) token.
                    duration: Motion.transition,
                    curve: Motion.easeOut,
                    width: i == index ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == index ? accent.main : AppColors.ink200,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Back and Next/Get started, side by side.
///
/// Back sits beside Next from the second slide on, the last included: a reader
/// who skimmed past a slide can return to it. The first slide has nowhere to go
/// back to, so Back is not there. It grows in (and shrinks away) as the slide
/// changes, taking its width from Next rather than popping in and shoving the
/// layout; the Next label cross-fades into "Get started" inside the same button. Both
/// honour the system's reduce-motion setting.
class _WtActions extends StatelessWidget {
  const _WtActions({
    required this.showBack,
    required this.backLabel,
    required this.nextLabel,
    required this.ar,
    required this.onBack,
    required this.onNext,
  });

  final bool showBack;
  final String backLabel;
  final String nextLabel;
  final bool ar;
  final VoidCallback onBack;
  final VoidCallback onNext;

  static const double _gap = 12;

  /// A large [PButton]'s height: the clipped slot needs a bounded one.
  static const double _buttonHeight = 56;

  /// Back's share of the row once shown: 2 parts to Next's 3.
  static const double _backShare = 2 / 5;

  /// What a large [PButton] adds around its label: 24 a side, a 20 icon and
  /// its gap of 10.
  static const double _buttonChrome = 2 * 24 + 20 + 10;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.base;
    final back = PButton(
      backLabel,
      icon: backArrow(context),
      variant: BtnVariant.secondary,
      large: true,
      block: true,
      ar: ar,
      onTap: onBack,
    );
    // One button for the whole walkthrough: only its label cross-fades
    // to "Get started"; the fill, glow and arrow never rebuild.
    final next = PButton(
      nextLabel,
      trailingIcon: forwardArrow(context),
      animateLabel: true,
      large: true,
      block: true,
      ar: ar,
      onTap: onNext,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final backWidth = (c.maxWidth - _gap) * _backShare;
        final label = Typo.bodyFace(ar).copyWith(fontSize: FontSizes.subhead, fontWeight: FontWeight.w600);
        bool fits(String text, double width) => _lineWidth(context, text, label) + _buttonChrome <= width;
        // Side by side only while both names fit on their line: at large
        // system text (or on a narrow phone) they would break mid-word, so
        // each takes the full width, Next first.
        if (!fits(backLabel, backWidth) || !fits(nextLabel, c.maxWidth - _gap - backWidth)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _gap,
            children: [next, if (showBack) back],
          );
        }
        return TweenAnimationBuilder<double>(
          tween: Tween(end: showBack ? 1 : 0),
          duration: duration,
          curve: Motion.easeOut,
          builder: (context, t, _) => Row(
            children: [
              if (t > 0) ...[
                // Laid out at its full width and clipped as the slot grows, so
                // the label never wraps or ellipsizes mid-animation.
                ExcludeSemantics(
                  excluding: !showBack,
                  child: IgnorePointer(
                    ignoring: !showBack,
                    child: Opacity(
                      opacity: t,
                      child: ClipRect(
                        child: SizedBox(
                          width: backWidth * t,
                          height: _slotHeight(context),
                          child: OverflowBox(
                            minWidth: backWidth,
                            maxWidth: backWidth,
                            minHeight: _slotHeight(context),
                            maxHeight: _slotHeight(context),
                            alignment: AlignmentDirectional.centerStart,
                            child: back,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: _gap * t),
              ],
              Expanded(child: next),
            ],
          ),
        );
      },
    );
  }

  /// One line of the label at the reader's text size, with the button's 8 of
  /// padding above and below; never under [_buttonHeight].
  static double _slotHeight(BuildContext context) =>
      math.max(_buttonHeight, MediaQuery.textScalerOf(context).scale(FontSizes.subhead) * 1.6 + 16);
}
