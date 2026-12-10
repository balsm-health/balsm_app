import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/semantics.dart' show CustomSemanticsAction, SemanticsService;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../tokens.dart';

// The 24pt select check of delete mode.
const _checkRadius = 7.0;

/// The shared delete pattern — port of the Claude Design `delete-kit.jsx`:
/// a row swipes toward the start edge to reveal Delete, its `⋮` opens a
/// one-item menu, Select ticks several rows, every path asks in a dialog, and
/// a short notice confirms. Used by the day's readings, medications and
/// prescriptions.
///
/// Mix into the screen's [State]; [K] identifies what a tick selects. Wrap
/// the screen body in a [Stack] and add [deleteKitOverlays] last.
mixin DeleteKit<W extends StatefulWidget, K> on State<W> {
  static const _toastFor = Duration(milliseconds: 2500);

  /// The row swiped open. Rows key it themselves, so two rows for the same
  /// item (a medication's morning and evening dose) open one at a time.
  Object? swipeOpen;
  bool selecting = false;
  final Set<K> selected = {};
  String? _toast;
  Timer? _toastTimer;

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  void startSelect([K? first]) => setState(() {
        swipeOpen = null;
        selecting = true;
        selected
          ..clear()
          ..addAll([if (first != null) first]);
      });

  void endSelect() => setState(() {
        selecting = false;
        selected.clear();
      });

  void toggleSelected(K k) => setState(() => selected.contains(k) ? selected.remove(k) : selected.add(k));

  /// Asks with [title] and [body]. On Delete, closes any swipe and Select,
  /// runs [onConfirmed], then shows "[done] deleted". False on Cancel.
  Future<bool> confirmDelete({
    required String title,
    required String body,
    required String done,
    required FutureOr<void> Function() onConfirmed,
  }) async {
    final ok = await showDialog<bool>(
      routeSettings: const RouteSettings(name: 'delete_confirm'),
      context: context,
      barrierColor: AppColors.scrim,
      builder: (_) => ConfirmDeleteDialog(title: title, body: body),
    );
    if (!mounted) return false;
    if (ok != true) {
      setState(() => swipeOpen = null);
      return false;
    }
    setState(() {
      swipeOpen = null;
      selecting = false;
      selected.clear();
    });
    await onConfirmed();
    if (mounted) showDeleted(done);
    return true;
  }

  /// Shows "[what] deleted" for a moment — also for a delete confirmed on
  /// another screen, such as an item's detail page.
  void showDeleted(String what) {
    _toastTimer?.cancel();
    setState(() => _toast = AppScope.of(context).strings.common.del_done(what));
    _toastTimer = Timer(_toastFor, () {
      if (mounted) setState(() => _toast = null);
    });
  }

  /// The `⋮` popover under [button], aligned to its end edge, with one
  /// Delete item ([label] overrides its text). True when Delete was picked.
  Future<bool> openDeleteMenu(BuildContext button, {String? label}) async =>
      await openRowMenu(button, deleteLabel: label) == RowMenuAction.delete;

  /// The `⋮` popover: Edit first when [editLabel] is given, then Delete
  /// ([deleteLabel] overrides its text). Null when dismissed.
  Future<RowMenuAction?> openRowMenu(BuildContext button, {String? deleteLabel, String? editLabel}) async {
    setState(() => swipeOpen = null);
    final s = AppScope.of(context);
    final box = button.findRenderObject()! as RenderBox;
    final overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    final x = s.rtl ? rect.left : rect.right;
    final picked = await showMenu<RowMenuAction>(
      context: context,
      position: RelativeRect.fromLTRB(x, rect.bottom + 4, overlay.size.width - x, overlay.size.height - rect.bottom),
      color: AppColors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: AppColors.shadow,
      menuPadding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(minWidth: 184),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        side: const BorderSide(color: AppColors.ink100),
      ),
      popUpAnimationStyle: const AnimationStyle(duration: Motion.fast, curve: Motion.easeOut),
      items: [
        if (editLabel != null)
          PopupMenuItem<RowMenuAction>(
            value: RowMenuAction.edit,
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Icon(LucideIcons.pencil, size: 18, color: AppColors.textPrimary),
                const SizedBox(width: 10),
                Text(
                  editLabel,
                  style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
              ],
            ),
          ),
        PopupMenuItem<RowMenuAction>(
          value: RowMenuAction.delete,
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              const Icon(LucideIcons.trash2, size: 18, color: AppColors.danger),
              const SizedBox(width: 10),
              Text(
                deleteLabel ?? s.strings.common.del,
                style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.danger),
              ),
            ],
          ),
        ),
      ],
    );
    return picked;
  }

  /// A swipeable row for [item]. [rowKey] tells rows apart when one item has
  /// several (defaults to [item]).
  Widget kitSwipe({
    required K item,
    required String label,
    required VoidCallback onDelete,
    required Widget child,
    Object? rowKey,
    double radius = 0,
  }) {
    final key = rowKey ?? item;
    return SwipeRow(
      open: swipeOpen == key,
      radius: radius,
      deleteLabel: AppScope.of(context).strings.common.del,
      selecting: selecting,
      selected: selected.contains(item),
      label: label,
      onOpen: () => setState(() => swipeOpen = key),
      onClose: () => setState(() => swipeOpen = swipeOpen == key ? null : swipeOpen),
      onDelete: onDelete,
      onLongPress: () => startSelect(item),
      onToggle: () => toggleSelected(item),
      child: child,
    );
  }

  /// The tick box leading a row while selecting; nothing otherwise.
  Widget kitCheck(K item) => selecting
      ? Padding(
          padding: const EdgeInsetsDirectional.only(end: 10),
          child: SelectCheck(on: selected.contains(item)),
        )
      : const SizedBox.shrink();

  /// The row's `⋮`, hidden while selecting. [onDelete] runs when its menu's
  /// Delete is picked; with [onEdit], the menu offers Edit above it.
  Widget kitMore({required String label, required VoidCallback onDelete, String? menuLabel, VoidCallback? onEdit}) =>
      selecting
          ? const SizedBox(width: 8)
          : RowMoreButton(
              label: label,
              onTap: (button) async {
                final picked = await openRowMenu(
                  button,
                  deleteLabel: menuLabel,
                  editLabel: onEdit == null ? null : AppScope.of(context).strings.common.a11y_edit,
                );
                if (picked == RowMenuAction.delete) onDelete();
                if (picked == RowMenuAction.edit) onEdit?.call();
              },
            );

  /// Design `selectButton`: a round list-checks button that starts Select.
  Widget kitSelectButton() => RoundBtn(
        icon: LucideIcons.listChecks,
        semanticLabel: AppScope.of(context).strings.common.del_select,
        iconSize: 19,
        onTap: startSelect,
      );

  /// Design `selectAppbar`: close, "N selected", Select all / Clear all.
  Widget kitSelectAppBar(Iterable<K> all, {String? title}) {
    final s = AppScope.of(context);
    final c = s.strings.common;
    final allOn = all.isNotEmpty && all.every(selected.contains);
    return AppBarRow(
      children: [
        RoundBtn(icon: LucideIcons.x, semanticLabel: c.del_select_done, onTap: endSelect),
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              selected.isEmpty ? (title ?? c.del_select_items) : c.del_selected(selected.length),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Typo.heading(ar: s.rtl),
            ),
          ),
        ),
        PButton(
          allOn ? c.del_clear_all : c.del_select_all,
          variant: BtnVariant.ghost,
          size: BtnSize.sm,
          ar: s.rtl,
          onTap: () => setState(() {
            if (allOn) {
              selected.clear();
            } else {
              selected.addAll(all);
            }
          }),
        ),
      ],
    );
  }

  /// Room to leave under a list so the bar and the notice never cover its
  /// last row.
  double get kitBottomRoom => selecting ? 104 : 28;

  /// The selection bar and the "deleted" notice, for the end of the screen's
  /// [Stack]. [count] names n ticked items ("2 medications").
  List<Widget> deleteKitOverlays({required String Function(int n) count, required VoidCallback onDeleteSelected}) {
    final s = AppScope.of(context);
    final c = s.strings.common;
    final toast = _toast;
    return [
      if (selecting)
        PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: SelectionBar(
            label: selected.isEmpty ? c.del : c.del_n(count(selected.length)),
            onDelete: selected.isEmpty ? null : onDeleteSelected,
          ),
        ),
      if (toast != null)
        PositionedDirectional(
          start: 16,
          end: 16,
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
          child: DoneToast(text: toast),
        ),
    ];
  }
}

