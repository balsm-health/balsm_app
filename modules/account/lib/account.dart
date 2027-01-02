// account package — public API barrel

// Domain
// AccountSummary + ReadAccountRepository moved to core (cross-module read
// contract); consumers import them from `package:core/core.dart`.

export 'src/application/ports/account_details_port.dart';
// Application
export 'src/application/ports/denied_countries_port.dart';
export 'src/application/use_cases/account_profile_use_case.dart';
export 'src/application/use_cases/change_country_use_case.dart';
export 'src/application/use_cases/change_language_use_case.dart';
export 'src/application/use_cases/claim_handle_use_case.dart';
// Copy: the backup flows' dialogs are raised by the app in its own language.
export 'src/i18n/strings.dart' show Messages, accountMessagesOf, accountStrings;
export 'src/infrastructure/api/balsm_account_adapter.dart' show BalsmAccountAdapter, buildAccountAdapter;
// Infrastructure — the concrete adapter + its builder, for the app to bind
// into core's `readAccountRepositoryProvider` port.
export 'src/infrastructure/drift/drift_account_details.dart';
// Presentation
export 'src/presentation/backup_actions.dart';
export 'src/presentation/backup_cloud.dart';
export 'src/presentation/backup_format.dart';
export 'src/presentation/backup_storage_slot.dart';
export 'src/presentation/routes.dart';
export 'src/presentation/screens/backup_cloud_screen.dart';
export 'src/presentation/screens/backup_history_screen.dart';
export 'src/presentation/screens/backup_protect_screen.dart';
export 'src/presentation/screens/backup_settings_screen.dart';
export 'src/presentation/screens/country_settings_screen.dart';
export 'src/presentation/screens/handle_claim_screen.dart';
export 'src/presentation/screens/language_settings_screen.dart';
export 'src/presentation/screens/recovery_key_screen.dart';
export 'src/presentation/screens/settings_screen.dart';
export 'src/presentation/widgets/backup_connect_sheet.dart' show connectBackupCloud;
export 'src/presentation/widgets/backup_health_card.dart';
export 'src/presentation/widgets/backup_key_widgets.dart';
export 'src/presentation/widgets/backup_password_sheet.dart';
export 'src/presentation/widgets/backup_status_card.dart';
export 'src/presentation/widgets/backup_ui.dart';
