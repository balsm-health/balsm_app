// Re-export all public APIs from src/subdirs
// TARGETED re-export — only the two transport symbols that unmigrated
// callers (geofence, disclosure, settings screen) and the PHI fuzz test
// still reach through `package:core/core.dart`. Do NOT re-export the whole
// balsm_api library: modules import it directly for the API interfaces,
// DTOs, and ApiException, and a blanket re-export here would make every
// shared name ambiguous (defined in both core and balsm_api) in every file
// that imports both.
export 'package:balsm_api/balsm_api.dart' show BalsmApiClient, PhiLeakInterceptor;
export 'package:drift/drift.dart' show GeneratedDatabase, QueryRow, Variable;

export 'src/auth_context/account_mode.dart';
export 'src/auth_context/current_entity.dart';
export 'src/auth_context/current_profile.dart';
export 'src/auth_context/current_user.dart';
export 'src/backup/backup_debouncer.dart';
export 'src/backup/backup_exceptions.dart';
export 'src/backup/backup_key_derivation.dart';
export 'src/backup/backup_owner.dart';
export 'src/backup/backup_prefs.dart';
export 'src/backup/backup_service.dart';
export 'src/backup/backup_telemetry.dart';
export 'src/backup/concurrent_conflict_resolver.dart';
export 'src/backup/engine/backup_engine.dart';
export 'src/backup/engine/backup_run_lock.dart';
export 'src/backup/engine/db_snapshotter.dart';
export 'src/backup/engine/merge_restore.dart';
export 'src/backup/engine/restore_engine.dart';
export 'src/backup/engine/vault_backup.dart';
export 'src/backup/google_sign_in_gate.dart';
export 'src/backup/keys/backup_key_vault.dart';
export 'src/backup/keys/backup_keys.dart';
export 'src/backup/keys/block_store_key_store.dart';
export 'src/backup/keys/icloud_keychain_key_store.dart';
export 'src/backup/keys/recovery_key.dart';
export 'src/backup/manifest/backup_manifest.dart';
export 'src/backup/manifest/backup_retention.dart';
export 'src/backup/storage_usage.dart';
export 'src/backup/store/backup_store.dart';
export 'src/backup/store/cloudkit_backup_store.dart';
export 'src/backup/store/drive_backup_store.dart';
export 'src/backup/sync_status.dart';
export 'src/backup/sync_status_badge.dart';
export 'src/cache/cache_row.dart';
export 'src/cache/cache_store.dart';
export 'src/cache/cached_value.dart';
export 'src/cache/drift_cache_store.dart';
export 'src/config/active_server.dart';
export 'src/config/env_hosts.dart';
export 'src/config/flavor.dart';
export 'src/config/server_preset.dart';
export 'src/contracts/account_read_providers.dart';
// Cross-module read contracts (ports bound in the app composition root).
export 'src/contracts/account_summary.dart';
export 'src/contracts/read_account_repository.dart';
export 'src/crash/background_error_logger.dart';
export 'src/crash/sentry_init.dart';
export 'src/data_source/data_revision.dart';
export 'src/data_source/data_source.dart';
export 'src/data_source/data_source_providers.dart';
export 'src/data_source/entity_data_source.dart';
export 'src/data_source/file_store.dart';
export 'src/data_source/global_data_source.dart';
export 'src/data_source/impl/encrypted_file_store.dart';
export 'src/data_source/impl/shared_prefs_kv_data_source.dart';
export 'src/data_source/impl/web_file_store_stub.dart'
    if (dart.library.js_interop) 'src/data_source/impl/web_encrypted_file_store.dart' show createWebFileStore;
