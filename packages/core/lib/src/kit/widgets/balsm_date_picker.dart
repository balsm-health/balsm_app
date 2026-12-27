import 'package:material_ui/material_ui.dart';

import '../../localization/core_messages.dart';
import '../tokens.dart';
import 'balsm_round_button.dart';
import 'min_tap_target.dart';

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _clamp(DateTime d, DateTime lo, DateTime hi) => d.isBefore(lo) ? lo : (d.isAfter(hi) ? hi : d);

/// The shared Balsm date picker — a branded bottom-sheet calendar with
/// month/year navigation and a year grid. Use this everywhere a date is chosen
/// (DOB, medication dates, …) instead of Material `showDatePicker`.
///
/// [months] (12) and [weekdays] (7, Sunday-first) default to core's `calendar_months` / `calendar_weekdays` in
/// the screen's language. [rtl] defaults to
/// the ambient [Directionality]; [accent] defaults to the app accent.
Future<DateTime?> showBalsmDatePicker(
  BuildContext context, {
  required DateTime firstDate,
  required DateTime lastDate,
  required String title,
  required String confirmLabel,
  DateTime? initial,
  Color accent = AppColors.hueBlue,
  List<String>? months,
  List<String>? weekdays,
  bool? rtl,
}) {
  assert(!firstDate.isAfter(lastDate), 'firstDate must be on or before lastDate');
  final isRtl = rtl ?? (Directionality.maybeOf(context) == TextDirection.rtl);
  final core = coreMessagesOf(context);
  return showModalBottomSheet<DateTime>(
    routeSettings: const RouteSettings(name: 'date_picker'),
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.scrim,
    // Flutter's default reads the untranslated word "Scrim".
    barrierLabel: core.sheet_scrim,
    isScrollControlled: true,
    builder: (_) => _BalsmDatePickerSheet(
      firstDate: _dateOnly(firstDate),
      lastDate: _dateOnly(lastDate),
      initial: initial == null ? null : _dateOnly(initial),
      title: title,
      confirmLabel: confirmLabel,
      accent: accent,
      months: months ?? core.calendar_months.split('|'),
      weekdays: weekdays ?? core.calendar_weekdays.split('|'),
      spokenWeekdays: core.calendar_weekdays_full.split('|'),
      rtl: isRtl,
    ),
  );
}

class _BalsmDatePickerSheet extends StatefulWidget {
  const _BalsmDatePickerSheet({
    required this.firstDate,
    required this.lastDate,
    required this.initial,
    required this.title,
    required this.confirmLabel,
    required this.accent,
    required this.months,
    required this.weekdays,
    required this.spokenWeekdays,
    required this.rtl,
  });

  final DateTime firstDate;
  final DateTime lastDate;
  final DateTime? initial;
  final String title;
  final String confirmLabel;
  final Color accent;
  final List<String> months;
  final List<String> weekdays;

  /// [weekdays] in full, as a screen reader says them ("Su" was read as a
  /// syllable).
  final List<String> spokenWeekdays;
  final bool rtl;

  @override
  State<_BalsmDatePickerSheet> createState() => _BalsmDatePickerSheetState();
}

class _BalsmDatePickerSheetState extends State<_BalsmDatePickerSheet> {
  late int _y;
  late int _m; // 0-based
  DateTime? _sel;
  bool _yearMode = false;

  @override
  void initState() {
    super.initState();
    final view = _clamp(widget.initial ?? DateTime.now(), widget.firstDate, widget.lastDate);
    _y = view.year;
    _m = view.month - 1;
    _sel = widget.initial;
  }

  bool get _canPrev => DateTime(_y, _m + 1).isAfter(widget.firstDate);
  bool get _canNext => DateTime(_y, _m + 2, 0).isBefore(widget.lastDate);

  void _prev() => setState(() {
        if (_m == 0) {
          _m = 11;
          _y--;
        } else {
          _m--;
        }
      });

  void _toggleYearMode() => setState(() => _yearMode = !_yearMode);

