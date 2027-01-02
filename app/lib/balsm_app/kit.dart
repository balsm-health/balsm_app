import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

// Moved to core (packages/core/lib/src/kit/widgets/) so feature modules can
// build with the same primitives; re-exported so app imports keep working.
export 'package:core/core.dart'
    show
        AccentScope,
        BtnSize,
        BtnVariant,
        LiveMessage,
        MinTapTarget,
        PButton,
        Pressable,
        RouteTitle,
        ScreenReader,
        SheetGrab,
        SheetPresentation,
        SheetSize,
        Typo,
        showAppSheet;

// The PSwitch thumb travel.
const _switchAnimation = Duration(milliseconds: 160);
// One turn of the Spinner.
const _spinnerTurn = Duration(milliseconds: 850);
// One sweep of the TopLoadingBar.
const _topBarSweep = Duration(milliseconds: 1150);
// The BCheck box filling.
const _checkFill = Duration(milliseconds: 130);
// The BCheck tick fading in, just ahead of the fill.
const _checkMarkFade = Duration(milliseconds: 110);

/// A dashed rounded outline (`border: 1px dashed`). Flutter has no dashed
/// border, so the stroke is walked along the rounded rect by hand.
class DashedBorder extends StatelessWidget {
  const DashedBorder({
    required this.child,
    super.key,
    this.color = AppColors.border,
    this.radius = AppRadii.md,
    this.strokeWidth = 1,
    this.dash = 5,
    this.gap = 4,
  });

  final Widget child;
  final Color color;
  final double radius;
  final double strokeWidth;
  final double dash;
  final double gap;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _DashedBorderPainter(
          color: ContrastPalette.of(context).ink(color),
          radius: radius,
          strokeWidth: strokeWidth,
          dash: dash,
          gap: gap,
        ),
        child: child,
      );
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
    required this.dash,
    required this.gap,
  });

  final Color color;
  final double radius;
  final double strokeWidth;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, math.min(d + dash, metric.length)), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.strokeWidth != strokeWidth ||
      old.dash != dash ||
      old.gap != gap;
}

/// Lucide icon shorthand.
class LIcon extends StatelessWidget {
  const LIcon(this.icon, {super.key, this.size = 20, this.color, this.stroke = 1.9});
  final IconData icon;
  final double size;
  final Color? color;
  final double stroke; // visual hint only
  @override
  Widget build(BuildContext context) =>
      Icon(icon, size: size, color: color ?? ContrastPalette.of(context).textSecondary);
}

// ── Window class (app.css `@container app (…)`) ──────────────
/// The design hangs every container query off `.app-body`, which spans the
/// whole app, so the class comes from the window — not from whatever pane a
/// widget happens to sit in. (A screen inside the rail is narrower than the
/// window, and the design still treats it by the window's class.)
BalsmWindowClass windowClassOf(BuildContext context) => BalsmWindowClass.of(MediaQuery.sizeOf(context).width);

/// `@container app (max-height: 700px)` — the "short" modifier, orthogonal to
/// the width class: a landscape phone and a 1280×600 desktop window are both
/// short, and both want their vertical chrome back.
bool isShortWindow(BuildContext context) => BalsmWindow.isShort(MediaQuery.sizeOf(context).height);

// ── Status-bar / home-indicator spacers ──────────────────────
/// Clears the status bar / dynamic island.
///
/// `.pad-top` is 64px on a phone, drops to 20 once the nav is a rail
/// (`@container app (min-width: 600px)` — "phone chrome allowances go away")
/// and to 12 in a short window. Those are the design's *allowances*, measured
/// in a browser frame that has no status bar; a real device still reports a
/// top inset that must be cleared, so away from compact the spacer is the
/// larger of the two rather than a flat number.
class PadTop extends StatelessWidget {
  const PadTop({super.key});
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final compact = windowClassOf(context) == BalsmWindowClass.compact;
    // Short wins over the width class: it is the later rule in app.css.
    final allowance = isShortWindow(context) ? 12.0 : (compact ? 24.0 : 20.0);
    // Compact keeps a 6px breath under the island; a rail-width window sits
    // tight to the inset, which is what the 20px allowance is asking for.
    final height = compact ? (top > 0 ? top + 6 : allowance) : math.max(top, allowance);
    return SizedBox(height: height.clamp(allowance, 80).toDouble());
  }
}

// ── App bar row (.appbar) ────────────────────────────────────
///
/// Pass the screen's title as [title] — it fills the free width (as an
/// `Expanded` child would) and is a [RouteTitle]: a heading that names the
/// route, where screen-reader focus lands when the screen opens. Callers that
/// still put the title in [children] wrap it in [RouteTitle] themselves.
class AppBarRow extends StatelessWidget {
  const AppBarRow({this.children = const [], super.key, this.leading, this.title});
  final Widget? leading;