/// Design `SwipeRow`: dragging toward the start edge reveals Delete; a swipe
/// past half the width asks to delete at once. Long-press starts Select; while
/// selecting, a tap toggles the row instead.
class SwipeRow extends StatefulWidget {
  const SwipeRow({
    required this.open,
    required this.radius,
    required this.deleteLabel,
    required this.selecting,
    required this.selected,
    required this.label,
    required this.onOpen,
    required this.onClose,
    required this.onDelete,
    required this.onLongPress,
    required this.onToggle,
    required this.child,
    super.key,
  });
  final bool open;
  final double radius;
  final String deleteLabel;
  final bool selecting;
  final bool selected;
  final String label;
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final VoidCallback onDelete;
  final VoidCallback onLongPress;
  final VoidCallback onToggle;
  final Widget child;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> {
  static const _reveal = 88.0;

  /// Signed offset while a finger is down; null when the row rests.
  double? _drag;
  double _base = 0;
  double _dx = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // The row slides toward the start edge: left in English, right in Arabic.
    final dir = Directionality.of(context) == TextDirection.rtl ? 1.0 : -1.0;
    final rest = widget.open ? dir * _reveal : 0.0;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final content = TweenAnimationBuilder<double>(
          tween: Tween(end: _drag ?? rest),
          duration: _drag != null ? Duration.zero : const Duration(milliseconds: 200),
          curve: Motion.easeOut,
          builder: (context, offset, child) {
            final amt = math.max<double>(0, offset * dir);
            return Stack(
              children: [
                if (amt > 0)
                  PositionedDirectional(
                    top: 0,
                    bottom: 0,
                    end: 0,
                    width: math.max(_reveal, amt),
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        onTap: widget.onDelete,
                        child: Container(
                          color: AppColors.danger,
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.trash2, size: 20, color: AppColors.white),
                              const SizedBox(height: 4),
                              Text(
                                widget.deleteLabel,
                                style: Typo.meta(ar: s.rtl).copyWith(
                                  fontSize: FontSizes.meta,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                // While open or selecting, the row's own taps (open a dose, a
                // prescription) wait; the revealed Delete stays live.
                Transform.translate(
                  offset: Offset(offset, 0),
                  child: widget.open || widget.selecting ? AbsorbPointer(child: child) : child,
                ),
              ],
            );
          },
          child: widget.child,
        );
        final row = widget.selecting
            ? Semantics(
                container: true,
                checked: widget.selected,
                label: widget.label,
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onToggle, child: content),
              )
            // A swipe is out of reach of a screen reader, so Delete is also a
            // custom action on the row (TalkBack / VoiceOver actions menu).
            : Semantics(
                customSemanticsActions: {CustomSemanticsAction(label: widget.deleteLabel): widget.onDelete},
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.open ? widget.onClose : null,
                  onLongPress: widget.onLongPress,
                  onHorizontalDragStart: (_) {
                    _base = rest;
                    _dx = 0;
                    setState(() => _drag = rest);
                  },
                  onHorizontalDragUpdate: (e) {
                    _dx += e.delta.dx;
                    setState(() => _drag = ((_base + _dx) * dir).clamp(0.0, w) * dir);
                  },
                  onHorizontalDragEnd: (_) => _settle(w),
                  onHorizontalDragCancel: () => _settle(w),
                  child: content,
                ),
              );
        return ClipRRect(borderRadius: BorderRadius.circular(widget.radius), child: row);
      },
    );
  }

  void _settle(double w) {
    final a = (_drag ?? 0).abs();
    setState(() => _drag = null);
    if (a > w * 0.5) {
      widget.onDelete();
    } else if (a > _reveal / 2) {
      widget.onOpen();
    } else {
      widget.onClose();
    }
  }
}

