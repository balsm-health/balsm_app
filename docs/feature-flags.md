# Feature flags

A feature flag is a named on/off switch the app reads at run time, so a feature
can be turned on or off without shipping a build.

The app does not know which tool serves the flags. PostHog is wired today;
Firebase Remote Config, Branch or a JSON file on our own server can be added or
swapped in by writing one small class.

## How a flag gets its value

First one that answers wins:

1. **Dev Config override** — dev and staging builds only. Production ignores
   overrides, including one left on disk.
2. **Sources, in order** — today PostHog, then the build's `FEATURE_FLAGS`
   define. The answers are remembered on the device, so a launch with no
   network uses the last known values.
3. **The flag's fallback** — written in the code next to the flag.

Reading a flag never waits for the network. Sources are asked again on launch,
each time the app returns to the foreground, and when the patient changes their
analytics choice. A source that is unreachable changes nothing.

## The sync flags

All off by default, so nothing syncs until someone turns it on.

| Key | Controls |
|---|---|
| `sync` | Master switch. Off stops every type below. |
| `sync_care` | Care team |
| `sync_records` | Medical records: lab tests, scans and reports |
| `sync_rx` | Prescriptions |
| `sync_meds` | Medicines and doses |
| `sync_checkins` | Check-ins and symptoms |
| `sync_vitals` | Vitals and readings |
| `sync_medical` | Conditions, allergies and emergency card |
| `sync_appts` | Appointments |

`sync_symptoms` is obsolete: symptoms are logged with the check-ins, so they are
one kind of data now and `sync_checkins` covers both. The app no longer reads
the key; a value left in a flag tool or on a device is ignored.

**None of these does anything today.** Balsm Cloud is not open yet: every type,
the care team included, stays on the device and in the patient's own iCloud or
Google Drive backup (`DataCategorySync.hasSyncEngine` in `flags.dart`). The app
shows Balsm Cloud as "Coming soon" whatever the flags say. The rest of this
section describes the care team's engine for when it opens.

A type syncs only when `sync` **and** its own flag are on. 

With care-team sync on, the patient's own switch in Storage & sync still
applies on top. With it off, that switch is hidden and the care team reads
"this device only". Changes made while sync is off are queued and sent when it
is turned back on.

Care-team sync covers a provider's text only. Attached files and links stay on
the device.

## Other flags

| Key | Default | Controls |
|---|---|---|
| `account_delete_now` | off | Dev-flavor builds only: "Delete now (dev)" on the account-deletion confirm screen erases the account at once (`POST /deletion/immediate`), signs out and returns to Welcome. The server must also allow it (`Deletion:AllowImmediate`, 404 otherwise). Staging and prod builds never show it, whatever the flag says. |
| `beta_banner` | on | The amber corner ribbon marking the release as a beta ("Beta" / "إطلاق تجريبي"). Turn it off when the app is declared stable. For store screenshots, build with `FEATURE_FLAGS=beta_banner=false`. |
| `mother_child` | off | Mother & Child: family member profiles kept on this phone, the people picker under the Home header that switches every screen to one of them, each member's emergency card, children's vaccinations and growth log, and pregnancy tracking (babies, pregnancy records, birth). Off, the app keeps one profile and the account switcher's session-only family list, exactly as before. |
| `cloud_backup` | off | Encrypted backup of the whole phone to the patient's own iCloud or Google Drive. Off, no backup runs and its screens are hidden; an existing backup stays restorable. See [cloud-backup-setup.md](cloud-backup-setup.md). |
| `own_cloud_sync` | off | Sync of the chosen kinds of data between the patient's own phones through their own Google Drive or iCloud. Takes effect only with `cloud_backup` on, never on the web. Has nothing to do with `sync` and `sync_*`, which are about Balsm Cloud. Off, nothing syncs and nothing is deleted; a copy made before can still be deleted from Storage & cloud. On, several privacy texts change to mention the patient's cloud, and the rules for doses logged on two phones apply. **Do not turn it on for patients before the privacy texts are approved.** See [own-cloud-sync-setup.md](own-cloud-sync-setup.md). |
| `own_cloud_sync_push` | off | iCloud tells an iPhone at once that another phone synced. Takes effect only with `own_cloud_sync` on. Needs Apple's push capability, which the app does not have: until then turning it on does nothing. Sync works the same without it. See [own-cloud-sync-setup.md](own-cloud-sync-setup.md#silent-push-not-set-up). |
| `family_link` | off | Family links: in the Add family member sheet, "Scan their QR code" asks someone with their own Balsm account to link; they approve or decline in their own app (pulled on app start, resume, the Family screen and pull-to-refresh — there is no push). Linked people show in Family as read-only, with their emergency card when they choose to share it — sealed so only the other person's phone can open it. Sends the link request, the relation and the device public keys to the server; never a readable card. Needs `mother_child` on as well. Off, nothing is sent and Family is as before. |
| `maintenance` | on | Maintenance mode: the app reads the `maintenance` block of the release manifest (`/version/<brand>.json` on the web host, see `docs/app-update.md`) and `GET /api/v1/maintenance` (anonymous, no patient data), taking the stricter answer, on launch, on resume, every 5 minutes and on "Check again". In read-only maintenance a strip sits above the tab bar and logging, adding, syncing, sharing and sign-in are paused; in a full block only the emergency card and the emergency number stay reachable. Neither source answering never blocks the app. Off, neither is read. |
| `sign_in_apple` | off | Rollout **brake** for Sign in with Apple (iOS only) on Welcome, the email screen and Account details. Whether the button shows is the server's switch, `GET /auth/providers` (see [Social sign-in: who sees a button](social-sign-in-setup.md#who-sees-a-button)); this flag explicitly **off** hides it on the next flag refresh, no release needed. Unreadable (analytics opted out, flags not loaded yet) does **not** hide it. Against an older API without that route (404) the flag alone decides and must be on. |
| `sign_in_google` | off | Rollout brake for Sign in with Google (Android, macOS, iOS), same rule as `sign_in_apple`. Also needs `GOOGLE_SERVER_CLIENT_ID` (and `GOOGLE_IOS_CLIENT_ID` on iOS) in the build; without them the button stays hidden whatever the flag says. On iOS it shows only when Apple shows too (App Review 4.8). |