  /// The screen title (a `Text`, or a title-over-subtitle `Column`), placed
  /// after [leading] and before [children].
  final Widget? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        // `@container app (max-height: 700px) { .appbar { padding-bottom: 6px } }`
        padding: EdgeInsetsDirectional.fromSTEB(20, 6, 20, isShortWindow(context) ? 6 : 12),
        child: Row(
          children: [
            if (leading case final leading?) ...[leading, const SizedBox(width: 12)],
            if (title case final title?) Expanded(child: RouteTitle(child: title)),
            ...children,
          ],
        ),
      );
}

/// 44px round icon button (.round-btn). Background darkens on press
/// (`:active { background: ink100 }`) over `--dur-base`.
class RoundBtn extends StatefulWidget {
  const RoundBtn({
    required this.icon,
    required this.semanticLabel,
    super.key,
    this.onTap,
    this.bg,
    this.fg,
    this.ghost = false,
    this.outlined = true,
    this.iconSize = 21,
    this.identifier,
  });
  final IconData icon;

  /// A stable id for tests and automation (`Semantics.identifier`).
  final String? identifier;

  /// What a screen reader announces. Required, not optional: this control is a
  /// glyph in a circle and there is nothing else for it to read. Every call
  /// site is forced to answer, which is the point.
  final String semanticLabel;
  final VoidCallback? onTap;
  final Color? bg;
  final Color? fg;
  final bool ghost;

  /// The hairline ring of the default button. A filled action (the quick-log
  /// header's Save) draws none.
  final bool outlined;
  final double iconSize;
  @override
  State<RoundBtn> createState() => _RoundBtnState();
}

class _RoundBtnState extends State<RoundBtn> {
  bool _down = false;
  void _set(bool v) {
    if (widget.onTap != null && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final rest = widget.ghost ? Colors.transparent : (widget.bg ?? AppColors.ink50);
    return Semantics(
      // A node of its own: without it the label and role merge into whatever
      // row holds the button, and the title next to it is read as part of it.
      container: true,
      identifier: widget.identifier,
      button: true,
      enabled: widget.onTap != null,
      label: widget.semanticLabel,
      // The circle stays 44 — the design's size — inside a 48 target, the
      // smallest Android's guideline accepts and roughly a fingertip. Nothing
      // painted changes; the control stops being hard to hit.
      child: MinTapTarget(
        child: GestureDetector(
          onTap: widget.onTap,
          onTapDown: (_) => _set(true),
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          child: AnimatedContainer(
            duration: Motion.base,
            curve: Motion.easeOut,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _down ? AppColors.ink100 : rest,
              shape: BoxShape.circle,
              border: widget.ghost || !widget.outlined ? null : ContrastPalette.of(context).boxBorder,
            ),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: ContrastPalette.of(context).ink(widget.fg ?? AppColors.ink700),
            ),
          ),
        ),
      ),
    );
  }
}

