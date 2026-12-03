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
| `sync_records` | Health records |
| `sync_rx` | Prescriptions |
| `sync_meds` | Medications |
| `sync_checkins` | Check-ins |
| `sync_symptoms` | Symptoms |
| `sync_vitals` | Vitals |
| `sync_medical` | Medical profile |
| `sync_appts` | Appointments |

A type syncs only when `sync` **and** its own flag are on. Only the care team
has a sync engine today: turning on any other type's flag does nothing, and the
app will not claim a cloud copy for it.

With care-team sync on, the patient's own switch in Storage & sync still
applies on top. With it off, that switch is hidden and the care team reads
"this device only". Changes made while sync is off are queued and sent when it
is turned back on.

Care-team sync covers a provider's text only. Attached files and links stay on
the device.

## Other flags

| Key | Default | Controls |
|---|---|---|
| `beta_banner` | on | The amber corner ribbon marking the release as a beta ("Beta" / "إطلاق تجريبي"). Turn it off when the app is declared stable. For store screenshots, build with `FEATURE_FLAGS=beta_banner=false`. |
| `mother_child` | off | Mother & Child: family member profiles kept on this phone, the people picker under the Home header that switches every screen to one of them, each member's emergency card, children's vaccinations and growth log, and pregnancy tracking (babies, pregnancy records, birth). Off, the app keeps one profile and the account switcher's session-only family list, exactly as before. |
| `family_link` | off | Family links: in the Add family member sheet, "Scan their QR code" asks someone with their own Balsm account to link; they approve or decline in their own app (pulled on app start, resume, the Family screen and pull-to-refresh — there is no push). Linked people show in Family as read-only, with their emergency card when they choose to share it — sealed so only the other person's phone can open it. Sends the link request, the relation and the device public keys to the server; never a readable card. Needs `mother_child` on as well. Off, nothing is sent and Family is as before. |
| `maintenance` | on | Maintenance mode: the app reads the `maintenance` block of the release manifest (`/version/<brand>.json` on the web host, see `docs/app-update.md`) and `GET /api/v1/maintenance` (anonymous, no patient data), taking the stricter answer, on launch, on resume, every 5 minutes and on "Check again". In read-only maintenance a strip sits above the tab bar and logging, adding, syncing, sharing and sign-in are paused; in a full block only the emergency card and the emergency number stay reachable. Neither source answering never blocks the app. Off, neither is read. |
| `sign_in_apple` | off | Rollout **brake** for Sign in with Apple (iOS only) on Welcome, the email screen and Account details. Whether the button shows is the server's switch, `GET /auth/providers` (see [Social sign-in: who sees a button](social-sign-in-setup.md#who-sees-a-button)); this flag explicitly **off** hides it on the next flag refresh, no release needed. Unreadable (analytics opted out, flags not loaded yet) does **not** hide it. Against an older API without that route (404) the flag alone decides and must be on. |
| `sign_in_google` | off | Rollout brake for Sign in with Google (Android, macOS, iOS), same rule as `sign_in_apple`. Also needs `GOOGLE_SERVER_CLIENT_ID` (and `GOOGLE_IOS_CLIENT_ID` on iOS) in the build; without them the button stays hidden whatever the flag says. On iOS it shows only when Apple shows too (App Review 4.8). |

## Turning a flag on

- **Everyone, remotely:** create a boolean flag with the same key in PostHog
  and roll it out. To sync the care team, both `sync` and `sync_care` must be
  on.
- **One build:** `--dart-define=FEATURE_FLAGS=sync=true,sync_care=true`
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
