/// Sync of chosen kinds of data between the patient's own phones, through
/// their own iCloud or Google Drive (flag `own_cloud_sync`, off by default).
///
/// Its own library, not part of `core.dart`: the names there that start with
/// "Sync" are about Balsm Cloud.
library;

export 'src/own_sync/clock/sync_stamp.dart';
export 'src/own_sync/crypto/join_code.dart';
export 'src/own_sync/crypto/sync_exceptions.dart';
export 'src/own_sync/crypto/sync_join_offer.dart';
export 'src/own_sync/crypto/sync_key_vault.dart';
export 'src/own_sync/crypto/sync_keys.dart';
export 'src/own_sync/crypto/sync_set_header.dart';
export 'src/own_sync/engine/delete_synced_copy.dart';
export 'src/own_sync/engine/found_copy.dart';
export 'src/own_sync/engine/join_claims.dart';
export 'src/own_sync/engine/join_offer.dart';
export 'src/own_sync/engine/join_preview.dart';
export 'src/own_sync/engine/own_sync_engine.dart';
export 'src/own_sync/engine/sync_accounts.dart' show ownSyncInstallation, syncedCopiesInUse;
export 'src/own_sync/engine/sync_files.dart' show SyncFilePlace;
export 'src/own_sync/engine/sync_review.dart';
export 'src/own_sync/engine/sync_run_result.dart';
export 'src/own_sync/engine/sync_watch.dart';
export 'src/own_sync/model/sync_kind.dart';
export 'src/own_sync/own_cloud_sync_flag.dart';
export 'src/own_sync/policy/sync_policy.dart';
export 'src/own_sync/status/file_standing.dart';
export 'src/own_sync/status/record_clouds.dart' show recordClouds;
export 'src/own_sync/status/scope_status.dart';
export 'src/own_sync/status/sync_file_bytes.dart';
export 'src/own_sync/store/cloudkit_sync_store.dart';
export 'src/own_sync/store/drive_sync_store.dart';
export 'src/own_sync/store/memory_sync_store.dart';
export 'src/own_sync/store/sync_store.dart';
export 'src/own_sync/track/file_refs.dart' show kSyncFileLimit, kSyncFileLimitMb;