## Turning a flag on

- **Everyone, remotely:** create a boolean flag with the same key in PostHog
  and roll it out. `sync` and the `sync_*` flags do nothing today, `sync_care`
  included: Balsm Cloud is not open yet, so no kind of data has a sync engine
  (`DataCategory.hasSyncEngine` is false).
- **One build:** `--dart-define=FEATURE_FLAGS=cloud_backup=true,mother_child=true`
- **One device (dev/staging):** Dev Config → App feature flags. A tap cycles
  forced on → forced off → back to normal.

### PostHog and consent

Asking PostHog for flags sends it the device's analytics id. A patient who
opted out of analytics is therefore never asked about, and gets fallbacks (or
the build define). The same is true of the web build, which carries no PostHog
at all. A feature that must reach those users needs a source that does not
depend on analytics consent. Sign in with Apple and Google are such features: the server decides
(`GET /auth/providers`) and their flags only brake, so an unreadable flag does
not hide them.

### Targeting a build

The app sets two person properties for flag evaluation (build metadata only,
nothing about the patient): `flavor` (`dev` | `staging` | `prod`) and `brand`
(`balsm` | `balsm_pro`). They are set on launch and again after sign-out, and
flags are reloaded each time. Use them in a PostHog flag's release conditions.

Current rules:

- `sign_in_apple`, `sign_in_google`: `flavor` in [`dev`, `staging`]
- `account_delete_now`: `flavor` = `dev`

Builds older than this change do not send the properties, so they never match
a rule that requires one. As above, a patient who opted out is never asked.

## Adding a flag for a new feature

In `app/lib/balsm_app/flags.dart`:

```dart
static const newThing = FeatureFlag('new_thing', fallback: false, label: 'New thing');
```

Add it to `AppFlags.all`, then read it:

```dart
if (flags.isOn(AppFlags.newThing)) { ... }
```

`flags` is `ref.watch(featureFlagsProvider)`, or `AppScope.of(context).flags`
in the patient app's screens, which rebuild when a flag changes.

Keys use letters, digits and underscores only. Choose the fallback that is safe
on a device that has never been online.

## Adding or swapping a tool

Implement `FeatureFlagSource` (`packages/core/lib/src/flags/`):

```dart
class RemoteConfigFlagSource implements FeatureFlagSource {
  @override
  String get name => 'remote_config';

  @override
  Future<void> refresh() => FirebaseRemoteConfig.instance.fetchAndActivate();

  @override
  Future<bool?> read(String key) async {
    final v = FirebaseRemoteConfig.instance.getValue(key);
    return v.source == ValueSource.valueStatic ? null : v.asBool();
  }
}
```

Return `null` from `read` when the tool has no value for the key, so the next
source or the fallback decides. Then add it to the `sources` list in
`app/lib/brands/balsm/main_balsm.dart`. Order is priority. Nothing else
changes.

## Session replay (support only)

PostHog session replay (screen recording) is **off by default**. A patient
turns it on only when Balsm support asks them to, so support can watch a
problem happen. Balsm holds health data, so the rules are strict.

### What the app does

- **Profile → Privacy & data → "Share screen recordings"** is the consent.
  Default off. It is stored as an expiry time (`telemetry.supportReplayUntil`)
  and **switches itself off 7 days** after it was turned on: the first launch
  after that clears it. The old `telemetry.replayEnabled` (a yes to recording
  the sign-in screens, from 0.8.0/0.9.0) is deleted on launch and does not
  carry over.
- `buildPostHogConfig` (`packages/core/lib/src/telemetry/posthog_init.dart`)
  sets `PostHogConfig.sessionReplay = true` only when that consent is on and
  unexpired **and** analytics consent is on. Otherwise the native recorder is
  never created. This is the only gate that works: with `sessionReplay = true`
  the native iOS/Android recorder starts at `setup`, before any Dart code runs,
  and `$snapshot` events do not pass through `beforeSend`.
