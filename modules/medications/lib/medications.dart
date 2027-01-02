// medications package — public API barrel.

// Infrastructure
export 'src/application/ports/medications_data_source.dart';
// Application — use cases
export 'src/application/use_cases/add_medication_use_case.dart';
export 'src/application/use_cases/delete_medication_use_case.dart';
export 'src/application/use_cases/edit_medication_use_case.dart';
export 'src/application/use_cases/keep_medication_use_case.dart';
export 'src/application/use_cases/record_dose_outcome_use_case.dart';
// Domain — aggregate & entity
export 'src/domain/aggregates/medication.dart';
export 'src/domain/entities/dose_event.dart';
export 'src/domain/events/dose_corrected.dart';
export 'src/domain/events/dose_missed.dart';
export 'src/domain/events/dose_skipped.dart';
export 'src/domain/events/dose_snoozed.dart';
export 'src/domain/events/dose_taken.dart';
// Domain — events
export 'src/domain/events/medication_added.dart';
export 'src/domain/services/dose_log.dart';
export 'src/domain/services/dose_schedule.dart';
export 'src/domain/services/same_medicine.dart';
export 'src/domain/value_objects/ids.dart';
export 'src/infrastructure/drift/drift_medications_data_source.dart';
// Presentation — providers, screens & routes
export 'src/presentation/providers.dart';
export 'src/presentation/routes.dart';
export 'src/presentation/screens/add_medication_screen.dart';
export 'src/presentation/screens/dose_history_screen.dart';
export 'src/presentation/screens/medication_list_screen.dart';
export 'src/presentation/screens/today_screen.dart';
// Presentation — existing widgets
export 'src/presentation/widgets/dedup_banner.dart';