/// Back-navigation arrow that points the correct way for the ambient text
/// direction — left in LTR, right in RTL (Arabic). Lucide glyphs don't
/// auto-mirror, so the "back" vs "forward" direction is picked explicitly.
IconData backArrow(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl ? LucideIcons.arrowRight : LucideIcons.arrowLeft;

/// Forward/progression arrow — the mirror of [backArrow]. Points right in LTR,
/// left in RTL (Arabic), so it follows reading order in both directions.
IconData forwardArrow(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl ? LucideIcons.arrowLeft : LucideIcons.arrowRight;

/// Chevron toward the start edge (previous): left in LTR, right in RTL. The chevron twin of [backArrow].
IconData backChevron(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl ? LucideIcons.chevronRight : LucideIcons.chevronLeft;

/// Chevron toward the end edge (next): right in LTR, left in RTL. The chevron twin of [forwardArrow].
IconData forwardChevron(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl ? LucideIcons.chevronLeft : LucideIcons.chevronRight;

/// Colored initials avatar (.avatar).
class Avatar extends StatelessWidget {
  const Avatar({
    required this.initials,
    required this.color,
    super.key,
    this.size = 44,
    this.fontSize,
    this.ar = false,
    this.semanticLabel,
    this.child,
  });
  final String initials;
  final Color color;
  final double size;

  /// Initials size. The design sets this per use rather than by ratio — 16 at
  /// 44px (`.avatar`), 32 at 84px (`.profile-head .avatar`) — so the 0.36
  /// fallback only approximates. Pass it explicitly to match a spec exactly.
  final double? fontSize;
  final bool ar;

  /// What a screen reader announces for the circle (e.g. "Your account").
  /// Without one the avatar reads as its initials, or nothing when it has
  /// none — pass it wherever the avatar stands alone.
  final String? semanticLabel;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    // A device-only account can have no name, so no initials: a blank circle
    // read as broken. A person glyph says "this is someone" instead.
    final face = child ??
        (initials.trim().isEmpty
            ? Icon(LucideIcons.userRound, size: size * 0.45, color: AppColors.white)
            : Text(
                initials,
                // Decorative initials inside a fixed circle: scaled with the
                // system text they would spill out of the shape. The name is
                // the readable text beside it, and that scales.
                textScaler: TextScaler.noScaling,
                style: Typo.displayFace(ar)
                    .copyWith(fontWeight: FontWeight.w700, fontSize: fontSize ?? size * 0.36, color: AppColors.white),
              ));
    final circle = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: face,
    );
    final label = semanticLabel;
    if (label == null) return circle;
    return Semantics(image: true, label: label, excludeSemantics: true, child: circle);
  }
}

/// White rounded card (.card).
class PCard extends StatelessWidget {
  const PCard({
    required this.child,
    super.key,
    this.margin,
    this.padding,
    this.flat = false,
    this.onTap,
    this.onLongPress,
    this.border,
    this.semanticLabel,
    this.selected,
  });
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final bool flat;
  final VoidCallback? onTap;

  /// Long-press handler — how a selectable list enters selection mode.
  final VoidCallback? onLongPress;

  /// Overrides the hairline, e.g. a selected row ringed in the accent.
  final Color? border;

  /// Set either and a tappable card reads as one button: [semanticLabel] in
  /// place of its text's own, [selected] for a card in a selectable list (the
  /// accent ring alone is colour). Leave both unset when the caller already
  /// wraps the card in its own `Semantics(button: true)`.
  final String? semanticLabel;
  final bool? selected;
  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final card = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: switch (border) {
          // A caller's ring marks selection: the focus width under Increase Contrast.
          final ring? => Border.all(color: palette.ink(ring), width: palette.outline(1.5, focused: true)),
          null => palette.boxBorder,
        },
        boxShadow: flat ? null : AppShadows.sm,
      ),
      child: child,
    );
    if (onTap == null && onLongPress == null) return card;
    // Gentle press feedback on tappable cards.
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      scale: 0.99,
      button: semanticLabel != null || selected != null,
      semanticLabel: semanticLabel,
      selected: selected,
      child: card,
    );
  }
}

/// Clinical status variants — DS `.b-badge--*`. [violet] is the DS
/// `--controlled` flag (Schedule II/III); [brand] is solid accent with no dot.
enum PillKind { success, info, warn, danger, violet, expiring, emerald, neutral, brand, outline }

/// Status pill (.b-badge) with leading dot.
class Pill extends StatelessWidget {
  const Pill(
    this.label, {
    super.key,
    this.kind = PillKind.neutral,
    this.dot = true,
    this.ar = false,
    this.padding,
    this.small = false,
    this.icon,
  });
  final String label;
  final PillKind kind;
  final bool dot;
  final bool ar;
  final EdgeInsetsGeometry? padding;

  /// `.b-badge--sm` — tighter padding and 11px text for dense rows.
  final bool small;

  /// Optional glyph before the label, in place of the state dot — the DS
  /// badge takes either, never both.
  final IconData? icon;

  ({Color bg, Color fg, Color dot, Color? border}) get _c => switch (kind) {
        PillKind.success => (
            bg: AppColors.hueMint50,
            fg: AppColors.onSuccessBackground,
            dot: AppColors.hueMint,
            border: null
          ),
        PillKind.info => (
            bg: AppColors.hueBlue50,
            fg: AppColors.onInfoBackground,
            dot: AppColors.hueBlue,
            border: null
          ),
        PillKind.warn => (
            bg: AppColors.warningBackground,
            fg: AppColors.onWarningBackground,
            dot: AppColors.warning,
            border: null
          ),
        PillKind.danger => (
            bg: AppColors.dangerBackground,
            fg: AppColors.onDangerBackground,
            dot: AppColors.danger,
            border: null
          ),
        PillKind.violet => (
            bg: AppColors.hueViolet50,
            fg: AppColors.onControlledBackground,
            dot: AppColors.hueViolet,
            border: null
          ),
        PillKind.expiring => (
            bg: AppColors.expiringBackground,
            fg: AppColors.onExpiringBackground,
            dot: AppColors.expiring,
            border: null
          ),
        PillKind.emerald => (
            bg: AppColors.hueEmerald50,
            fg: AppColors.hueEmeraldInk,
            dot: AppColors.hueEmerald,
            border: null
          ),
        PillKind.neutral => (bg: AppColors.ink100, fg: AppColors.ink700, dot: AppColors.ink500, border: null),
        PillKind.brand => (bg: AppColors.hueBlue, fg: AppColors.white, dot: AppColors.white, border: null),
        PillKind.outline => (
            bg: AppColors.surface,
            fg: AppColors.ink700,
            dot: AppColors.ink500,
            border: AppColors.border
          ),
      };