  void _next() => setState(() {
        if (_m == 11) {
          _m = 0;
          _y++;
        } else {
          _m++;
        }
      });

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final core = coreMessagesOf(context);
    final rtl = widget.rtl;
    final firstWeekday = DateTime(_y, _m + 1).weekday % 7; // Sun = 0
    final daysIn = DateTime(_y, _m + 2, 0).day;
    final yearCount = widget.lastDate.year - widget.firstDate.year + 1;
    final years = List.generate(yearCount < 0 ? 0 : yearCount, (i) => widget.lastDate.year - i);

    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(color: AppColors.ink200, borderRadius: BorderRadius.circular(AppRadii.pill)),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: FontSizes.subheadSm,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  BalsmRoundButton(
                    icon: Icon(Icons.close, size: 18, color: palette.textSecondary),
                    size: 36,
                    onTap: () => Navigator.pop(context),
                    semanticLabel: core.common.close,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        BalsmRoundButton.ghost(
                          icon: Icon(Icons.chevron_left, size: 22, color: palette.textSecondary),
                          size: 36,
                          onTap: _prev,
                          enabled: _canPrev,
                          semanticLabel: core.calendar_prev_month,
                        ),
                        Semantics(
                          button: true,
                          label: '${widget.months[_m]} $_y',
                          hint: core.calendar_choose_year,
                          onTap: _toggleYearMode,
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _toggleYearMode,
                            child: MinTapTarget(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${widget.months[_m]} $_y',
                                    style: const TextStyle(
                                      fontSize: FontSizes.subheadSm,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.keyboard_arrow_down, size: 18, color: palette.textTertiary),
                                ],
                              ),
                            ),
                          ),
                        ),
                        BalsmRoundButton.ghost(
                          icon: Icon(Icons.chevron_right, size: 22, color: palette.textSecondary),
                          size: 36,
                          onTap: _next,
                          enabled: _canNext,
                          semanticLabel: core.calendar_next_month,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_yearMode)
                      GridView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        // A fixed 48 row, not an aspect ratio: on a narrow phone
                        // 1.9:1 made the year cells too short to hit.
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          mainAxisExtent: BalsmWindow.touchTarget,
                        ),
                        children: years
                            .map(
                              (y) => Semantics(
                                button: true,
                                selected: y == _y,
                                inMutuallyExclusiveGroup: true,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => setState(() {
                                    _y = y;
                                    _yearMode = false;
                                  }),
                                  child: Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(AppRadii.control),
                                      border: Border.all(
                                        color: y == _y ? widget.accent : palette.border,
                                        width: palette.outline(1.5, focused: y == _y),
                                      ),
                                      color: y == _y ? widget.accent : AppColors.surface,
                                    ),
                                    child: Text(
                                      '$y',
                                      style: TextStyle(
                                        fontSize: FontSizes.bodySm,
                                        fontWeight: FontWeight.w600,
                                        color: y == _y ? ColorContrast.onFill(widget.accent) : AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      )
                    else ...[
                      Row(
                        children: widget.weekdays.indexed
                            .map(
                              (e) => Expanded(
                                child: Center(
                                  child: Text(
                                    e.$2,
                                    semanticsLabel: widget.spokenWeekdays.elementAtOrNull(e.$1),
                                    style: TextStyle(
                                      fontSize: FontSizes.meta,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textTertiary,
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 6),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 7,
                        mainAxisSpacing: 2,
                        crossAxisSpacing: 2,
                        children: [
                          ...List.generate(firstWeekday, (_) => const SizedBox()),
                          ...List.generate(daysIn, (i) => i + 1).map(
                            (d) => Builder(
                              builder: (_) {
                                final date = DateTime(_y, _m + 1, d);
                                final disabled = date.isBefore(widget.firstDate) || date.isAfter(widget.lastDate);
                                final active =
                                    _sel != null && _sel!.year == _y && _sel!.month == _m + 1 && _sel!.day == d;
                                final pick = disabled ? null : () => setState(() => _sel = date);
                                // A bare "20" means little out of the grid: the
                                // node speaks the whole date, its selection and
                                // whether it is in range.
                                return Semantics(
                                  button: true,
                                  enabled: !disabled,
                                  selected: active,
                                  label: '$d ${widget.months[_m]} $_y',
                                  onTap: pick,
                                  excludeSemantics: true,
                                  child: GestureDetector(
                                    onTap: pick,
                                    child: Container(
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: active ? widget.accent : Colors.transparent,
                                      ),
                                      child: Text(
                                        '$d',
                                        style: TextStyle(
                                          fontSize: FontSizes.bodySm,
                                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                          color: disabled
                                              ? AppColors.ink200
                                              : active
                                                  ? ColorContrast.onFill(widget.accent)
                                                  : AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(20, 8, 20, MediaQuery.paddingOf(context).bottom + 20),
              child: Semantics(
                button: true,
                enabled: _sel != null,
                child: Opacity(
                  opacity: _sel != null ? 1 : 0.4,
                  child: GestureDetector(
                    onTap: _sel != null ? () => Navigator.pop(context, _sel) : null,
                    child: Container(
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: widget.accent,
                        borderRadius: BorderRadius.circular(AppRadii.lg),
                      ),
                      child: Text(
                        widget.confirmLabel,
                        style: TextStyle(
                          fontSize: FontSizes.body,
                          fontWeight: FontWeight.w700,
                          // Measured: white on the default blue is 3.7:1.
                          color: ColorContrast.onFill(widget.accent),
                        ),
                      ),
                    ),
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
