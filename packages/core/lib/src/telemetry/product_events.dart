/// Product-analytics events: what a patient does, never what they recorded.
///
/// One place for every event name, so PostHog funnels, retention and
/// dashboards can rely on them not drifting. Each event's properties use only
/// keys already on `kNonPhiAllowlist` (`category`, `source`, `action`,
/// `result`, `step`, `count`, `duration_ms`, `type`, and for the backup
/// `target`, `size_bucket`, `files_bucket`, `error_class`, `key_source`,
/// `mode`); the scrubber redacts anything else.
///
/// PHI rule: a value says which *kind* of thing happened, never which
/// reading, symptom or condition. `category` is the quick-log group
/// ([ProductCategory]) — "a vital was saved", not "glucose was saved", since
/// which metric a patient tracks can suggest their condition. Check-in steps
/// are positions (`step` index of `count`), not metric ids.
library;

/// Every property key a [ProductEvent] may carry. A test holds this to
/// `kNonPhiAllowlist`, so a new key cannot ship unreviewed: the scrubber would
/// otherwise redact it silently.
const Set<String> kProductEventPropKeys = {
  'category',
  'source',
  'action',
  'result',
  'step',
  'count',
  'duration_ms',
  'type',
  'target',
  'size_bucket',
  'files_bucket',
  'error_class',
  'key_source',
  'mode',
};

/// Event names. Snake case, `<area>_<what happened>`.
abstract final class ProductEvent {
  // ── Quick-log sheet ──────────────────────────────────────────────
  /// The sheet opened. `source`: where from ([ProductSource]).
  static const quickLogOpened = 'quick_log_opened';

  /// A row was opened. `category`.
  static const quickLogItemOpened = 'quick_log_item_opened';

  /// An entry was saved. `category`, `duration_ms` from opening the row.
  static const quickLogSaved = 'quick_log_saved';

  /// Unsaved input was thrown away at the discard prompt. `category`,
  /// `action`: `back` (out of the entry) or `close` (the whole sheet).
  static const quickLogDiscarded = 'quick_log_discarded';

  /// A search finished typing. `result`: `hits` or `empty`; `count`: rows
  /// shown. The query itself is never sent.
  static const quickLogSearched = 'quick_log_searched';

  /// A document shortcut was tapped. `type`: `lab`, `scan` or `report`.
  static const quickLogDocumentTapped = 'quick_log_document_tapped';

  /// The full check-in card was tapped from the sheet.
  static const quickLogFullCheckInTapped = 'quick_log_full_checkin_tapped';

  // ── Full check-in ────────────────────────────────────────────────
  /// The wizard opened. `count`: steps in it.
  static const checkInStarted = 'check_in_started';

  /// A step came on screen. `step`: its index from 0; `count`: steps.
  static const checkInStepViewed = 'check_in_step_viewed';

  /// The check-in was saved. `count`: steps; `duration_ms` from opening.
  static const checkInCompleted = 'check_in_completed';

  /// The wizard closed unsaved. `step`: where it was left; `count`: steps.
  static const checkInAbandoned = 'check_in_abandoned';

  // ── Nearby care ──────────────────────────────────────────────────
  /// The locate button was pressed. `result` ([ProductLocateResult]).
  static const nearbyLocate = 'nearby_locate';

  // ── Encrypted backup ─────────────────────────────────────────────
  // `target` is the cloud: `icloud` or `drive`.
  /// The one-time ask to turn backup on was shown.
  static const backupOfferShown = 'backup_offer_shown';

  /// It was answered no. `result`: [ProductBackupDecline].
  static const backupOfferDeclined = 'backup_offer_declined';

  /// Backup was turned on. `target`.
  static const backupEnabled = 'backup_enabled';

  /// Backup was turned off. `target`, `action`: [ProductBackupStop].
  static const backupDisabled = 'backup_disabled';

  /// The backup moved to another cloud. `target`: the new one.
  static const backupCloudSwitched = 'backup_cloud_switched';

  /// A second cloud gets every backup too. `target`: that cloud.
  static const backupSecondEnabled = 'backup_second_enabled';

  /// The second cloud no longer does. `target`: that cloud.
  static const backupSecondDisabled = 'backup_second_disabled';

  /// `target`, `duration_ms`, `size_bucket`, `files_bucket`.
  static const backupCompleted = 'backup_completed';

  /// `target` (absent when the run did not get that far), `error_class`.
  static const backupFailed = 'backup_failed';

  /// `target`, `result`: [ProductBackupHealth].
  static const backupHealthChecked = 'backup_health_checked';

  /// Looking for backups in a cloud failed. `target`, `error_class`.
  static const restoreSearchFailed = 'restore_search_failed';

  /// `target`, `mode`: `add` or `replace`.
  static const restoreStarted = 'restore_started';

  /// The connection dropped; it carries on later. `target`.
  static const restorePaused = 'restore_paused';

  /// `target`, `mode`, `key_source`.
  static const restoreCompleted = 'restore_completed';

  /// `target`, `mode`, `error_class`.
  static const restoreFailed = 'restore_failed';

  /// Another account's backup was added as a family profile. `target`.
  static const restoreKeptAsFamily = 'restore_kept_as_family';
}

/// How the backup ask was declined, as the `result` property.
abstract final class ProductBackupDecline {
  static const notNow = 'not_now';

  /// Agreed to, then left when the cloud could not be connected.
  static const notConnected = 'not_connected';
}

/// How backup was turned off, as the `action` property.
abstract final class ProductBackupStop {
  /// Stopped; the copy stays in the cloud.
  static const keep = 'keep';

  /// Stopped and the copy deleted.
  static const delete = 'delete';

  /// The cloud was disconnected; the copy stays there.
  static const disconnect = 'disconnect';
}

/// Quick-log groups, as the `category` property.
abstract final class ProductCategory {
  static const vital = 'vital';
  static const wellbeing = 'wellbeing';
  static const symptom = 'symptom';
}

/// Where a flow was opened from, as the `source` property.
abstract final class ProductSource {
  static const tabBar = 'tab_bar';
  static const home = 'home';
  static const quickLog = 'quick_log';

  /// The desktop menu bar or a keyboard command.
  static const menu = 'menu';
}

/// Outcomes of [ProductEvent.nearbyLocate].
abstract final class ProductLocateResult {
  static const found = 'found';
  static const serviceOff = 'service_off';
  static const denied = 'denied';
  static const deniedForever = 'denied_forever';
  static const unavailable = 'unavailable';
}

/// `result` of [ProductEvent.backupHealthChecked].
abstract final class ProductBackupHealth {
  static const restorable = 'restorable';
  static const damaged = 'damaged';
}
