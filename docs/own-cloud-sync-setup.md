# Own-cloud sync: set-up

What has to be true before `own_cloud_sync` can be turned on for anyone. The design is in
[the spec](superpowers/specs/2026-12-27-own-cloud-sync-design.md).

## Google

Sync needs nothing new. It uses the project, client ids and `drive.appdata` scope that backup uses; follow
[cloud-backup-setup.md](cloud-backup-setup.md) first. No new consent screen and no new scope.

Check in the Google Cloud console before patients get it (Google's pages could not be read while this was built):

- **Quotas** of the Drive API for our project, per minute and per user. All Balsm patients share the project's quota.
  The app checks at most every two minutes while it is open.
- **Billing**: whether use above an allowance is charged.

## iCloud

Sync uses the backup's container, `iCloud.app.balsm.health`, and the same capability and entitlement
([cloud-backup-setup.md, section 2](cloud-backup-setup.md#2-cloudkit-iphone)). No new capability, profile or background
mode.

It has one record type of its own, `SyncObject`, in two zones the app makes by itself: `BalsmSync` for the objects and
`BalsmSyncClock` for one record that tells the time in iCloud. Nothing of the backup is touched.

**Development.** In the [CloudKit Console](https://icloud.developer.apple.com), open the container, then
**Development → Schema → Record Types**. `SyncObject` appears after the first sync from a debug build. The first small
sync makes only `tag` and `data`; add what is missing by hand, exactly so:

| Field | Type |
|---|---|
| `tag` | String |
| `data` | Bytes |
| `asset` | Asset |

No index is needed: sync reads changes, it never queries. Remove an index the console added by itself to `tag`, if any.

**Production.** Check that all three fields are there, then **Deploy Schema Changes… → Production**. TestFlight and
App Store builds use Production. Without this step they cannot sync at all; with only two of the fields they fail on
the first large item. A field in Production can never be removed or given another type.

**What the patient's iCloud Keychain does.** The key of the copy is also kept in iCloud Keychain, so another iPhone may
open it without a password. iOS does not tell an app whether Keychain is on. So the app never says that it is, and
advises a password.

## Turning it on

| For | How |
|---|---|
| One phone (dev, staging) | Dev Config → App feature flags: `cloud_backup` and `own_cloud_sync` on |
| One build | `--dart-define=FEATURE_FLAGS=cloud_backup=true,own_cloud_sync=true` |
| Patients | Not before phase 6 of the plan, the approval of the privacy texts and the legal answer (decision 10) |

Turning the flag off stops all sync at once and deletes nothing. What was synced can still be deleted from Storage &
cloud.

## What can sync now

Lab tests; Scans and X-rays; Reports and visit notes; Prescriptions; Vitals and readings, with growth and pregnancy
measurements; Check-ins and symptoms, with their photos; Conditions, allergies and emergency card, with vaccinations and
the pregnancy itself; Medicines and doses; Care team. Files sync with them, up to 25 MB each. Appointments have no screen
in the app and say "Nothing to sync yet". The list is `kOwnSyncKinds` in
`app/lib/balsm_app/own_sync/own_sync.dart`.

On an iPhone to iCloud, Google Drive or both; on Android to Google Drive.

## Before the flag goes on

The rules and texts about medicines need a clinical reviewer: `docs/qa/own-cloud-sync-clinical-review.md`.

- [ ] The [test sheet](qa/own-cloud-sync-test-sheet.md) passed on two Android phones, on an iPhone with an Android
      phone, and its iCloud part on two iPhones.
- [ ] `SyncObject` with its three fields deployed to **Production**, and the iCloud part of the test sheet repeated with
      a **TestFlight** build, which is the first one that uses Production.
- [ ] The privacy texts (`own_sync_texts.dart`) approved in English and Arabic, and the disclosure's version raised so that
      people accept it again.
- [ ] Outside the app: the website's privacy policy, App Store privacy labels, the Play Data safety form.
