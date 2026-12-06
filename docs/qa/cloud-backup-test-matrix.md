# Cloud backup — device test matrix

Run on at least one iPhone (iOS 15 and latest) and two Android phones (one
without a screen lock). Rows marked (A) may be driven through ARTEMIS; record
the trace id in the Notes column. Console setup:
[../cloud-backup-setup.md](../cloud-backup-setup.md) (release checklist at the
end of that file).

Leave Result / Date / Device empty until the row is run. A row passes only when
every observable in its Expected cell holds.

| # | Setup | Action | Expected | Result | Date | Device | Notes |
|---|-------|--------|----------|--------|------|--------|-------|
| 1 | iPhone with data, iCloud, no password, backup done. Before wiping, record the old phone's Storage breakdown totals (per category) | Restore on a new iPhone | No password prompt (key arrives via iCloud Keychain); all rows and vault files present; new phone's Storage breakdown totals equal the recorded ones | | | | |
| 2 (A) | Android with Google device restore at setup, password set | Restore on a new Android | Restores without asking for the password; data present | | | | |
| 3 (A) | Android backup with password; new phone skips Google device restore | Restore | Password prompt appears; correct password restores, wrong one is rejected | | | | |
| 4a | iPhone backup on Drive with password | Restore on an Android phone | Password prompt; restore completes; data present | | | | |
| 4b | Android backup on Drive with password | Restore on an iPhone (Drive) | Password prompt; restore completes; data present | | | | |
| 5 | Fill the cloud quota: iCloud, upload junk until Settings → iCloud shows 0 free; Drive, fill the account's Google storage to 100% | Run a backup | The storage-full message (`quotaFull`) is shown on the backup status; the previous backup still restores on another phone | | | | |
| 6 | First backup running | Airplane mode at ~50% of files, kill the app, relaunch with network | Backup resumes and completes (badge "Synced"); the earlier backup stayed restorable meanwhile | | | | |
| 7 | Two phones on one backup | Restore onto phone B; on phone A tap "Back up separately" | A first shows "used by your other phone"; after "Back up separately" a second backup exists and is listed on the next restore | | | | |
| 8 | Backup present | Start over / Remove device account; guard sheet appears; Remove anyway | Backup paused; cloud copy unchanged (restore it on another phone to confirm) | | | | |
| 9a | Backup present | Request account deletion | Backup erased from the cloud (iCloud Manage Storage / Drive Manage apps no longer list Balsm data) | | | | |
| 9b | Backup present | Request deletion, then cancel within the grace period | After cancelling, the next backup run succeeds and a new backup appears (cloud shows Balsm data again) | | | | |
| 10 | Simulate low free storage (fill the phone until under ~100 MB free, or an emulator with a tiny data partition) | Start a restore | Free-up-space message is shown; nothing written (app storage in OS Settings unchanged) | | | | |
| 11 | Flag enabled, backup made, then flag turned off | Open the app | No new backups run; the "kept · Restore" row is shown and a restore from it works | | | | |
| 12 | Language set to Arabic (RTL) | Walk each screen and tick it: Storage sheet, Backup settings, consent, restore flow, password sheet | Per screen: layout mirrored, no overflow or clipping, all text localized | | | | |
| 13 (A) | Android, backup done with the key in Block Store | Uninstall, reinstall, sign in, restore | Restore succeeds without a password prompt (key recovered from Block Store) | | | | |
| 14 (A) | Android phone with no screen lock (verify in Settings → Security that none is set); backup with password | Restore on a new phone | Key is not in Block Store; password prompt appears and the password restores | | | | |
| 15 | Android phone without Google Play Services | Open Backup settings and turn backup on | Backup works via Drive and requires setting a password; no Block Store copy of the key is made; no crash | | | | |
| 16 | Backup on, app closed, phone idle on charger and Wi-Fi | Android: wait one day (or trigger the WorkManager job). iOS: force it from Xcode with `e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"health.balsm.backup.daily"]` | Android WorkManager and iOS BGProcessingTask both run; "Last backup" in Backup settings shows a new timestamp after the wait window | | | | |
| 17 | Background backup starts while the app is in the foreground | Tap Back up now meanwhile | Back up now shows in-progress or skipped, not an error; badge reads "Synced" afterwards; a restore on another phone succeeds (backup not corrupted) | | | | |
| 18 | App in use with a screen open | Run Settings → restore while using the app | After restore the open screen shows the restored data; no error dialog or crash | | | | |
| 19 | Restore in progress | Kill the app during the file stage; relaunch | "Finish restore" is offered and completes; data present | | | | |
| 20 | Unlock screen on a phone with an existing account | "Start over", then Restore from backup, set a new password | Restore completes; the new password unlocks the app | | | | |
| 21 | Account deletion requested | Confirm via the email link | Backup erased from the cloud (as in 9a) | | | | |
| 22 | Backup off with a kept copy in the cloud | Delete the account | Kept copy deleted from the cloud | | | | |
| 23 | Phone with real data | Open Storage breakdown; compare with OS Settings → Storage for Balsm | Total within 10% of the OS figure; a row is present for every category (database, vault files, backup) | | | | |
