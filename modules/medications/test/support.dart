import 'package:core/core.dart';
import 'package:medications/medications.dart';
import 'package:mocktail/mocktail.dart';

/// Invented ids and names only; nothing here is patient data.
const testUser = UserId.value('u-test');
const testProfile = HealthProfileId.value('hp-test');

class MockDao extends Mock implements MedicationsDataSource {}

Medication testMed(
  String id, {
  String name = 'Testamol',
  String? dose,
  bool controlled = false,
  ScheduleType type = ScheduleType.daily,
  ScheduleConfig config = const ScheduleConfig(times: ['08:00']),
  DateTime? start,
  DateTime? end,
}) =>
    Medication(
      id: MedicationId.value(id),
      userId: testUser,
      name: name,
      doseAmount: dose,
      isControlled: controlled,
      scheduleType: type,
      scheduleConfig: config,
      startDate: start ?? DateTime(2020),
      endDate: end,
    );

DoseEvent testEvent(
  String id,
  Medication med,
  DateTime scheduledAt,
  DoseOutcome outcome, {
  DateTime? recordedAt,
  DoseEventId? parent,
  DateTime? snoozeUntil,
}) =>
    DoseEvent(
      id: DoseEventId.value(id),
      medicationId: med.id,
      scheduledAt: scheduledAt,
      recordedAt: recordedAt ?? scheduledAt,
      outcome: outcome,
      parentEventId: parent,
      snoozeUntil: snoozeUntil,
    );
