import 'package:family/family.dart';
import 'package:self_report/self_report.dart';

/// A metric the Trends charts can draw.
enum TrendMetric { bp, glucose, pain, weight, height }

/// One reading of a metric: [value], and for blood pressure the diastolic as
/// [value2].
class TrendPoint {
  const TrendPoint(this.at, this.value, [this.value2]);
  final DateTime at;
  final double value;
  final double? value2;
}

/// Every metric that has readings, each oldest first (mother-child.jsx
/// `mcSeries`): blood pressure, glucose, pain and weight from [checkIns];
/// weight and height from [growth] entries too, for a family member.
/// Metrics without a reading are left out, so `length` is how many a person
/// has (`mcTrendCount`).
Map<TrendMetric, List<TrendPoint>> trendSeries(
  Iterable<CheckIn> checkIns, {
  Iterable<GrowthEntry> growth = const [],
}) {
  final readings = [
    ...checkIns.expand((c) {
      final v = c.vitals;
      final at = c.recordedAt;
      final glucose = v.glucoseFasting ?? v.glucosePostMeal ?? v.glucoseRandom;
      return [
        // Systolic and diastolic are charted as a pair: a reading missing either
        // counts for neither.
        if (v.systolic case final systolic? when v.diastolic != null)
          (TrendMetric.bp, TrendPoint(at, systolic.toDouble(), v.diastolic!.toDouble())),
        if (glucose != null) (TrendMetric.glucose, TrendPoint(at, glucose.toDouble())),
        if (c.reportsPain) (TrendMetric.pain, TrendPoint(at, c.painLevel.value.toDouble())),
        if (v.weightKg case final weightKg?) (TrendMetric.weight, TrendPoint(at, weightKg)),
      ];
    }),
    ...growth.expand(
      (g) => [
        if (g.weightKg case final weightKg?) (TrendMetric.weight, TrendPoint(g.measuredOn, weightKg)),
        if (g.heightCm case final heightCm?) (TrendMetric.height, TrendPoint(g.measuredOn, heightCm)),
      ],
    ),
  ];
  final out = readings.fold(<TrendMetric, List<TrendPoint>>{}, (acc, r) {
    (acc[r.$1] ??= []).add(r.$2);
    return acc;
  });
  return Map.fromEntries(
    TrendMetric.values.expand(
      (m) => [if (out[m] case final p?) MapEntry(m, p..sort((a, b) => a.at.compareTo(b.at)))],
    ),
  );
}
