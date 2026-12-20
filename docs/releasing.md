# Releasing

One long-lived branch, `main`, and tags. A tag names a build: which commit,
which version, which channel. There are no `develop` or `qa` branches; QA
approves a tag, and production is that same commit tagged again.

## Channels

| Tag | Channel | Backend | Goes to |
|---|---|---|---|
| `v0.2.0-alpha.N` | alpha | staging | Firebase `alpha-testers` (internal team, QA) |
| `v0.2.0-beta.N` | beta | staging | Firebase `beta-testers` (wider testers) |
| `v0.2.0` | production | prod | Firebase `production`, the stores (uploaded, then submitted for review after its own approval: [Store submission](#store-submission)), app.balsm.health |

`N` counts up from 1 for each version. Releases are tags, never commits:
Promote works out the version from the changelog notes and puts it in the
tag, and the build takes it from there. `version:` in `app/pubspec.yaml`
follows after a production release, through the pull request Promote opens
(step 6 below).

Every push to `main` also builds every platform, to prove it still builds.
It uploads nothing and makes no release: only a release the team starts
does.

## The flow

1. **Merge to `main`.** Each pull request adds a changelog note in
   `changelog.d/` and leaves the version alone (`CODING_STANDARDS.md` §9).
   Unfinished work stays behind a feature flag, so `main` can be released at
   any commit.
2. **Send a build to QA.** Actions → **Promote** → Run workflow, channel
   `alpha`, source `main` (or a commit on it). It works out the version: the
   last production release, raised by the largest change among the notes
   that release did not ship. It tags the commit `v<version>-alpha.<next>`,
   commits nothing, and starts the release build, which uploads to the
   `alpha-testers` group with the notes as its release notes. With no notes
   since the last release it stops.
3. **QA finds a bug:** fix it on `main` with a pull request and its note,
   then promote to alpha again. The fix joins the same version (it is not
   released yet), and the new build is `alpha.<next>`.
4. **Wider testing (optional):** Promote, channel `beta`, source the alpha tag
   QA approved, e.g. `v0.2.0-alpha.3`. Same commit, tagged `v0.2.0-beta.1`.
5. **Release:** Promote, channel `production`, source the approved alpha or
   beta tag. The run waits for a reviewer of the `release-production`
   environment to approve, then tags the same commit `v0.2.0` and starts the
   production build.
6. **Record it:** the production run then opens a pull request into `main`,
   `[Release] <version>: record the changelog`, with the version's section
   in `CHANGELOG.md`, `version:` in `app/pubspec.yaml`, and the notes it
   shipped deleted. Merge it like any other. Nothing waits on it: the next
   release already leaves out the notes this one shipped (it reads them at
   the `v<version>` tag). When the stores serve the version, change its
   heading from `Unreleased` to the date, in a normal pull request.

The production build is compiled again, not copied from the tested one: the
backend URLs are fixed at build time, so the staging build QA had cannot go to
the stores. The code is the same commit. Give the production build a short
check before submitting it for store review.

## Store uploads

Every release tag also sends its build to the three stores, once the GitHub
Release exists (every build of the tag succeeded). The upload itself submits
nothing for review and starts no rollout. For alpha and beta a person
finishes each upload in the store's console; a production tag goes on to
[Store submission](#store-submission). Branch pushes and pull requests never
upload.

| Channel | App Store Connect | Google Play | Huawei AppGallery |
|---|---|---|---|
| alpha | TestFlight build | **internal testing**, released to the track | package on the version being edited |
| beta | TestFlight build | **closed testing (`alpha` track)**, released to the track | package on the version being edited |
| production | TestFlight build | **production, as a draft release** | package on the version being edited |

Alpha and beta builds talk to the staging backend. Keep them to internal
testers in each console; never promote one to production, which Promote
builds again against prod.

The jobs (`testflight`, `google-play`, `appgallery` in `release.yml`) run in
the `release-production` environment, which holds the store secrets
(`docs/ci-secrets.md`): store signing is production. A job whose secrets are
missing warns and passes, as the signing steps do.

**Every store upload waits for approval**, alpha and beta included: a
reviewer of `release-production` approves the waiting store jobs of a run
together (Review deployments). For production this is the second approval:
Promote's let the tag be made, this one lets the finished builds reach the
stores. It also covers a tag pushed by hand, which never went through
Promote.

### What a person still does

- **App Store Connect:** wait for the build to finish processing (an email
  arrives), answer the export-compliance question if asked, and add it to a
  TestFlight group. For production, `submit-app-store` does the rest up to
  review; a person releases the approved version (below).
- **Google Play Console:** alpha and beta reach their testers on their own.
  For production, `submit-google-play` turns the draft into a staged rollout
  and sends it for review; without its approval or secrets, open the draft
  under Production and do the same by hand. While the app has
  never been published, Play accepts only draft releases on every track: the
  alpha and beta uploads fail until the first release is out, or until the
  status in `release.yml` is changed to `draft` for that period.
- **AppGallery Connect:** AppGallery has no testing tracks in this flow, so
  alpha and beta packages replace the package on the draft version; only the
  production one is submitted, by `submit-appgallery` (or by hand: fill in
  what is new on the version information page and submit).

## Store submission

A production tag (`v0.2.0`, never alpha or beta) sends what the upload jobs
put in each store to review. Each store has its own job in `release.yml`,
which runs only if that store's upload job really uploaded:

| Job | What it does | What happens after review |
|---|---|---|
| `submit-app-store` | waits for the build to finish processing, creates (or reuses) App Store version `0.2.0`, sets What's new for `en-US` and `ar-SA`, attaches the build, release type **Manual**, and submits it (`tool/appstore_submit.py`, App Store Connect API) | Apple approves → *Pending Developer Release*: nobody gets it until a person releases it |
| `submit-google-play` | turns the production draft into a **staged rollout** (status `inProgress`, 10% by default) with release notes `en-US` and `ar` (`tool/play_upload.sh --version-code`) | Google reviews it, then it rolls out to that share of users |
| `submit-appgallery` | sets What's new for the English and Arabic languages and submits the version being edited as a **phased release** (10% by default) (`tool/appgallery_submit.sh`) | Huawei approves → it reaches that share of users |

**The approval gate.** All three run in the `store-submission` environment,
which has required reviewers and holds its own copies of the store secrets.
After the uploads, the run waits; a reviewer opens it, reads the **Store
"What's new"** job's summary (the exact text each store will get), checks
the production build, and approves the waiting submit jobs (Review
deployments). Rejecting them leaves everything uploaded and unsubmitted, as
before. This is the third approval of a production release: Promote's makes
the tag, `release-production`'s uploads, this one submits.

**Re-running is harmless.** A version already waiting for review, in review,
approved, live or rolling out is reported as a notice and left alone. A store
whose secrets are missing in `store-submission` is skipped with a notice.

### What's new

`tool/store_whats_new.py` picks the text, and the `store-notes` job checks it
as soon as the tag is known (it fails the run long before anyone approves):

- **English:** `docs/store/whats-new/<version>.en.txt` when it exists,
  otherwise the version's section of `CHANGELOG.md`, one bullet per entry
  without the ticket links. From the changelog, entries that do not fit the
  limit are left out with a warning; write the file to choose them yourself.
- **Arabic:** `docs/store/whats-new/<version>.ar.txt`, **required**: there is
  no Arabic changelog, and a production tag without it fails.

Limits: App Store 4000 characters, Google Play 500, AppGallery 500. A written
file over a limit fails. Write both files in the voice of
`docs/store/listing-copy.md` and merge them before Promote's production run;
the tag's commit is the one read. Check what it will produce:

```
tool/store_whats_new.py --version 0.2.0 --dry-run
```

### Rollout percentage (Google Play)

10% unless told otherwise. To change it, set the `PLAY_ROLLOUT_FRACTION`
variable (a number above 0 and at most 1, e.g. `0.2`) on the
`store-submission` environment, before approving: the job reads it when it
starts. A release run started by hand (Actions → Release → Run workflow → the
tag) can also take `play_rollout_fraction`, which wins over the variable;
that is a whole new run, with new builds. `1` releases to everyone at once. Play refuses a new
staged rollout while the previous version is still rolling out: the job
stops and says so. Complete that rollout (or halt it) in Play Console first,
then re-run the job.

After review, raise the share in Play Console → Production → the release →
**Update rollout** (e.g. 10% → 50% → 100%).

### Phased release (AppGallery)

AppGallery gets the same treatment: `submit-appgallery` submits the version
as a phased release (`releaseType=3`) that starts at 10% of users once Huawei
approves it. To change the share, set the `APPGALLERY_PHASED_PERCENT`
variable (a number above 0 and at most 100, e.g. `20`) on the
`store-submission` environment before approving; `100` submits a full
release. The phase's start time is the moment of submission and its end time
30 days later (`--phased-days`, or `APPGALLERY_PHASED_DAYS` when running the
script by hand).

After approval, in AppGallery Connect → the app → **Version information** →
the released version → **Phased release**:

- **Advance:** **Change** (or **Edit**) the phase and raise the percentage
  (e.g. 10% → 50%), or **Release to all** to finish it.
- **Stop:** **Pause** (suspend) the phase: nobody new gets the version; users
  who already updated keep it. Resume it later, or ship a fixed version.

### Releasing the iOS version after approval

Apple's approval puts the version in *Pending Developer Release*. When you
are ready (usually alongside Play's rollout): App Store Connect → the app →
the version → **Release This Version**. To hold users back further, turn on
*Phased Release for Automatic Updates* on the version before releasing it.

### Halting or rolling back

- **Google Play:** Play Console → Production → the release → **Halt
  rollout**. Users who already updated keep it; nobody new gets it. Resume, or
  ship a fixed build (Play cannot roll back to a lower versionCode: the fix
  goes out as a new, higher build).
- **App Store:** before release, **Remove from review** (while waiting for
  review) or simply do not release; after release, pause a phased release,
  or ship a fix. Apple has no rollback to the previous build.
- **AppGallery:** while in review, cancel the review in AppGallery Connect;
  during the phased release, pause the phase (see
  [Phased release](#phased-release-appgallery)); after a full release,
  publish a fixed version (AppGallery Connect can also take the version off
  sale).

In every store the fix is a new production release: fix on `main`, Promote
alpha, then production.

### Submitting from a Mac

When the jobs cannot run, the same scripts work locally (each has
`--dry-run`, which needs no credentials):

```
tool/store_whats_new.py --version 0.2.0 --out /tmp/notes
ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_PRIVATE_KEY_FILE=AuthKey_….p8 \
  tool/appstore_submit.py --version 0.2.0 --build-number 263371530 \
  --notes en-US=/tmp/notes/appstore.en-US.txt --notes ar-SA=/tmp/notes/appstore.ar-SA.txt
PLAY_SERVICE_ACCOUNT=google-play-upload@balsm-health.iam.gserviceaccount.com \
  tool/play_upload.sh --version-code 263371530 --track production --status inProgress --user-fraction 0.1 \
  --notes en-US=/tmp/notes/play.en-US.txt --notes ar=/tmp/notes/play.ar.txt
HUAWEI_CLIENT_ID=… HUAWEI_CLIENT_SECRET=… HUAWEI_APP_ID=… \
  tool/appgallery_submit.sh --version 0.2.0 --phased-percent 10 \
  --notes-en /tmp/notes/appgallery.en.txt --notes-ar /tmp/notes/appgallery.ar.txt
```

The build number is the one the release run used (its `setup` job prints
it; it is the versionCode on Play), see [Build numbers](#build-numbers).

### Huawei: phones without Google services

Huawei phones sold since 2019 have no Google Mobile Services (GMS). The app
uses no Firebase or FCM SDK (Firebase is used only by CI to hand builds to
testers), and this change adds no HMS SDK. On those phones:

- **Sign in with Google does not work** (`google_sign_in` needs Play
  services). Email sign-in and the offline account still work; Sign in with
  Apple is iOS-only.
- **Google Drive backup does not work**: it signs in through the same Google
  account (`docs/google-drive-backup-setup.md`). The app stays "Local only".
- **Location** (`geolocator`) falls back from the fused provider to Android's
  own location manager: it works, but a first fix can be slower.
- **QR scanning** (`mobile_scanner`) uses the ML Kit model bundled in the
  app, which needs no Play services; check it on a Huawei device before the
  first submission.
- Local reminders, the encrypted on-device data, Sentry and PostHog do not
  depend on Google services.

Check the store listing does not promise Google sign-in or Drive backup to
AppGallery users.

## Releasing from a Mac

When the pipeline cannot release (a runner outage, a broken job, a secret that
will not load), `tool/release_local.sh` builds on your Mac and uploads to the
same places as the store jobs, with the same checks and nothing submitted for
review:

```
tool/release_local.sh alpha --dry-run                 # check config, print the plan
tool/release_local.sh alpha                           # all three stores
tool/release_local.sh beta --stores=play,huawei
```

- **Channel** sets the backend and destination exactly as in CI: alpha and
  beta build against staging, production against prod (Play gets a draft).
- **Build number** is the UTC time as `YYDDDHHMM`, the scheme CI uses (see
  [Build numbers](#build-numbers)); `--build-number=N` overrides it. The
  script reads Play's highest versionCode and refuses a number that is not
  above it. `--skip-build` reuses the number the last build used
  (`dist/local/build-number`).
- **Production** builds only a committed, clean commit tagged `v<version>`
  (Promote makes the tag). Alpha and beta refuse uncommitted changes unless
  `--allow-dirty`, for test builds.
- **Outputs** go to `dist/local/`; `--skip-build` uploads what is there.

Or from VS Code: **Tasks: Run Task** → **Stores: check (dry run)**, **Stores:
build & upload** or **Stores: upload last build**; each asks for the channel,
build number (leave it empty for the default) and stores.

### Prerequisites (once per developer)

- **Group membership**: you are in `store-uploaders@balsm.health`, which may
  impersonate `google-play-upload@` (Service Account Token Creator). Without it
  the script stops with "ask a Workspace admin to add you".
- **gcloud**: installed and signed in with your balsm.health account:
  `gcloud auth login`.
- **Password-manager items**, copied into your own `.env.release` (mode 600;
  keep files outside the repo, prefer `keychain:` / `file:` refs):
  - *App Store Connect API key* (`.p8`, key id, issuer id) →
    `ASC_PRIVATE_KEY_FILE`, `ASC_KEY_ID`, `ASC_ISSUER_ID`.
  - *Apple distribution* (team id, `.p12` and its password, App Store
    `.mobileprovision`) → `APPLE_TEAM_ID`, `APPLE_DIST_CERT_P12`,
    `APPLE_DIST_CERT_PASSWORD`, `APPSTORE_PROFILE`.
  - *Android upload key* (keystore, alias, passwords) → `ANDROID_KEYSTORE`,
    `ANDROID_KEY_ALIAS`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, or
    `ANDROID_KEY_PROPERTIES`. Keystore paths must be absolute, or set
    `ANDROID_KEYSTORE`: a relative `storeFile` in `key.properties` resolves
    against `app/android/`.
  - *Huawei AppGallery API client* → `HUAWEI_CLIENT_ID`,
    `HUAWEI_CLIENT_SECRET`, `HUAWEI_APP_ID`.

**Granting and revoking.** Play access is group membership only: add or remove
the person in Google Admin (Directory → Groups), or

```
gcloud identity groups memberships add --group-email=store-uploaders@balsm.health \
  --member-email=<dev>@balsm.health --billing-project=balsm-health
```

(`memberships delete` revokes). The other stores have no per-person access:
the App Store Connect key and the Huawei secret are shared credentials. When a
developer leaves, remove them from the group, then rotate both (App Store
Connect → Users and Access → Integrations; AppGallery Connect → API key),
update the password-manager items, and update the GitHub environment secrets
(`release-production`, `store-submission`). Rotate the signing material too if
they held it.

Credentials are read from `.env.release` in the checkout:

```
cp .env.release.example .env.release && chmod 600 .env.release
```

It is git-ignored (every `.env*` is, except the examples) and the script
refuses one that is not, or that others can read. `$BALSM_RELEASE_ENV` names
another file instead. It is `KEY=value` lines, never sourced; a value
`keychain:<service>` comes from the login keychain and `file:<path>` from the
first line of a file, so passwords need not sit in the file at all:

| Key | What |
|---|---|
| `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID` | as the CI secrets of the same names |
| `APPLE_DIST_CERT_P12`, `APPLE_DIST_CERT_PASSWORD` | path to the distribution `.p12`, and its password |
| `APPSTORE_PROFILE` | path to the App Store `.mobileprovision` |
| `ASC_PRIVATE_KEY_FILE` | path to `AuthKey_<id>.p8` |
| `ANDROID_KEY_PROPERTIES` | an existing `key.properties` (keystore, alias, passwords); or `ANDROID_KEYSTORE`, `ANDROID_KEY_ALIAS`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD` |
| `PLAY_SERVICE_ACCOUNT` | `google-play-upload@balsm-health.iam.gserviceaccount.com` — keyless: the script impersonates it with your `gcloud auth login`; membership of `store-uploaders@balsm.health` grants that. Required for Play; there is no JSON-key option (the `balsm.health` org policy forbids keys) |
| `HUAWEI_CLIENT_ID`, `HUAWEI_CLIENT_SECRET`, `HUAWEI_APP_ID` | as the CI secrets |
| `CLOUDFLARE_API_TOKEN` | production only: deploys app.balsm.health (`--stores=web`, part of a production release by default) |
| `SHARED_ENV_JSON_FILE` | server list, used when `app/env/shared.json` is missing |

The script leaves nothing behind: the certificate goes into a temporary
keychain it deletes, the profile is installed only for the build (unless it
was already), and `app/android/key.properties` and
`app/ios/signing/appstore.plist` are restored afterwards. Uploads go through
`xcrun altool`, `tool/play_upload.sh` (Play Developer API, curl and openssl)
and `tool/appgallery_upload.sh`.

## Ad-hoc APKs (Build APKs workflow)

Release builds come from `release.yml` only (Promote or a release tag). The
**Build APKs** workflow (`build-apks.yml`) is for everything else: a dev-server
APK to try on a phone, or one build to hand a tester without a release. It
starts only when someone runs it; no push or tag does. It makes GitHub Actions
artifacts and nothing else: no GitHub Release, no Firebase, no store.

Run it from GitHub: **Actions → Build APKs → Run workflow**, pick the branch,
then set:

| Input | What |
|---|---|
| `environments` | `dev` (default), `staging`, `prod`, or a comma list such as `dev,staging` |
| `brand` | the app, `balsm` |

Or from a terminal: `gh workflow run build-apks.yml --ref <branch> -f environments=dev,staging`.

It builds the way the release workflow's Android job does: the server list
from the `SHARED_ENV_JSON` secret (with a warning and the template list when
it is missing), the upload keystore when `ANDROID_KEYSTORE_BASE64` is set
(else the debug key, with a notice), the version from `app/pubspec.yaml`, and
a time-based build number (see [Build numbers](#build-numbers)), the same for
every environment in one run.

Each environment is one artifact, `balsm-<env>-<version>+<build>-apk`, with
`-debugsigned` added when the APK is not signed with the upload key. It holds
`balsm-<env>-<version>+<build>.apk` and its `.sha256`. The run's summary lists
environment, version and build, signing, artifact name and backend. Artifacts
are private to repo members and expire after 14 days.

To install: open the run, download the artifact (needs repo access), unzip it,
check it with `sha256sum -c <apk>.sha256`, and copy the APK to the phone
(`adb install -r <apk>`, or open it on the phone and allow installs from that
source). A debug-signed APK cannot update an install signed with the upload
key (or the other way round): uninstall the old one first, which clears its
data.

## Develop builds on Firebase (CI)

`.github/workflows/firebase-develop.yml` sends a test build to Firebase App
Distribution's **`alpha-testers`** group without a release: the signed
Android APK and the ad-hoc iOS IPA, against the **staging** backend. No store
upload, no tag, no GitHub Release, and `version:` is not raised.

- **On its own:** every push to `develop` that touches the app (`app/`,
  `packages/`, `modules/`, the lockfiles, `bin/`, `tool/build.dart`). A newer
  push cancels the build in flight.
- **By hand:** Actions → *Firebase (develop build)* → Run workflow, pick
  `develop`, a `feat/*` or a `fix/*` branch, optionally add notes for testers.

The notes say it is a develop build and list the branch, commit, version,
build number and the last ten commit subjects. Build numbers use the
[same scheme](#build-numbers) as releases, so testers' phones update between
develop builds and alpha releases in either order. Only signed builds are
sent; without the signing secrets the job fails. Releases still go through
Promote.

## Sending a test build from a Mac (Firebase)

To put a branch in testers' hands without a release, `tool/firebase_local.sh`
builds it on your Mac against the **staging** backend and sends the signed
Android APK and the ad-hoc iOS IPA to Firebase App Distribution. It sends to
`alpha-testers` or `beta-testers` only: no store, never the `production`
group (it refuses `production`).

```
tool/firebase_local.sh alpha --dry-run                     # check the set-up, print the plan
tool/firebase_local.sh alpha                               # Android + iOS → alpha-testers
tool/firebase_local.sh beta --platforms=android --notes="Check the new reminders screen"
tool/firebase_local.sh alpha --skip-build                  # send what dist/local/ holds again
```

| Option | What |
|---|---|
| `alpha` \| `beta` | the tester group: `alpha-testers` or `beta-testers`; both build against staging |
| `--platforms=android,ios` | which apps (default both) |
| `--notes="..."` | added to the release notes |
| `--build-number=N` | override the build number, 1..2100000000 (default: the UTC time, see [Build numbers](#build-numbers)) |
| `--skip-build` | send `dist/local/balsm-<channel>-firebase.apk` / `balsm-<channel>-adhoc.ipa` from an earlier run |
| `--allow-dirty` | build with uncommitted changes (the notes say so) |
| `--dry-run` | checks config and tools and prints the plan and the notes; reads no secret, does not sign in, builds and sends nothing; works without `.env.release` |

Or from VS Code: **Tasks: Run Task** → **Firebase: check (dry run)** or
**Firebase: send test build**; they ask for the group, the platforms and the
notes.

Before anything is sent, the script checks that the APK is signed with the
upload key from `.env.release` (never the debug key) and that the IPA carries
an ad-hoc profile for `app.balsm.health`. The release notes say it is a local
build and name the branch, short commit, uncommitted changes if any, your
`git config user.email`, the time, and your `--notes`.

### Prerequisites (once per developer)

1. **Be in `firebase-uploaders@balsm.health`.** Its members may impersonate
   `firebase-distributor@balsm-health.iam.gserviceaccount.com` (Service Account
   Token Creator), the account that may only distribute builds. Ask a Google
   Workspace admin of balsm.health to add you (Admin console → Directory →
   Groups). There is no key file; nobody needs one.
2. **`gcloud`** (`brew install --cask google-cloud-sdk`), signed in with your
   balsm.health account: `gcloud auth login`.
3. **Android SDK build-tools** (for `apksigner`) and a JDK (`keytool`), as for
   any release build; Xcode for iOS.
4. **`.env.release`** (`cp .env.release.example .env.release && chmod 600
   .env.release`), the same file and `keychain:` / `file:` conventions as
   [Releasing from a Mac](#releasing-from-a-mac). From the shared password
   manager, keep these outside the repo and point the keys at them:

   | Key | Password-manager item |
   |---|---|
   | `ANDROID_KEY_PROPERTIES`, or `ANDROID_KEYSTORE`, `ANDROID_KEY_ALIAS`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD` | Android upload keystore file, its store and key passwords, and the alias |
   | `APPLE_TEAM_ID`, `APPLE_DIST_CERT_P12`, `APPLE_DIST_CERT_PASSWORD` | Apple Distribution certificate `.p12` and its password |
   | `ADHOC_PROFILE` | the ad-hoc provisioning profile (`.mobileprovision`) for `app.balsm.health` |
   | `FIREBASE_SERVICE_ACCOUNT` | preset to `firebase-distributor@…`; leave it |
   | `SHARED_ENV_JSON_FILE` | server list, only if `app/env/shared.json` is missing |

   Only the keys of the platforms you send are needed.
5. **iOS testers' devices** must be in the ad-hoc profile. A new tester
   registers in Firebase (which collects the UDID); someone with Apple
   Developer access adds the device and regenerates the profile, and the new
   profile goes back into the password manager. Until then the app will not
   install on that device.

### Build numbers

Every build, from CI or from a Mac, is numbered by one scheme: the UTC time
as `YYDDDHHMM` (year, day of the year, hour, minute; `263371530` is
3 December 2026, 15:30 UTC). `release.yml`'s `setup` job computes it once per
run and every platform and store of that release uses it (Android
versionCode, iOS build number, Play, TestFlight, AppGallery, Firebase);
`tool/firebase_local.sh` and `tool/release_local.sh` compute it the same way.
There is no separate local range: a tester can move between local and CI
builds in either direction, because whichever was built later has the higher
number. `--build-number=N` overrides it in both scripts (a whole number,
1..2100000000). The version name (`0.8.0`) is the one in `app/pubspec.yaml`.

- **The switch:** builds were numbered by the run number before, so the first
  CI build under this scheme jumps from about 50 to about 263000000. Every
  store accepts that (a build number only has to rise).
- **Limit:** Play's versionCode ceiling is 2100000000. The largest number
  this scheme makes is 993662359 (31 December 2099, 23:59), so it fits until
  2099; in 2100 the year wraps to `00` and the scheme must change.
- **Same minute:** two builds started in the same UTC minute get the same
  number. Play refuses a versionCode it already has (CI's upload fails;
  `tool/release_local.sh` checks Play's highest versionCode first and stops),
  and TestFlight refuses a duplicate build number. Start the second one a
  minute later, or pass `--build-number`.
- **Re-runs:** re-running failed jobs of a Release run keeps its number (the
  `setup` job is not re-run); re-running all jobs makes a new, higher one.

### Troubleshooting

- **"may not act as firebase-distributor@…"**: you are not (yet) in
  `firebase-uploaders@balsm.health`, or gcloud is signed in as another
  account (`gcloud auth list`; `gcloud auth login`). Group changes can take a
  few minutes to apply.
- **"gcloud is not signed in"**: `gcloud auth login`.
- **"… is signed with the debug key" / "not signed with the upload key"**:
  `.env.release` points at the wrong keystore or alias; the APK is not sent.
- **"… is not ad-hoc" / "a development profile"**: `ADHOC_PROFILE` is an App
  Store or development profile; download the ad-hoc one.
- **Xcode: "No signing certificate" / profile does not match**: the `.p12`
  is not the certificate the ad-hoc profile was made with.
- **"upload refused (404 …)"**: App Distribution has not been opened for that
  app in the Firebase console yet (once, by a project owner; docs/ci-secrets.md).
- **"could not distribute to …"**: the group alias does not exist in App
  Distribution → Testers & Groups.
- **A tester cannot install on iOS**: their device is not in the profile (see
  prerequisite 5). **On Android, "App not installed"**: a higher build is
  already on the phone (see Build numbers).

The script leaves nothing behind: the certificate goes into a temporary
keychain it deletes, the profile is installed only for the build (unless it
already was), and `app/android/key.properties` and
`app/ios/signing/adhoc.plist` are put back afterwards. It calls the App
Distribution REST API directly with `curl`, the same requests as
`firebase-tools appdistribution:distribute` in CI, because firebase-tools
cannot use a gcloud-impersonated token without overwriting your
application-default credentials.

## What is checked

Promote checks before it tags, and `release.yml` checks again on every tag,
so a tag pushed by hand is held to the same rules:

- The tag is exactly `vX.Y.Z-alpha.N`, `vX.Y.Z-beta.N` or `vX.Y.Z`. A typo
  such as `v0.2.0-alpa` fails instead of releasing to production.
- A production tag sits on a commit that already has an alpha or beta release
  of the same version that finished (its GitHub Release exists, which happens
  only when every build succeeded), so nothing reaches the stores that testers
  never had.
- Promote only sends commits on `main` (or a `release/**` hotfix branch) to
  testers, never reuses a tag that exists, and refuses an alpha when no
  note is left that the last production release did not ship.

The build number is the UTC time when the release run started
(`YYDDDHHMM`, see [Build numbers](#build-numbers)), so it rises with every
release and the stores never see one twice.

## Hotfixing a released version

Usually not needed: fix on `main` with a note, and release as above. Only
when `main` already holds work that must not ship yet:

```
git switch -c release/0.2.x v0.2.0      # branch from the released tag
git push origin release/0.2.x
# fix with a changelog note, open a PR into release/0.2.x
```

Then Promote alpha with source `release/0.2.x`, and on to production as
above. Bring the fix to `main` with its own pull request, and delete the
branch once a newer release from `main` is live; the tag stays.

## Tagging by hand

Promote is the normal way. If you tag by hand, use the same shapes and let
the checks above catch mistakes:

```
git tag -s v0.2.0-alpha.4 <commit> -m "0.2.0 alpha 4" && git push origin v0.2.0-alpha.4
```

A hand-pushed production tag skips the `release-production` approval, which
only Promote asks for; the checks in `release.yml` still apply. A tag ruleset
(below) narrows hand tagging to its bypass list, but does not close it: those
actors can still create, move or delete release tags.

## Setup (once, repo admin)

- **No branch bypass is needed.** Promote only creates tags and, after a
  production release, a `changelog/v<version>` branch; it never pushes to
  `main`. To let it open the record pull request itself, turn on Settings →
  Actions → General → **Allow GitHub Actions to create and approve pull
  requests**; without it the run links the branch for you to open the pull
  request. A pull request opened by Actions starts no workflows: close and
  reopen it (or push to it) to run CI before merging.
- **Environment `release-production`**: Settings → Environments → New
  environment, add the required reviewers. Without reviewers, production
  promotions run without waiting.
- **Tag ruleset (recommended)**: Settings → Rules → New tag ruleset, target
  `v*`, restrict creations, updates and deletions, with the repository admins
  and the GitHub Actions app as bypass. The Actions bypass is what lets
  Promote create its tag (it uses the workflow's `GITHUB_TOKEN`). Everyone
  else then releases only through Promote; admins can still tag, move or
  delete by hand, so keep that list short.
- **Store secrets**: add them to `release-production`
  (`docs/ci-secrets.md`), and under Deployment branches and tags allow tags
  matching `v*` besides `main` and `release/*`; without the tag rule every
  store job is refused.
- **Environment `store-submission`** (store review): tags `v*` only,
  required reviewers, and copies of the store secrets; Google must also trust
  it for Play. Commands in `docs/ci-secrets.md` → Store submission. Without
  its secrets, production uploads stay unsubmitted, as before.
- **Firebase App Distribution**: the `firebase-distribution` environment
  (tags `v*` only, no reviewers) holds its variables; the Google Cloud and
  Firebase setup, tester groups and signing secrets are in
  `docs/ci-secrets.md` → Firebase App Distribution. Without it, tags still
  release and the job skips with a notice.
