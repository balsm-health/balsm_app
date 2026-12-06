# Cloud backup — device test matrix

Run on at least one iPhone (iOS 15 and latest) and two Android phones (one
without a screen lock). Rows marked (A) may be driven through ARTEMIS; record
the trace id in the Notes column. Setup of the consoles:
[../cloud-backup-setup.md](../cloud-backup-setup.md) (release checklist at the
end of that file).

Leave Result / Date / Device empty until the row is run.

| # | Setup | Action | Expected | Result | Date | Device | Notes |
|---|-------|--------|----------|--------|------|--------|-------|
| 1 | iPhone with data, iCloud, no password, backup done | Restore on a new iPhone | Key comes via iCloud Keychain; all rows and files present; Storage breakdown totals match the old phone | | | | |
| 2 (A) | Android with Google device restore at setup, password set | Restore on a new Android | Restores without asking for the password | | | | |
| 3 (A) | Android, new phone skips Google device restore | Restore | Asks for the password, then restores | | | | |
| 4 | iPhone backup on Drive with password | Restore on Android; then repeat Android to iPhone (Drive) | Restores with the password both ways | | | | |
| 5 | iCloud / Drive storage full | Run a backup | `quotaFull` message; the previous backup still restores | | | | |
| 6 | First backup running | Airplane mode at ~50% of files, kill the app, relaunch with network | Resumes and completes; earlier backup intact meanwhile | | | | |
| 7 | Two phones on one backup | Restore onto phone B; on phone A tap "Back up separately" | A shows "used by your other phone"; the separate backup is created and listed on the next restore | | | | |
| 8 | Backup present | Start over / Remove device account, guard sheet, Remove anyway | Backup paused; cloud copy unchanged (restore it on another phone to confirm) | | | | |
| 9 | Backup present | Request deletion; separately cancel within the grace period | Backup gone from the cloud; after cancel a new backup appears | | | | |
| 10 | Phone with low free storage | Start a restore | Free-up message; nothing written | | | | |
| 11 | Flag enabled, backup made, then flag turned off | Open the app | No new backups; "kept · Restore" row works | | | | |
| 12 | Language set to Arabic (RTL) | Walk the Storage sheet, Backup settings, consent, restore flow | Layout mirrored, no overflow, text localized | | | | |
| 13 (A) | Android, backup with key in Block Store | Uninstall, reinstall, sign in, restore | Key recovered from Block Store (deferred from Task 3) | | | | |
| 14 (A) | Android phone without screen lock (key not in Block Store) | Back up with password; restore on a new phone | Password restore required and works | | | | |
| 15 | Android phone without Google Play Services | Open Backup settings | Block Store reported unavailable; no crash; clear message | | | | |
| 16 | Backup on, app closed (Task 11) | Wait for the daily task: Android WorkManager and iOS BGProcessingTask | Both fire and complete a backup | | | | |
| 17 | Background run starts while the app is in the foreground | Use the app / tap Back up now meanwhile | Run lock prevents overlap; no corrupted backup | | | | |
| 18 | App in use (Task 13) | Settings restore while using the app | Closed-DB visibility is correct; data reappears with no crash | | | | |
| 19 | Restore in progress | Kill the app during the file stage; relaunch | "Finish restore" is offered and completes | | | | |
| 20 | Unlock screen on a phone with an existing account | "Start over", then Restore from backup, set a new password | Restore works; the new password unlocks | | | | |
| 21 | Account deletion requested | Confirm via the email link | Backup erased from the cloud | | | | |
| 22 | Backup off with a kept copy | Delete the account | Kept copy deleted from the cloud | | | | |
| 23 | Phone with real data | Open Storage breakdown | Totals match the actual data on the phone | | | | |