  @override
  Widget build(BuildContext context) {
    final c = _c;
    // The DS defines no dot for `--brand`; it reads as a solid tag, not a
    // state. An icon replaces the dot rather than joining it.
    final showDot = dot && icon == null && kind != PillKind.brand;
    final palette = ContrastPalette.of(context);
    final fg = palette.ink(c.fg);
    return Container(
      padding: padding ??
          (small
              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 2)
              : const EdgeInsets.symmetric(horizontal: 11, vertical: 4)),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: switch (c.border) {
          final border? => Border.all(color: palette.ink(border), width: palette.borderWidth),
          _ => null,
        },
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(width: 7, height: 7, decoration: BoxDecoration(color: c.dot, shape: BoxShape.circle)),
            SizedBox(width: small ? 4 : 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: small ? 11 : 12, color: fg),
            SizedBox(width: small ? 4 : 5),
          ],
          // See PButton: a status label that cannot shrink overflows its parent
          // rather than the pill simply getting narrower.
          Flexible(
            child: Text(
              label,
              // At large text a status wraps rather than being cut to "On th…".
              overflow: BalsmWindow.isLargeText(context) ? null : TextOverflow.ellipsis,
              style: Typo.bodyFace(ar).copyWith(
                fontSize: small ? FontSizes.eyebrow : FontSizes.meta,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Filter chip (`.b-chip`). Active fills the session accent; inactive is an
/// outlined pill. At least one chip in a set should stay on — the caller
/// enforces that.
class BChip extends StatelessWidget {
  const BChip(
    this.label, {
    required this.active,
    required this.onTap,
    required this.accent,
    super.key,
    this.ar = false,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color accent;
  final bool ar;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    // Selected is spoken, not only filled in (the tick is drawn, not read).
    return Pressable(
      onTap: onTap,
      button: true,
      selected: active,
      // The 36-tall pill sits in a 48 target.
      // Not MinTapTarget: without size factors it would take a Wrap's whole row.
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: BalsmWindow.touchTarget, minHeight: BalsmWindow.touchTarget),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: AnimatedContainer(
            duration: Motion.fast,
            curve: Motion.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: active ? palette.ink(accent) : AppColors.white,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(
                color: active ? palette.ink(accent) : palette.border,
                width: palette.outline(1.5, focused: active),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (active) ...[
                  const Icon(LucideIcons.check, size: 14, color: AppColors.white),
                  const SizedBox(width: 6),
                ],
                // See PButton: filter chips sit in constrained rows and clusters.
                Flexible(
                  child: Text(
                    label,
                    // At large text a choice wraps rather than being cut short.
                    overflow: BalsmWindow.isLargeText(context) ? null : TextOverflow.ellipsis,
                    style: Typo.bodyFace(ar).copyWith(
                      fontSize: FontSizes.bodySm,
                      fontWeight: FontWeight.w600,
                      color: active ? AppColors.white : palette.textSecondary,
                    ),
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

/// Section header row (.row-head): bold title + optional trailing action.
class RowHead extends StatelessWidget {
  const RowHead(this.title, {super.key, this.action, this.onAction, this.ar = false, this.margin})
      : leadingIcon = null,
        fontSize = FontSizes.subhead;
  const RowHead.icon(this.title, {required IconData icon, super.key, this.ar = false})
      : action = null,
        onAction = null,
        leadingIcon = icon,
        fontSize = FontSizes.body,
        margin = const EdgeInsetsDirectional.fromSTEB(20, 18, 20, 10);
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final bool ar;
  final EdgeInsetsGeometry? margin;
  final IconData? leadingIcon;
  final double fontSize;
  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    // The title is a heading — unless the caller already wrapped the whole
    // row in `Semantics(header: true)`: two header flags do not merge, and the
    // pair read as an empty heading plus the real one.
    final wrapped = context.findAncestorWidgetOfExactType<Semantics>()?.properties.header ?? false;
    final titleText = Text(
      title,
      style: Typo.adapt(
        context,
        Typo.displayFace(ar).copyWith(fontWeight: FontWeight.w700, fontSize: fontSize, color: AppColors.textPrimary),
      ),
    );
    return Padding(
      padding: margin ?? const EdgeInsetsDirectional.fromSTEB(20, 24, 20, 12),
      child: Row(
        // `.row-head { align-items: baseline }` — the 13px action sits on the
        // same baseline as the 18px title. The icon variant has no text to
        // align against, so it centers instead.
        crossAxisAlignment: leadingIcon == null ? CrossAxisAlignment.baseline : CrossAxisAlignment.center,
        textBaseline: TextBaseline.alphabetic,
        children: [
          if (leadingIcon != null) ...[
            Icon(leadingIcon, size: 18, color: palette.textTertiary),
            const SizedBox(width: 8),
          ],
          Expanded(
            // A section title: a heading a screen reader can jump between.
            child: wrapped ? titleText : Semantics(header: true, child: titleText),
          ),
          if (action case final action?)
            // Its own node, so it is not folded into the heading.
            Semantics(
              container: true,
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onAction,
                child: Text(
                  action,
                  style: Typo.bodyFace(ar).copyWith(
                    fontSize: FontSizes.bodySm,
                    fontWeight: FontWeight.w600,
                    // The darker shade: 13px text in the bright accent is
                    // 3.7:1 on white, under 4.5:1.
                    color: AccentScope.of(context).d,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Circular progress ring (streak / adherence).
class RingProgress extends StatelessWidget {
  const RingProgress({
    required this.progress,
    required this.color,
    super.key,
    this.label,
    this.size = 56,
    this.labelStyle,
  });
  final double progress; // 0..1
  final Color color;
  final String? label;
  final double size;
  final TextStyle? labelStyle;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Animate the arc sweep from 0 → progress (`.b-progress-ring__fill`
          // stroke-dashoffset transition over --dur-slow ease-out).
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
            duration: reduce ? Duration.zero : Motion.slow,
            curve: Motion.easeOut,
            builder: (_, v, __) => CustomPaint(size: Size(size, size), painter: _RingPainter(v, color)),
          ),
          if (label case final label?)
            // `.ring .rtxt` — display family, weight 800, 16px. (The DS's own
            // `.b-progress-ring__center` is mono; the app's streak ring is not.)
            Text(
              label,
              style: Typo.adapt(
                context,
                labelStyle ??
                    Typo.displayFace(false)
                        .copyWith(fontWeight: FontWeight.w800, fontSize: FontSizes.body, color: AppColors.textPrimary),
              ),
            ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.color);
  final double progress;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final c = size.center(Offset.zero);
    final r = (size.width - stroke) / 2;
    final track = Paint()
      ..color = AppColors.ink100
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawCircle(c, r, track)
      ..drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}

/// Small leading icon square used in shortcut/list rows.
class IconSquare extends StatelessWidget {
  const IconSquare(
    this.icon, {
    required this.bg,
    required this.fg,
    super.key,
    this.size = 38,
    this.iconSize = 19,
    this.radius = AppRadii.md,
  });
  final IconData icon;
  final Color bg;
  final Color fg;
  final double size;
  final double iconSize;
  final double radius;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
        child: Icon(icon, size: iconSize, color: fg),
      );
}

/// Pill toggle switch.
///
/// With [semanticLabel] (the setting's name) it announces itself as a switch
/// with its on/off state. Without one it adds nothing, for callers that wrap
/// it in their own `Semantics(toggled: …)` — two `toggled` nodes would split.
/// The 28-tall pill sits in a 48 target.
class PSwitch extends StatelessWidget {
  const PSwitch({required this.on, required this.accent, required this.onTap, super.key, this.semanticLabel});
  final bool on;
  final Color accent;
  final VoidCallback onTap;
  final String? semanticLabel;
  @override
  Widget build(BuildContext context) => Semantics(
        toggled: semanticLabel == null ? null : on,
        label: semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: MinTapTarget(
            child: AnimatedContainer(
              duration: _switchAnimation,
              width: 46,
              height: 28,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: ContrastPalette.of(context).ink(on ? accent : AppColors.ink300),
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              alignment: on ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Container(
                width: 22,
                height: 22,
                decoration:
                    const BoxDecoration(color: AppColors.white, shape: BoxShape.circle, boxShadow: AppShadows.xs),
              ),
            ),
          ),
        ),
      );
}

/// Directional chevron (flips in RTL).
class Chevron extends StatelessWidget {
  const Chevron({super.key, this.rtl = false, this.size = 18, this.color});
  final bool rtl;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      Icon(forwardChevron(context), size: size, color: color ?? ContrastPalette.of(context).textHint);
}

// ════════════════════════════════════════════════════════════════
//  Motion primitives — ported from app.css / ds-loaders.css.
//  Every one honors MediaQuery.disableAnimations (prefers-reduced-motion).
// ════════════════════════════════════════════════════════════════

/// Tap row that flashes a background tint while held (`.list-row:active`,
/// `.history-row:active` → `background: ink50`) over `--dur-base`. Use for
/// list/history rows that change background rather than scale on press.
class PressHighlight extends StatefulWidget {
  const PressHighlight({
    required this.child,
    super.key,
    this.onTap,
    this.radius = 0,
    this.color,
    this.border,
    this.behavior = HitTestBehavior.opaque,
    this.button = false,
    this.semanticLabel,
    this.selected,
    this.checked,
    this.excludeSemantics = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;

  /// Outline kept through the press, for tiles that read as cards.
  final BoxBorder? border;
  final HitTestBehavior behavior;

  /// Set [button] and the row reads as one button node whose label is its
  /// text. Pass [semanticLabel] (with [excludeSemantics]) when that text says
  /// less than the action or reads in the wrong order, and [selected] /
  /// [checked] for state that is only drawn. Opt-in, as on [Pressable]: leave
  /// them unset when the caller already wraps the row in its own `Semantics`.
  final bool button;
  final String? semanticLabel;
  final bool? selected;
  final bool? checked;
  final bool excludeSemantics;
  @override
  State<PressHighlight> createState() => _PressHighlightState();
}

class _PressHighlightState extends State<PressHighlight> {
  bool _down = false;
  void _set(bool v) {
    if (widget.onTap != null && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final annotated = widget.button ||
        widget.semanticLabel != null ||
        widget.selected != null ||
        widget.checked != null ||
        widget.excludeSemantics;
    final row = GestureDetector(
      behavior: widget.behavior,
      onTap: widget.onTap,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      child: AnimatedContainer(
        duration: reduce ? Duration.zero : Motion.base,
        curve: Motion.easeOut,
        decoration: BoxDecoration(
          color: _down ? (widget.color ?? AppColors.ink50) : Colors.transparent,
          border: widget.border,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
        child: widget.child,
      ),
    );
    if (!annotated) return row;
    return Semantics(
      // One node per row: the row's texts merge into it rather than being
      // read as loose fragments after an unlabeled tap target.
      container: true,
      button: widget.button && widget.onTap != null,
      selected: widget.selected,
      checked: widget.checked,
      label: widget.semanticLabel,
      excludeSemantics: widget.excludeSemantics,
      onTap: widget.excludeSemantics ? widget.onTap : null,
      child: row,
    );
  }
}

/// Entrance motion — `.fade-in` (`@keyframes fadeIn`): rises 7px → 0 over
/// `--dur-slow`. Transform-only (content is never hidden if throttled), with
/// an optional [delay] for staggering list/grid items (~40ms each).
class RiseIn extends StatefulWidget {
  const RiseIn({required this.child, super.key, this.delay = Duration.zero, this.dy = 7});
  final Widget child;
  final Duration delay;
  final double dy;
  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.slow);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Motion.easeOut);

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, widget.dy * (1 - _a.value)),
        child: Opacity(opacity: _a.value, child: child),
      ),
      child: widget.child,
    );
  }
}

/// Linear progress bar (`.b-progress__track` + `__fill`): 8px pill track
/// (`--balsm-ink-100`), fill whose width animates over `--dur-slow` ease-out.
/// [value] is 0..1. Set [indeterminate] for the unknown-duration loader — a
/// 42%-wide segment slides through the track (`b-prog-slide 1.5s ease-in-out`).
class LinearProgress extends StatefulWidget {
  const LinearProgress({
    super.key,
    this.value = 0,
    this.indeterminate = false,
    this.color,
    this.height = 7,
    this.track,
  });
  final double value;
  final bool indeterminate;
  final Color? color;
  final double height;
  final Color? track;
  @override
  State<LinearProgress> createState() => _LinearProgressState();
}

class _LinearProgressState extends State<LinearProgress> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (widget.indeterminate && !reduce) {
      _c ??= AnimationController(vsync: this, duration: Motion.loop)..repeat();
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final fill = widget.color ?? AccentScope.of(context).main;
    final pill = BorderRadius.circular(AppRadii.pill);

    Widget fillWidget;
    if (widget.indeterminate && _c != null) {
      // 42%-wide segment travels off-left → off-right over the first 60% of the
      // cycle, then holds (matches the `b-prog-slide` keyframe hold).
      fillWidget = AnimatedBuilder(
        animation: _c!,
        builder: (_, __) => LayoutBuilder(
          builder: (_, c) {
            final w = c.maxWidth;
            final e = Motion.easeInOut.transform((_c!.value / 0.6).clamp(0.0, 1.0));
            return Stack(
              children: [
                PositionedDirectional(
                  start: (-0.42 + 1.42 * e) * w,
                  top: 0,
                  bottom: 0,
                  width: 0.42 * w,
                  child: DecoratedBox(decoration: BoxDecoration(color: fill, borderRadius: pill)),
                ),
              ],
            );
          },
        ),
      );
    } else {
      fillWidget = Align(
        alignment: AlignmentDirectional.centerStart,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: widget.value.clamp(0.0, 1.0)),
          duration: reduce ? Duration.zero : Motion.slow,
          curve: Motion.easeOut,
          builder: (_, v, __) => FractionallySizedBox(
            widthFactor: widget.indeterminate ? 1 : v, // reduced-motion indeterminate = full bar
            child: DecoratedBox(decoration: BoxDecoration(color: fill, borderRadius: pill)),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: pill,
      child: Container(
        height: widget.height,
        color: widget.track ?? AppColors.ink100,
        child: fillWidget,
      ),
    );
  }
}

/// Shimmering skeleton placeholder (`.b-skeleton` — `b-shimmer 1.5s
/// ease-in-out infinite`). Sized by the caller.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, this.width, this.height = 12, this.radius = AppRadii.xs, this.circle = false});
  final double? width;
  final double height;
  final double radius;
  final bool circle;
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.loop)..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final shape = BoxDecoration(
      borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
      shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
    );
    if (reduce) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: shape.copyWith(color: AppColors.ink200),
      );
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        // 280% background swept by b-shimmer 180% → -180% on an ease-in-out clock.
        final e = Motion.easeInOut.transform(_c.value);
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: shape.copyWith(
            gradient: LinearGradient(
              begin: Alignment(-1 - 2 * (1 - e), 0),
              end: Alignment(1 + 2 * e, 0),
              colors: const [AppColors.ink200, AppColors.ink100, AppColors.ink200],
              stops: const [0.25, 0.37, 0.63],
            ),
          ),
        );
      },
    );
  }
}

/// Ring spinner (`.b-ring-spinner`): a single-hue conic comet — a transparent
/// tail sweeping to a solid head — rotating at `b-spin 0.85s linear infinite`.
/// The inline workhorse loader. Pass [color] for the hue variants (accent /
/// success / violet / ink map to a brand hue/ink color). Keeps spinning under
/// reduced motion — a loading indicator that freezes reads as hung.
class Spinner extends StatefulWidget {
  const Spinner({super.key, this.size = 28, this.color, this.stroke = 3});
  final double size;
  final Color? color;
  final double stroke;
  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: _spinnerTurn)..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? AccentScope.of(context).main;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Transform.rotate(
            angle: _c.value * 2 * math.pi,
            child: CustomPaint(painter: _RingSpinnerPainter(color, widget.stroke)),
          ),
        ),
      ),
    );
  }
}

class _RingSpinnerPainter extends CustomPainter {
  _RingSpinnerPainter(this.color, this.stroke);
  final Color color;
  final double stroke;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = (size.shortestSide - stroke) / 2;
    // conic-gradient(from 90deg, transparent, color) — transparent tail → solid
    // head. Flutter's SweepGradient starts at +x (= CSS `from 90deg`), so the
    // seam sits at the 3-o'clock position; rotation makes its origin moot.
    final shader = SweepGradient(
      colors: [color.withValues(alpha: 0), color],
      stops: const [0, 1],
    ).createShader(Offset.zero & size);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingSpinnerPainter old) => old.color != color || old.stroke != stroke;
}

/// Full-surface loading overlay (`.b-overlay`): fades in over `--dur-base`,
/// centers a [Spinner] + optional message above a cream/scrim backdrop.
class LoadingOverlay extends StatelessWidget {
  const LoadingOverlay({super.key, this.message, this.scrim = false, this.ar = false});
  final String? message;
  final bool scrim;
  final bool ar;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final inner = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Spinner(color: scrim ? AppColors.white : AccentScope.of(context).main),
        if (message case final message?) ...[
          const SizedBox(height: 18),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Typo.adapt(
              context,
              Typo.subhead(ar: ar)
                  .copyWith(color: scrim ? AppColors.white : AppColors.textPrimary, fontSize: FontSizes.subheadSm),
            ),
          ),
        ],
      ],
    );
    final body = Container(
      color: scrim ? AppColors.scrimHeavy : AppColors.cream50,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: inner,
    );
    if (reduce) return body;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.base,
      curve: Motion.easeOut,
      builder: (_, v, child) => Opacity(opacity: v, child: child),
      child: body,
    );
  }
}