export 'src/data_source/key_value_data_source.dart';
export 'src/data_source/left_files.dart';
export 'src/data_source/live_read.dart';
export 'src/data_source/module_preferences.dart';
export 'src/data_source/profile_data_source.dart';
export 'src/data_source/storage_exceptions.dart';
export 'src/data_source/user_data_source.dart';
export 'src/data_source/vault_references.dart';
export 'src/db/account_settings_store.dart';
export 'src/db/app_database.dart';
export 'src/db/db_key_check.dart';
export 'src/db/entry_provenance_store.dart';
export 'src/db/owner_rekey.dart';
export 'src/dev/dev_config_store.dart' show DevConfigStore, DevFlag, kDevFlags, kFlagMapNoZoomFloor;
export 'src/dev/dev_flags_provider.dart' show devConfigStoreProvider, devFlagProvider;
export 'src/dev/dev_host_locator.dart' show DevHostLocator;
export 'src/dev/dev_log_buffer.dart' show DevLogBuffer;
export 'src/dev/server_health.dart' show ServerHealthProbe, ServerHealthResult, ServerHealthy, ServerUnreachable;
// Dev-only: compile-time excluded in staging/prod via --dart-define FLAVOR.
export 'src/dev/server_selector_screen.dart' if (dart.library.io) 'src/dev/server_selector_screen.dart';
export 'src/dev/server_url.dart' show normalizeServerUrl;
export 'src/domain/app_failure.dart';
export 'src/domain/app_result.dart';
export 'src/domain/edited_since.dart';
export 'src/domain/email_format.dart';
export 'src/domain/events/app_event.dart';
// Cross-module domain events (published by modules, consumed via the bus).
export 'src/domain/events/country_changed.dart';
export 'src/domain/events/language_changed.dart';
export 'src/domain/events/session_expired.dart';
export 'src/domain/name_format.dart';
export 'src/domain/value_objects/base_enum.dart';
export 'src/domain/value_objects/blood_type.dart';
export 'src/domain/value_objects/country_code.dart';
export 'src/domain/value_objects/currency_code.dart';
export 'src/domain/value_objects/entity_id.dart';
export 'src/domain/value_objects/entry_provenance.dart';
export 'src/domain/value_objects/family_link_status.dart';
export 'src/domain/value_objects/gender.dart';
export 'src/domain/value_objects/health_profile_id.dart';
export 'src/domain/value_objects/iso8601_timestamp.dart';
export 'src/domain/value_objects/language_code.dart';
export 'src/domain/value_objects/member_group_id.dart';
export 'src/domain/value_objects/money.dart';
export 'src/domain/value_objects/nationality.dart';
export 'src/domain/value_objects/phone_number.dart';
export 'src/domain/value_objects/pregnancy_id.dart';
export 'src/domain/value_objects/profile_kind.dart';
export 'src/domain/value_objects/profile_status.dart';
export 'src/domain/value_objects/relationship.dart';
export 'src/domain/value_objects/sex.dart';
export 'src/domain/value_objects/tag.dart';
export 'src/domain/value_objects/unique_id.dart';
export 'src/domain/value_objects/user_id.dart';
export 'src/domain/value_objects/uuid_v7.dart';
export 'src/domain/value_objects/value_object.dart';
export 'src/domain/western_digits.dart';
export 'src/event_bus/event_bus.dart';
export 'src/extensions/type_extensions.dart';
export 'src/flags/feature_flags.dart';
export 'src/flags/posthog_flag_source.dart';
export 'src/flags/static_flag_source.dart';
export 'src/kit/balsm_kit.dart';
export 'src/kit/not_found_screen.dart';
export 'src/kit/shared_widgets.dart';
export 'src/kit/status_screen.dart';
export 'src/kit/theme.dart';
export 'src/localization/core_messages.dart' show coreMessagesOf;
export 'src/localization/country_registry.dart';
export 'src/localization/isolated.dart';
export 'src/localization/localization_util.dart';
export 'src/localization/reference_l10n.dart';
export 'src/localization/translation_catalog.dart';
export 'src/media/media.dart';
export 'src/media/media_app_axes.dart';
export 'src/media/media_choices.dart';
export 'src/media/media_selector.dart';
export 'src/media/media_view.dart';
export 'src/network/api_providers.dart';
export 'src/network/balsm_api_controller.dart';
export 'src/network/connectivity.dart';
export 'src/network/dev_host_interceptor.dart' show DevHostInterceptor;
export 'src/secure_storage/secure_storage_wrapper.dart';
export 'src/secure_storage/web_secure_storage_stub.dart'
    if (dart.library.js_interop) 'src/secure_storage/web_secure_storage.dart';
export 'src/state/provider_retry.dart';
export 'src/sync/outbox_entry.dart';
export 'src/sync/sync_outbox_dao.dart';
export 'src/telemetry/allowlist.dart';
export 'src/telemetry/analytics_consent.dart';
export 'src/telemetry/analytics_logger.dart';
export 'src/telemetry/analytics_route_observer.dart';
export 'src/telemetry/campaign_attribution.dart';
export 'src/telemetry/console_analytics_logger.dart';
export 'src/telemetry/dev_log_analytics_logger.dart';
export 'src/telemetry/event_bus_forwarder.dart';
export 'src/telemetry/feedback_reporter.dart';
export 'src/telemetry/multi_analytics_logger.dart';
export 'src/telemetry/posthog_analytics_logger.dart';
export 'src/telemetry/posthog_init.dart';
export 'src/telemetry/product_events.dart';
export 'src/telemetry/providers.dart';
export 'src/telemetry/sentry_analytics_logger.dart';
export 'src/telemetry/session_replay.dart';
export 'src/telemetry/survey_guard.dart';
export 'src/telemetry/telemetry_scrubber.dart';
export 'src/test_kit/fake_apis.dart';
// Test kit: gated by DEV environment flag.
export 'src/test_kit/fakes.dart' if (dart.library.html) 'src/test_kit/fakes.dart';
export 'src/update/app_update.dart';
export 'src/update/maintenance_notice.dart';
export 'src/web/tab_claim_stub.dart' if (dart.library.js_interop) 'src/web/tab_claim.dart';
// NOT exported: src/test_kit/golden_helpers.dart.
//
// It imports `package:golden_toolkit`, a dev_dependency. Exporting it put a
// dev-only package on this library's public surface, so anything depending on
// `core` without golden_toolkit of its own failed to compile — which the app
// never noticed, because it happens to declare golden_toolkit as a
// dev_dependency too, and its own build resolves that.
//
// The widget previewer is the consumer that does not: its generated scaffold
// depends on `app` by path and inherits no dev_dependencies, so every preview
// died on "Couldn't resolve the package 'golden_toolkit'".
//
// Nothing imports it. Its only symbol, `goldenTest`, has no callers — the
// golden test in this package calls golden_toolkit's `testGoldens` directly.
// Left in place rather than deleted, but it is a candidate for removal.
