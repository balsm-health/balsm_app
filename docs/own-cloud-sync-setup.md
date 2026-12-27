# Own-cloud sync: set-up

What has to be true before `own_cloud_sync` can be turned on for anyone. The design is in
[the spec](superpowers/specs/2026-12-27-own-cloud-sync-design.md).

## Google

Nothing new. Sync uses the project, client ids and `drive.appdata` scope that backup uses; follow
[cloud-backup-setup.md](cloud-backup-setup.md) first. No new consent screen and no new scope.

Check in the Google Cloud console before patients get it (Google's pages could not be read while this was built):

- **Quotas** of the Drive API for our project, per minute and per user. All Balsm patients share the project's quota.
  The app checks at most every two minutes while it is open.
- **Billing**: whether use above an allowance is charged.

## Turning it on

| For | How |
|---|---|
| One phone (dev, staging) | Dev Config → App feature flags: `cloud_backup` and `own_cloud_sync` on |
| One build | `--dart-define=FEATURE_FLAGS=cloud_backup=true,own_cloud_sync=true` |
| Patients | Not before phase 6 of the plan, the approval of the privacy texts and the legal answer (decision 10) |

Turning the flag off stops all sync at once and deletes nothing. What was synced can still be deleted from Storage &
sync.

## What can sync now

Care team (without its attached files) and Conditions, allergies and emergency card, with vaccinations and the
pregnancy itself. The other kinds say "Can't sync yet". The list is `kOwnSyncKinds` in
`app/lib/balsm_app/own_sync/own_sync.dart`.

## Before the flag goes on

- The [test sheet](qa/own-cloud-sync-test-sheet.md) passed on two Android phones, and on an iPhone with an Android phone.
- The privacy texts (`own_sync_texts.dart`) approved in English and Arabic, and the disclosure's version raised so that
  people accept it again.
- Outside the app: the website's privacy policy, App Store privacy labels, the Play Data safety form.
