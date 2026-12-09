import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:self_report/self_report.dart';

import '../app_state.dart';
import '../kit.dart';
import '../responsive.dart';
import '../routes.dart';
import '../storage_target.dart';
import '../tokens.dart';
import '../widgets/data_loc_pill.dart';
import '../widgets/exit_confirm_scope.dart' show OpenMenus;
import '../widgets/line_chart.dart';
import 'checkin_shared.dart';
import 'day_records_screen.dart';
import 'family/family_kit.dart';
import 'family/profile_bar.dart';
import 'trend_series.dart';

/// How far back the charts look.
enum TrendRange { week, month, quarter }

extension on TrendMetric {
  String label(PatientAppState s) => switch (this) {
        TrendMetric.bp => s.strings.profile.m_bp,
        TrendMetric.glucose => s.strings.profile.m_glucose,
        TrendMetric.pain => s.strings.profile.m_pain,
        TrendMetric.weight => s.strings.profile.m_weight,
        TrendMetric.height => s.strings.profile.pd_height,
      };
}

extension on TrendRange {
  int get days => switch (this) { TrendRange.week => 7, TrendRange.month => 30, TrendRange.quarter => 90 };
  String label(PatientAppState s) => switch (this) {
        TrendRange.week => s.strings.checkin.range_w,
        TrendRange.month => s.strings.checkin.range_m,
        TrendRange.quarter => s.strings.checkin.range_3m,
      };

  /// The range as a chart summary says it: "last 7 days".
  String spoken(PatientAppState s) => switch (this) {
        TrendRange.week => s.strings.checkin.a11y_range_w,
        TrendRange.month => s.strings.checkin.a11y_range_m,
        TrendRange.quarter => s.strings.checkin.a11y_range_3m,
      };
}

/// A chart in words, for a screen reader: "Weight, last 7 days: from 71.2 kg
/// to 70.4 kg". [values] are the readings oldest first, already formatted
/// with their unit.
String _trendSummary(PatientAppState s, String metric, TrendRange range, List<String> values) => values.length == 1
    ? s.strings.checkin.a11y_trend_one(metric, range.spoken(s), values.single)
    : s.strings.checkin.a11y_trend(metric, range.spoken(s), values.first, values.last);

/// Opens family [member]'s Trends (mother-child.jsx `MCTrendsScreen`).
Future<void> openMemberTrends(BuildContext context, FamilyMember member) =>
    pushFamilyScreen<void>(context, name: 'family/trends', (_) => TrendsScreen(member: member));

/// Trends — vitals over time plus the check-in history list.
///
/// Reads real on-device check-ins; every series is derived from what the
/// patient actually logged, so a metric with no readings hides its card rather
/// than drawing an empty axis. Filter chips match the Claude Design TrendsScreen.
///
/// With [member] it is that family member's Trends, pushed from their
/// screen: the same layout drawn from their own check-ins and growth entries
/// (height joins the metrics), the profile bar under the title, and only the
/// metrics they have in the picker.
class TrendsScreen extends ConsumerStatefulWidget {
  const TrendsScreen({super.key, this.member});
  final FamilyMember? member;

