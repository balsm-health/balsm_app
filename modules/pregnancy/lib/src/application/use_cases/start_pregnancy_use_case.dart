import 'package:core/core.dart';

import '../../domain/aggregates/pregnancy.dart';
import '../ports/pregnancies_data_source.dart';
import '../ports/pregnancy_babies_port.dart';

/// Starts tracking a pregnancy on the mother's own profile (design
/// `MCPregStartScreen`) with `babyCount` babies, each its own prenatal
/// profile ("Baby", or "Baby A", "Baby B"…), and an optional next antenatal
/// visit (`nextVisitOn`). Refused while another pregnancy is being tracked on
/// that profile.
class StartPregnancyUseCase {
  const StartPregnancyUseCase({required PregnanciesDataSource pregnancies, required PregnancyBabiesPort babies})
      : _pregnancies = pregnancies,
        _babies = babies;

  final PregnanciesDataSource _pregnancies;
  final PregnancyBabiesPort _babies;

  Future<AppResult<Pregnancy>> call({
    required HealthProfileId motherId,
    required DateTime dueDate,
    required int babyCount,
    required DateTime now,
    String? obName,
    String? obPhone,
    DateTime? nextVisitOn,
  }) async {
    if (babyCount < 1 || babyCount > Pregnancy.maxBabies) {
      return AppResult.failure(ValidationFailure(PregnancyRuleViolation.babyCount.name));
    }
    if (await _pregnancies.findActive(scope: motherId) != null) {
      return AppResult.failure(ValidationFailure(PregnancyRuleViolation.alreadyTracking.name));
    }
    final started = Pregnancy.start(
      id: PregnancyId.uuid(),
      motherId: motherId,
      dueDate: dueDate,
      now: now,
      obName: obName,
      obPhone: obPhone,
    );
    if (started.isFailure) return started;
    // The optional next visit on the start form: a date only (time and clinic
    // are added later from the pregnancy screen).
    final withVisit =
        nextVisitOn == null ? started : started.value.withNextVisit(NextVisit(date: nextVisitOn), now: now);
    if (withVisit.isFailure) return withVisit;
    final p = withVisit.value;
    await _pregnancies.put(p.id, p, scope: motherId);
    // One baby at a time, in sequence order; the first failure stops the rest.
    final failure = await Iterable<int>.generate(babyCount, (i) => i + 1).fold(
      Future<AppFailure?>.value(),
      (previous, i) async {
        if (await previous case final earlier?) return earlier;
        final added = await _babies.addBaby(p.id, sequence: i, now: now);
        return added.isFailure ? added.error : null;
      },
    );
    if (failure != null) return AppResult.failure(failure);
    return AppResult.success(p);
  }
}