/// Top navigation loading bar (`.b-toploader--indeterminate`): a glowing accent
/// segment slides left→right while [loading], fading out when it clears.
/// Sits flush to the top of the screen surface (shown on tab change).
class TopLoadingBar extends StatefulWidget {
  const TopLoadingBar({required this.loading, super.key, this.color, this.height = 3});
  final bool loading;
  final Color? color;
  final double height;
  @override
  State<TopLoadingBar> createState() => _TopLoadingBarState();
}

class _TopLoadingBarState extends State<TopLoadingBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: _topBarSweep)..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final color = widget.color ?? AccentScope.of(context).main;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: widget.loading ? 1 : 0,
        duration: Motion.slow,
        curve: Motion.easeOut,
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: (widget.loading && !reduce)
              ? LayoutBuilder(
                  builder: (_, c) {
                    final barW = c.maxWidth * 0.32;
                    return AnimatedBuilder(
                      animation: _c,
                      builder: (_, __) => Stack(
                        children: [
                          PositionedDirectional(
                            start: (-0.34 + 1.34 * _c.value) * c.maxWidth,
                            top: 0,
                            bottom: 0,
                            width: barW,
                            child: Container(
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius:
                                    const BorderRadiusDirectional.horizontal(end: Radius.circular(AppRadii.pill)),
                                boxShadow: [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 8)],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                )
              : null,
        ),
      ),
    );
  }
}