/// What was picked from a row's `⋮` menu.
enum RowMenuAction { edit, delete }

/// Design `Check`: a row's tick box while selecting.
class SelectCheck extends StatelessWidget {
  const SelectCheck({required this.on, super.key});
  final bool on;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Motion.fast,
        curve: Motion.easeOut,
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: on ? AccentScope.of(context).main : AppColors.white,
          borderRadius: BorderRadius.circular(_checkRadius),
          border: on ? null : Border.all(color: ContrastPalette.of(context).borderStrong, width: 2),
        ),
        child: on ? const Icon(LucideIcons.check, size: 16, color: AppColors.white) : null,
      );
}

/// Design `More`: a row's `⋮`. Hands [onTap] its own context so the menu can
/// open under it.
class RowMoreButton extends StatelessWidget {
  const RowMoreButton({required this.label, required this.onTap, super.key});
  final String label;
  final void Function(BuildContext button) onTap;

  @override
  Widget build(BuildContext context) => RoundBtn(
        icon: LucideIcons.ellipsisVertical,
        semanticLabel: AppScope.of(context).strings.common.del_options(label),
        ghost: true,
        iconSize: 18,
        fg: ContrastPalette.of(context).textTertiary,
        onTap: () => onTap(context),
      );
}

/// Design's delete alert: what goes and what it means, then Delete or
/// Cancel. Pops `true` to delete.
class ConfirmDeleteDialog extends StatelessWidget {
  const ConfirmDeleteDialog({required this.title, required this.body, super.key});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    return Dialog(
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.xl)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 22, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconSquare(
                  LucideIcons.trash2,
                  bg: AppColors.dangerBackground,
                  fg: AppColors.danger,
                  size: 44,
                  iconSize: 22,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: Typo.subhead(ar: s.rtl)
                    .copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary, height: 1.35),
              ),
              const SizedBox(height: 6),
              Text(body, style: Typo.bodySm(ar: s.rtl).copyWith(color: palette.textSecondary, height: 1.5)),
              const SizedBox(height: 20),
              PButton(
                s.strings.common.del,
                variant: BtnVariant.danger,
                large: true,
                block: true,
                ar: s.rtl,
                onTap: () => Navigator.pop(context, true),
              ),
              const SizedBox(height: 10),
              PButton(
                s.strings.common.cancel,
                variant: BtnVariant.secondary,
                large: true,
                block: true,
                ar: s.rtl,
                onTap: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pinned under the list while selecting; disabled until a row is ticked.
class SelectionBar extends StatelessWidget {
  const SelectionBar({required this.label, required this.onDelete, super.key});
  final String label;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.ink100)),
        boxShadow: [BoxShadow(color: AppColors.shadowSoft, offset: Offset(0, -6), blurRadius: 18)],
      ),
      child: PButton(
        label,
        icon: LucideIcons.trash2,
        variant: BtnVariant.danger,
        large: true,
        block: true,
        ar: s.rtl,
        onTap: onDelete,
      ),
    );
  }
}

/// Design's dark "deleted" notice, announced to screen readers as it appears.
///
/// A live region is enough for TalkBack, but VoiceOver does not read a live
/// region that appears; on iOS the text is also sent as an announcement, when
/// the toast appears and whenever its text changes.
class DoneToast extends StatefulWidget {
  const DoneToast({required this.text, super.key});
  final String text;

  @override
  State<DoneToast> createState() => _DoneToastState();
}

class _DoneToastState extends State<DoneToast> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _announce();
  }

  @override
  void didUpdateWidget(DoneToast oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _announce(force: true);
  }

  bool _announced = false;

  void _announce({bool force = false}) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    if (_announced && !force) return;
    _announced = true;
    unawaited(SemanticsService.sendAnnouncement(View.of(context), widget.text, Directionality.of(context)));
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    final s = AppScope.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.ink800,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          boxShadow: AppShadows.lg,
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.check, size: 17, color: AppColors.hueMint),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
