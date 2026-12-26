# Cloud backup: design vs app, side by side

Design renders (Android board, light): `design-ref/`. App captures: `design-check/`, taken on an Android phone
(Samsung SM-A175F) from the dev flavor debug build with the `cloud_backup` flag on, by
`app/.maestro/cloud_backup/design-check-{en,ar}.yaml`, `design-check-guard.yaml` and
`design-check-restore-password.yaml` (fake device-only account, no server). Checklist with every difference:
[`docs/qa/cloud-backup-design-diff.md`](../../cloud-backup-design-diff.md).

Sample data is not a difference (names, sizes, dates, devices, category counts, sync state per category). The
note column lists what is still different on purpose (`[~]`), with its checklist id.

| Screen | Design en | App en | Design ar | App ar | Note |
|---|---|---|---|---|---|
| Storage & sync (top) | ![](design-ref/en-storage-sync-hub.png) | ![](design-check/en-storage-sync-hub.png) | ![](design-ref/ar-storage-sync-hub.png) | ![](design-check/ar-storage-sync-hub.png) | D10: `· sync available` shows only when the care-team mirror is on for the account (state). D14 [~]: Restore subtitle kept, restore can replace data. D56 [~]: violet is the app token #724DD0, board #8350DE |
| Storage & sync (space) | (same frame) | ![](design-check/en-storage-sync-hub-2.png) | (same frame) | ![](design-check/ar-storage-sync-hub-2.png) | D11 fixed: category bar drawn. D12 [~]: no `Sync all`, nothing syncs per category |
| Storage & sync (sync list, Restore) | (same frame) | ![](design-check/en-storage-sync-hub-3.png) | (same frame) | ![](design-check/ar-storage-sync-hub-3.png) | Device + Google Drive vs This device only is state |
| Google Drive | ![](design-ref/en-cloud-gdrive.png) | ![](design-check/en-cloud-gdrive.png) | ![](design-ref/ar-cloud-gdrive.png) | ![](design-check/ar-cloud-gdrive.png) | D19 [~]: no account email exposed. D20 [~]: no Automatic backup row, the scheduler decides |
| Google Drive (space, stop/delete) | (same frame) | ![](design-check/en-cloud-gdrive-2.png) | (same frame) | ![](design-check/ar-cloud-gdrive-2.png) | D23 [~]: backup size known only as a whole, no per-category legend. D24 [~]: no email; bar drawn from Google's numbers |
| Balsm Cloud | no design frame | ![](design-check/en-cloud-balsm-cloud.png) | no design frame | ![](design-check/ar-cloud-balsm-cloud.png) | D29: coming soon only; needs a design frame |
| Disconnect sheet | ![](design-ref/en-disconnect-sheet.png) | ![](design-check/en-disconnect-sheet.png) | ![](design-ref/ar-disconnect-sheet.png) | ![](design-check/ar-disconnect-sheet.png) | matches |
| Backup ask | ![](design-ref/en-consent-sheet.png) | ![](design-check/en-consent-sheet.png) | ![](design-ref/ar-consent-sheet.png) | ![](design-check/ar-consent-sheet.png) | matches |
| Where should your backup go | ![](design-ref/en-consent-where.png) | ![](design-check/en-consent-where.png) | ![](design-ref/ar-consent-where.png) | ![](design-check/ar-consent-where.png) | D34 [~]: round Back (second page of one route). D35 [~]: reinstall-needs-password sentences kept (safety). D36 [~]: no Google account known before Google's picker |
| Backup password (empty) | ![](design-ref/en-1.4-password-required.png) | ![](design-check/en-backup-password-sheet.png) | ![](design-ref/ar-1.4-password-required.png) | ![](design-check/ar-backup-password-sheet.png) | design 1.4 is drawn filled; a bottom sheet in the app (Cancel under it) |
| Backup password (filled) | ![](design-ref/en-backup-password-sheet-filled.png) | ![](design-check/en-backup-password-sheet-filled.png) | ![](design-ref/ar-backup-password-sheet-filled.png) | ![](design-check/ar-backup-password-sheet-filled.png) | D54 fixed: sheet follows the app accent. D55 fixed: display-face title |
| Restore: choose a backup | ![](design-ref/en-restore-choose-backup.png) | ![](design-check/en-restore-choose-backup.png) | ![](design-ref/ar-restore-choose-backup.png) | ![](design-check/ar-restore-choose-backup.png) | D44: several backups in Drive show the radio list (no design for it). D45 [~]: no name before the backup is unlocked |
| Restore: password | ![](design-ref/en-restore-password.png) | ![](design-check/en-restore-password.png) | ![](design-ref/ar-restore-password.png) | ![](design-check/ar-restore-password.png) | D45 [~]: `Your backup`, no name. D49 [~]: round Back (pushed route) |
| Restore: replace this phone's data | no design frame | ![](design-check/en-restore-replace.png) | no design frame | ![](design-check/ar-restore-replace.png) | D50: sheet in the 2.5 language; copy needs design |
| Restore: everything's back | ![](design-ref/en-restore-finish.png) | ![](design-check/en-restore-finish.png) | ![](design-ref/ar-restore-finish.png) | ![](design-check/ar-restore-finish.png) | D52 [~]: no counts of what came back (the restore result carries none) |
| Removing an account (guard) | ![](design-ref/en-removal-guard-sheet.png) | ![](design-check/en-removal-guard-sheet.png) | ![](design-ref/ar-removal-guard-sheet.png) | ![](design-check/ar-removal-guard-sheet.png) | D53 [~]: no name in the title, no count of changes since the backup |