- When on: all text, images, custom paint and platform views are masked,
  native screens are not captured, and touches are not recorded. The app
  root is wrapped in `PostHogWidget` (the SDK reads the config when the widget
  mounts, so it must be mounted after `setup`, which it is).
- **Turning it on takes effect on the next app start.** The row then says
  "Restart Balsm to start recording". Re-running `Posthog().setup()` at runtime
  was not used: `PostHogWidget` only picks up `sessionReplay` when it mounts, so
  a live re-setup would need the app root rebuilt, and a restart is simpler to
  reason about.
- **Turning it off stops the recording at once** (`stopSessionRecording()`,
  which both native SDKs honour unconditionally), and so does switching
  analytics off (`SupportReplayStopper`). A stopped recording does not restart
  until the next app start.
- The app sends the person property `replay_support_consent` (`true`/`false`)
  for flag evaluation with `brand` and `flavor` (`applyFlagTargetingProperties`):
  at launch (only with analytics consent), when the switch changes, and after
  sign-out. It is sent with the `/flags` request only, never as `$set`.
- There is no per-screen pause. The previous design recorded only the sign-in
  screens (`SessionReplayGate`), but the app's route state only knows
  top-level routes (the whole signed-in app is one route), so it could not
  pause on health screens, and a support recording needs those screens.
  Masking is the protection.

### What a recording carries

- **Person:** an online account is identified with its opaque Balsm user id
  (UUID) on sign-in (`PostHogAnalyticsLogger.setUser` → `Posthog().identify`),
  so its recordings are on that person. Never email, phone, name or health
  data. A device-only account is not identified and stays anonymous; find it
  by its support code.
- **Device, OS, app version:** added by the native SDK to every event of the
  session, `$snapshot` included: `$app_version`, `$app_build`,
  `$device_manufacturer`, `$device_model`, `$os_name`, `$os_version`
  (`PostHogContext.swift` in posthog-ios, `PostHogAndroidContext.kt` in
  posthog-android). The app adds nothing for these.
- **Build:** `brand` and `flavor` super properties (`postHogBuildProperties`),
  registered on every launch.
- **Support recording:** on a recording launch only, three more super
  properties: `support_recording: true`, `support_recording_expires_at` (ISO
  8601, UTC) and `support_code`. They are removed when the recording stops,
  and on the next launch that does not record (super properties persist
  natively).
- **Support code:** 8 random characters (no 0/O/1/I/L), made when the switch
  is turned on and kept for its 7 days; it is not derived from any id. Privacy
  & data shows it under the switch with a copy button, so the patient can send
  it to support. All three keys are on `kNonPhiAllowlist`, and a test checks
  that.

### How support finds a recording

In PostHog → Session replay, filter by:

- the event property `support_code` = the code the patient sent (works for
  device-only accounts too), or
- the person / distinct id = the patient's Balsm user id, for an online
  account,

and narrow with `support_recording = true`, `flavor`, `brand` and
`$app_version`.

### How support enables it

1. Ask the patient to open **Profile → Privacy & data** (the app's settings), turn on **Share
   screen recordings** (analytics must be on too), then close and reopen
   Balsm.
2. In PostHog, the project's session recording must be **on** with the
   **linked flag** `session_replay_support`. That flag's release condition:
   person property `replay_support_consent` = `true`, 100% of matching users.
   No other condition may let a user match without the property.
3. Keep **Capture console logs** and **Capture network requests** off in the
   project's replay settings. The app also turns logcat and native network
   capture off in the SDK.
4. Ask the patient for the support code shown under the switch.
5. The patient's recording stops by itself after 7 days, or when they turn
   the switch off.

### Before switching project recording on

Turning on project recording also reaches app builds older than this change
(0.8.0 and 0.9.0 ship `sessionReplay = true` with a sign-in-screens gate).
They never send `replay_support_consent`, so they are safe **only if** the
native SDK honours the linked flag. Checked in the source of the SDKs those
builds bundle (`posthog_flutter` 5.50.7, `posthog-ios` 3.85.3 pinned in
`Package.resolved`, `posthog-android` `[3.71.0, 4.0.0)`):

- iOS `PostHogRemoteConfig.isRecordingActive`: with a `linkedFlag` set,
  recording is active only if that flag's value is `true` (or a variant);
  a missing flag disables it. `startSessionRecording` and the replay
  integration refuse to record while `isSessionReplayFlagActive()` is false.
- Android `PostHogRemoteConfig.isRecordingActive` (core 6.49.1, and
  android-v3.71.0, the lowest version the range allows): the same rule;
  `startSessionReplay` and the replay integration check
  `isSessionReplayFlagActive()`.
- `setPersonPropertiesForFlags` stores the property locally and sends it only
  with the `/flags` request, so it never reaches a person on the server where
  an old build could pick it up.

So old builds should not record. This is a reading of the SDK source, not a
test: before switching recording on in production, switch it on in the
**staging** project and confirm with a 0.9.0 build (with "Share screen
recordings" on) that no recording appears. Until that is done, or until no
0.8.0/0.9.0 installs remain, leave project recording **off**.
