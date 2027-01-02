import 'package:self_report/self_report.dart';

import '../../app_state.dart';
import '../../screens/checkin_shared.dart';

/// Readings and check-ins as sync stores them, in the words and units the
/// rest of the app shows them with. PHI: for the screen only.
extension OwnSyncMeasureWords on PatientAppState {
  /// "Blood pressure 121/79 mmHg", "Blood sugar 91 mg/dL (Fasting)".
  List<String> readingWords(Map<String, Object?> value) {
    final p = strings.profile;
    final c = strings.checkin;
    final v = Vitals.fromRow(value);
    String glucose(int n, String context) => '${p.m_glucose} ${isolate('$n ${c.unit_glu}')} ($context)';
    return [
      if (v.systolic != null || v.diastolic != null)
        '${p.m_bp} ${isolate('${v.systolic ?? '–'}/${v.diastolic ?? '–'} ${c.unit_bp}')}',
      if (v.heartRate case final n?) '${p.m_pulse} ${isolate('$n ${c.unit_bpm}')}',
      if (v.temperature case final n?) strings.own_sync.rv_temp(_number(n)),
      if (v.weightKg case final n?) '${p.m_weight} ${isolate('${_number(n)} ${c.unit_kg}')}',
      if (v.spo2 case final n?) '${p.m_o2} ${isolate('$n${c.unit_spo2}')}',
      if (v.glucoseFasting case final n?) glucose(n, c.glu_fast),
      if (v.glucosePostMeal case final n?) glucose(n, c.glu_meal),
      if (v.glucoseRandom case final n?) glucose(n, c.glu_random),
    ];
  }

  /// "Mood Good", "Pain 3/10", the symptoms, where it hurts, the note and
  /// which phone has the photo ([hasPhotoHere] of its record).
  List<String> checkInWords(Map<String, Object?> value, {required bool Function(Object record) hasPhotoHere}) {
    final p = strings.profile;
    return [
      if (value['mood'] case final int mood when mood > 0) '${p.m_mood} ${moodLabel(this, mood)}',
      if (value['pain_level'] case final int pain when pain > 0) '${p.m_pain} $pain/10',
      ..._rows(value['check_in_symptom']).map(_symptom).nonNulls,
      ..._rows(value['check_in_pain_region']).map(_place).nonNulls,
      if (value['note'] case final String note when note.isNotEmpty) '«$note»',
      if (value['photo_record_id'] case final record?)
        if (hasPhotoHere(record)) strings.own_sync.rv_photo_here else strings.own_sync.rv_photo_there,
    ];
  }

  /// "Weight 12.4 kg", "Height 88 cm".
  List<String> growthWords(Map<String, Object?> value) => [
        if (value['weight_kg'] case final num n)
          '${strings.profile.m_weight} ${isolate('${_number(n)} ${strings.checkin.unit_kg}')}',
        if (value['height_cm'] case final num n) '${strings.growth.height} ${_number(n)}',
      ];

  String? _symptom(Map<String, Object?> row) {
    final c = strings.checkin;
    final symptom = SymptomId.fromId('${row['symptom_id']}');
    if (symptom == null) return null;
    final details = [
      if (UrineColor.fromId(row['urine_color'] as String?) case final colour?) urineColorLabel(this, colour),
      if (row['urine_ml'] case final int ml) isolate('$ml ${c.sd_ml}'),
      if (row['blood'] == 1) c.sd_blood,
    ];
    return [symptomLabel(this, symptom), if (details.isNotEmpty) '(${details.join(c.list_sep)})'].join(' ');
  }

  String? _place(Map<String, Object?> row) => BodyRegion.fromId(
        '${row['region_id']}',
        BodyTissue.fromId('${row['tissue_id']}') ?? BodyTissue.muscle,
      )?.labelForLang(lang.value);

  static List<Map<String, Object?>> _rows(Object? rows) =>
      (rows as List<Object?>? ?? const []).cast<Map<String, Object?>>();

  /// Every digit that was stored: 36.65 is not 36.7.
  static String _number(num n) => n == n.roundToDouble() ? '${n.round()}' : '$n';
}