  @override
  ConsumerState<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends ConsumerState<TrendsScreen> {
  /// The account holder's own Trends offers these metrics whether or not
  /// they hold readings.
  static const List<TrendMetric> _selfMetrics = [
    TrendMetric.bp,
    TrendMetric.glucose,
    TrendMetric.pain,
    TrendMetric.weight,
  ];

  TrendRange _range = TrendRange.week;
  final _hidden = <TrendMetric>{};

  void _toggle(TrendMetric m, List<TrendMetric> offered) {
    setState(() {
      if (_hidden.contains(m)) {
        _hidden.remove(m);
      } else if (offered.where((x) => !_hidden.contains(x)).length > 1) {
        _hidden.add(m);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final member = widget.member;
    final history = member == null
        ? ref.watch(checkInHistoryProvider).value ?? const <CheckIn>[]
        : ref.watch(profileCheckInsProvider(member.id)).value ?? const <CheckIn>[];
    final growth = member == null
        ? const <GrowthEntry>[]
        : ref.watch(growthEntriesProvider(member.id)).value ?? const <GrowthEntry>[];

    final all = trendSeries(history, growth: growth);
    final offered = member == null ? _selfMetrics : all.keys.toList();
    final large = BalsmWindow.isLargeText(context);
    final metrics = _MetricsDropdown(offered: offered, hidden: _hidden, onToggle: (m) => _toggle(m, offered));
    final cutoff = DateTime.now().subtract(Duration(days: _range.days));
    List<TrendPoint> inRange(TrendMetric m) =>
        _hidden.contains(m) ? const [] : (all[m] ?? const <TrendPoint>[]).where((p) => p.at.isAfter(cutoff)).toList();

    final bp = inRange(TrendMetric.bp);
    final sys = bp.map((p) => p.value).toList();
    final dia = bp.map((p) => p.value2!).toList();
    final glucose = inRange(TrendMetric.glucose).map((p) => p.value).toList();
    final pain = inRange(TrendMetric.pain).map((p) => p.value).toList();
    final weight = inRange(TrendMetric.weight).map((p) => p.value).toList();
    final height = inRange(TrendMetric.height).map((p) => p.value).toList();

    // Every metric that can appear is one line of this literal: switched on and
    // holding readings. Spacing between cards is applied where they are laid
    // out, so nothing here depends on how many came before it.
    const chartMargin = EdgeInsetsDirectional.fromSTEB(20, 0, 20, 0);
    final c = s.strings.checkin;
    String withUnit(String v, String unit) => unit.isEmpty ? v : '$v $unit';
    String summary(String metric, List<double> xs, String Function(double) fmt, String unit) =>
        _trendSummary(s, metric, _range, xs.map((x) => withUnit(fmt(x), unit)).toList());
    final charts = <Widget>[
      if (sys.isNotEmpty)
        _ChartCard(
          title: s.strings.profile.m_bp,
          summary: _trendSummary(
            s,
            s.strings.profile.m_bp,
            _range,
            bp.map((p) => withUnit(c.a11y_bp_value('${p.value.round()}', '${p.value2!.round()}'), c.unit_bp)).toList(),
          ),
          value: '${_avg(sys).round()}/${_avg(dia).round()}',
          unit: s.strings.checkin.unit_bp,
          series: [ChartSeries(sys, AppColors.hueViolet), ChartSeries(dia, AppColors.hueBlue)],
          legend: [(s.strings.checkin.sys, AppColors.hueViolet), (s.strings.checkin.dia, AppColors.hueBlue)],
          margin: chartMargin,
        ),
      if (glucose.isNotEmpty)
        _ChartCard(
          title: s.strings.profile.m_glucose,
          summary: summary(s.strings.profile.m_glucose, glucose, (x) => '${x.round()}', c.unit_glu),
          value: _avg(glucose).round().toString(),
          unit: s.strings.checkin.unit_glu,
          series: [ChartSeries(glucose, AppColors.hueMint600)],
          margin: chartMargin,
        ),
      if (pain.isNotEmpty)
        _ChartCard(
          title: s.strings.profile.m_pain,
          summary: summary(s.strings.profile.m_pain, pain, (x) => painSpoken(s, x.round()), ''),
          // "/10" belongs to the number: as a separate RTL unit its slash
          // flipped to "10/ 6.0".
          value: '${_avg(pain).toStringAsFixed(1)}/10',
          unit: '',
          series: [ChartSeries(pain, AppColors.danger)],
          margin: chartMargin,
        ),
      if (weight.isNotEmpty)
        _ChartCard(
          title: s.strings.profile.m_weight,
          summary: summary(s.strings.profile.m_weight, weight, _fmtMeasure, c.unit_kg),
          value: _fmtMeasure(weight.last),
          unit: s.strings.checkin.unit_kg,
          series: [ChartSeries(weight, AppColors.hueBlue)],
          margin: chartMargin,
          showAvg: false,
        ),
      if (height.isNotEmpty)
        _ChartCard(
          title: s.strings.profile.pd_height,
          summary: summary(s.strings.profile.pd_height, height, _fmtMeasure, s.strings.profile.pd_cm),
          value: _fmtMeasure(height.last),
          unit: s.strings.profile.pd_cm,
          series: [ChartSeries(height, AppColors.hueEmerald)],
          margin: chartMargin,
          showAvg: false,
        ),
    ];

    final list = ListView(
      padding: EdgeInsets.zero,
      children: [
        const PadTop(),
        AppBarRow(
          children: [
            RoundBtn(
              icon: backArrow(context),
              semanticLabel: s.strings.common.a11y_back,
              onTap: member == null ? () => s.setTab(AppTab.home) : () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RouteTitle(child: Text(s.strings.checkin.trends, style: Typo.heading(ar: s.rtl))),
                  // Large text: the storage pill under the title, not beside it.
                  if (large) ...[const SizedBox(height: 6), const DataLocPill(category: DataCategory.vitals)],
                ],
              ),
            ),
            if (!large) const DataLocPill(category: DataCategory.vitals),
          ],
        ),
        if (member != null) const Padding(padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, 14), child: ProfileBar()),
        // Range and metric filter share one row under the title: the tabs keep
        // their intrinsic width and the dropdown takes what is left. Putting
        // either beside the title squeezed the heading onto two lines, worst
        // in Arabic where "الرسوم البيانية" is long.
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 14),
          // Large text: the tabs and the filter each get their own line, so
          // neither is squeezed into a few letters.
          child: Flex(
            direction: large ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            spacing: 8,
            children: [
              _RangeTabs(value: _range, onChange: (r) => setState(() => _range = r)),
              // Metric filter — a dropdown selector (the design replaced the
              // chip row with one): trigger summarising the selection, opening
              // a checkbox panel that closes on an outside tap.
              if (offered.isNotEmpty)
                if (large) SizedBox(width: double.infinity, child: metrics) else Expanded(child: metrics),
            ],
          ),
        ),
        if (charts.isEmpty)
          if (member == null) _NoReadings(range: _range) else _NoMemberData(member: member)
        else
          // Flex.spacing gives the 14pt between cards; the first card gets none.
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: charts),
        Semantics(header: true, child: RowHead(s.strings.records.reports, ar: s.rtl)),
        if (history.isEmpty)
          PCard(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 36),
            child: Column(
              children: [
                Icon(LucideIcons.clipboardList, size: 36, color: ContrastPalette.of(context).textHint),
                const SizedBox(height: 14),
                Text(
                  member == null ? s.strings.checkin.no_checkins : s.strings.family.trends_nothing(member.shortName),
                  textAlign: TextAlign.center,
                  style: Typo.body(ar: s.rtl)
                      .copyWith(fontWeight: FontWeight.w700, color: ContrastPalette.of(context).textSecondary),
                ),
              ],
            ),
          )
        else
          PCard(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: EdgeInsets.zero,
            child: Column(
              children: groupCheckInsByDay(history)
                  .indexed
                  .map(
                    (e) => CheckInDayRow(
                      day: e.$2,
                      first: e.$1 == 0,
                      onTap: () => DayRecordsScreen.open(context, e.$2),
                    ),
                  )
                  .toList(),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
    final body = ContentColumn(maxWidth: 720, child: list);
    return member == null ? body : Scaffold(backgroundColor: AppColors.white, body: body);
  }

  static double _avg(List<double> xs) => xs.isEmpty ? 0 : xs.reduce((a, b) => a + b) / xs.length;

  static String _fmtMeasure(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
}

/// `.range-tabs` — week / month / 3 months.
class _RangeTabs extends StatelessWidget {
  const _RangeTabs({required this.value, required this.onChange});
  final TrendRange value;
  final ValueChanged<TrendRange> onChange;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // A Wrap, not a Row: at large text on a small phone the tabs take two lines.
    return Wrap(
      spacing: 6,
      children: [
        ...TrendRange.values.map(
          (r) =>
              // A 48 target around the 27 pill; to a screen reader, one of three
              // tabs with the chosen one selected — not only a grey fill.
              Semantics(
            button: true,
            inMutuallyExclusiveGroup: true,
            selected: r == value,
            label: r.label(s),
            excludeSemantics: true,
            onTap: () => onChange(r),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChange(r),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: BalsmWindow.touchTarget,
                  minHeight: BalsmWindow.touchTarget,
                ),
                child: Align(
                  widthFactor: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: r == value ? AppColors.ink100 : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      r.label(s),
                      style: Typo.meta(ar: s.rtl).copyWith(
                        fontWeight: FontWeight.w600,
                        color: r == value ? AppColors.textPrimary : ContrastPalette.of(context).textTertiary,
                      ),
                    ),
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

/// `.chart-card` — title + average on one line, the plot, an optional legend.
class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.summary,
    required this.value,
    required this.unit,
    required this.series,
    this.legend = const [],
    this.margin,
    this.showAvg = true,
  });
  final String title;

  /// The plot in words ([_trendSummary]); the plot itself says nothing.
  final String summary;
  final String value;
  final String unit;
  final List<ChartSeries> series;
  final List<(String, Color)> legend;
  final EdgeInsetsGeometry? margin;
  final bool showAvg;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return PCard(
      margin: margin ?? const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // "Blood pressure, avg 148/85 mmHg" — one header, not four fragments.
          MergeSemantics(
            child: Semantics(
              header: true,
              // A Wrap, not a Row: with large text the average drops under the
              // title instead of running off the card.
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      title,
                      style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, fontSize: FontSizes.body),
                    ),
                    // A full-width line, as the Row it replaces; a Wrap, so
                    // the reading takes a second line at large text rather
                    // than running off the card.
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (showAvg)
                            Text(
                              '${s.strings.checkin.avg} ',
                              style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                            ),
                          Text(value, textDirection: TextDirection.ltr, style: Typo.num(size: FontSizes.bodySm)),
                          if (unit.isNotEmpty)
                            Text(
                              ' $unit',
                              style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            container: true,
            label: summary,
            excludeSemantics: true,
            child: LineChartView(series: series, rtl: s.rtl),
          ),
          if (legend.isNotEmpty) ...[
            const SizedBox(height: 10),
            // Colour keys for the drawing; the summary already names the series.
            ExcludeSemantics(
              child: Row(
                children: [
                  ...legend.expand((e) {
                    final (label, color) = e;
                    return [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text(label, style: Typo.metaOf(context, ar: s.rtl)),
                      const SizedBox(width: 16),
                    ];
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoReadings extends StatelessWidget {
  const _NoReadings({required this.range});
  final TrendRange range;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return PCard(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 36),
      child: Column(
        children: [
          Icon(LucideIcons.activity, size: 36, color: ContrastPalette.of(context).textHint),
          const SizedBox(height: 14),
          Text(
            s.strings.checkin.no_readings,
            textAlign: TextAlign.center,
            style: Typo.body(ar: s.rtl)
                .copyWith(fontWeight: FontWeight.w700, color: ContrastPalette.of(context).textSecondary),
          ),
        ],
      ),
    );
  }
}

/// A family member with nothing to chart in the range.
class _NoMemberData extends StatelessWidget {
  const _NoMemberData({required this.member});
  final FamilyMember member;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final f = s.strings.family;
    return PCard(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        children: [
          const IconSquare(
            LucideIcons.trendingUp,
            bg: AppColors.hueBlue50,
            fg: AppColors.hueBlue,
            size: 52,
            iconSize: 24,
            radius: 16,
          ),
          const SizedBox(height: 10),
          Text(
            f.trends_empty_t,
            textAlign: TextAlign.center,
            style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            f.trends_empty_b(member.shortName, s.gender),
            textAlign: TextAlign.center,
            style: Typo.bodySmOf(context, ar: s.rtl),
          ),
        ],
      ),
    );
  }
}

/// Trends metric selector — trigger + checkbox panel (replaces the chip row).
class _MetricsDropdown extends StatelessWidget {
  const _MetricsDropdown({required this.offered, required this.hidden, required this.onToggle});

  final List<TrendMetric> offered;
  final Set<TrendMetric> hidden;
  final ValueChanged<TrendMetric> onToggle;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final shown = offered.where((m) => !hidden.contains(m)).length;
    final large = BalsmWindow.isLargeText(context);
    final label =
        shown == offered.length ? s.strings.checkin.trend_all_metrics : s.strings.checkin.trend_n_metrics('$shown');

    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.white),
        elevation: const WidgetStatePropertyAll(6),
        shadowColor: const WidgetStatePropertyAll(AppColors.shadow),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        minimumSize: const WidgetStatePropertyAll(Size(210, 0)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            side: ContrastPalette.of(context).side,
          ),
        ),
      ),
      builder: (context, controller, _) => Semantics(
        button: true,
        expanded: controller.isOpen,
        label: s.strings.checkin.a11y_metrics_shown(label),
        excludeSemantics: true,
        onTap: () {
          if (controller.isOpen) return controller.close();
          controller.open();
          // Back closes the menu instead of asking to exit the app.
          OpenMenus.track(controller);
        },
        child: Pressable(
          onTap: () {
            if (controller.isOpen) return controller.close();
            controller.open();
            // Back closes the menu instead of asking to exit the app.
            OpenMenus.track(controller);
          },
          scale: 0.99,
          // The 40 field in a 48 target.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
            child: Center(
              child: Container(
                // 40 tall as designed; taller when its label wraps at large text.
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(
                    color: ContrastPalette.of(context).border,
                    width: ContrastPalette.of(context).outline(1.5),
                  ),
                ),
                // Fills the row (`width: 100%` in the design) rather than shrink-
                // wrapping, so the tabs beside it keep a stable width.
                // Large text leaves the field narrow; the leading glyph goes
                // first so the label and the chevron still fit.
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      if (box.maxWidth >= 96) ...[
                        Icon(LucideIcons.slidersHorizontal, size: 15, color: ContrastPalette.of(context).textTertiary),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          label,
                          maxLines: large ? null : 1,
                          overflow: large ? null : TextOverflow.ellipsis,
                          style: Typo.bodySm(ar: s.rtl)
                              .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedRotation(
                        turns: controller.isOpen ? 0.5 : 0,
                        duration: Motion.base,
                        curve: Motion.easeOut,
                        child: Icon(LucideIcons.chevronDown, size: 15, color: ContrastPalette.of(context).textTertiary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      menuChildren: [
        ...offered.map(
          (m) => MenuItemButton(
            closeOnActivate: false,
            onPressed: () => onToggle(m),
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
              minimumSize: const WidgetStatePropertyAll(Size(198, 0)),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.sm))),
            ),
            // A checkbox to a screen reader, with the metric as its name.
            child: Semantics(
              checked: !hidden.contains(m),
              label: m.label(s),
              excludeSemantics: true,
              child: Row(
                children: [
                  // 18px checkbox: accent fill + white tick when on, else outline.
                  Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: !hidden.contains(m) ? s.accent.main : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadii.checkbox),
                      border: !hidden.contains(m)
                          ? null
                          : Border.all(
                              color: ContrastPalette.of(context).borderStrong,
                              width: ContrastPalette.of(context).outline(1.5),
                            ),
                    ),
                    child: !hidden.contains(m) ? const Icon(LucideIcons.check, size: 12, color: AppColors.white) : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      m.label(s),
                      style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w500, color: AppColors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