/// `.b-check` — the design system's checkbox / radio.
///
/// Box is 18×18 (radius 5, or a circle for [radio]) with a 1.5px `ink300`
/// outline; checked fills with `--balsm-primary`, which app.jsx rebinds to the
/// accent hue ("so DS components follow it"), so pass the session [accent].
class BCheck extends StatelessWidget {
  const BCheck({
    required this.label,
    required this.checked,
    required this.onTap,
    required this.accent,
    super.key,
    this.icon,
    this.radio = false,
    this.ar = false,
  });
  final String label;
  final bool checked;
  final VoidCallback onTap;
  final Accent accent;

  /// Optional glyph shown before the label (15px, per `SymptomPicker`).
  final IconData? icon;
  final bool radio;
  final bool ar;

  // One node: the label, and checked / unchecked in words — the filled box
  // is only drawn. Radios also say they are one of a group. The 18px box keeps
  // its look; the row is at least 48 tall so it is not a 20px target.
  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        checked: checked,
        inMutuallyExclusiveGroup: radio,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 1),
                    child: AnimatedContainer(
                      duration: _checkFill,
                      curve: Motion.easeOut,
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: checked ? ContrastPalette.of(context).accent(accent).main : AppColors.white,
                        shape: radio ? BoxShape.circle : BoxShape.rectangle,
                        borderRadius: radio ? null : BorderRadius.circular(AppRadii.checkbox),
                        border: Border.all(
                          color: checked
                              ? ContrastPalette.of(context).accent(accent).main
                              : ContrastPalette.of(context).borderStrong,
                          width: ContrastPalette.of(context).outline(1.5),
                        ),
                      ),
                      child: radio
                          ? AnimatedScale(
                              scale: checked ? 1 : 0,
                              duration: _checkFill,
                              curve: Motion.easeOut,
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(color: AppColors.white, shape: BoxShape.circle),
                              ),
                            )
                          : AnimatedOpacity(
                              opacity: checked ? 1 : 0,
                              duration: _checkMarkFade,
                              child: const Icon(LucideIcons.check, size: 12, color: AppColors.white),
                            ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  if (icon != null) ...[
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 2),
                      child: Icon(icon, size: 15, color: AppColors.textPrimary),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      // Arabic at 14 is a thin face next to the 15pt stroke icon: w500
                      // keeps a short label ("البراز") as solid as the icon beside it.
                      style: Typo.body(ar: ar).copyWith(
                        fontSize: FontSizes.description,
                        height: 1.45,
                        fontWeight: ar ? FontWeight.w500 : null,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Bottom padding for a sheet's scrolling body.
///
/// The design's sheet footers clear the home indicator explicitly
/// (`calc(env(safe-area-inset-bottom, 0px) + 24px)` in app.css); a flat pad
/// leaves the last control — usually the primary CTA — sitting under the
/// indicator, where iOS eats the touch. [base] keeps each sheet's own spacing
/// (the design's `.flow-foot` is 38px) and the inset is added on top.
/// `viewInsets` lifts the body clear of the keyboard when one is open.
double sheetBottomInset(BuildContext context, {double base = 38}) {
  // Aspect-scoped reads: a sheet that took the whole MediaQueryData rebuilt on
  // every rotation, brightness and text-scale change too.
  final keyboard = MediaQuery.viewInsetsOf(context).bottom;
  if (SheetPresentation.isDialog(context)) {
    // A centred dialog has nothing over the home indicator, so the safe-area
    // term would only add dead space. The design drops the phone allowance
    // with it: `.flow-foot { padding-bottom: 20px }` at medium and up.
    return keyboard + math.min(base, 20);
  }
  return keyboard + MediaQuery.paddingOf(context).bottom + base;
}
