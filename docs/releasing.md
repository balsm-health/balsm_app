# Releasing

One long-lived branch, `main`, and tags. A tag names a build: which commit,
which version, which channel. There are no `develop` or `qa` branches; QA
approves a tag, and production is that same commit tagged again.

## Channels

| Tag | Channel | Backend | Goes to |
|---|---|---|---|
| `v0.2.0-alpha.N` | alpha | staging | Firebase `alpha-testers` (internal team, QA) |
| `v0.2.0-beta.N` | beta | staging | Firebase `beta-testers` (wider testers) |
| `v0.2.0` | production | prod | Firebase `production`, the stores (as drafts, see [Store uploads](#store-uploads)), app.balsm.health |

`N` counts up from 1 for each version. The version in a tag is always the
`version:` in `app/pubspec.yaml` at that commit, and only Promote raises it.

Every push to `main` also builds every platform, to prove it still builds.
It uploads nothing and makes no release: only a release the team starts
does.

## The flow

1. **Merge to `main`.** Each pull request adds a changelog note in
   `changelog.d/` and leaves the version alone (`CODING_STANDARDS.md` §9).
   Unfinished work stays behind a feature flag, so `main` can be released at
   any commit.
2. **Send a build to QA.** Actions → **Promote** → Run workflow, channel
   `alpha`, source `main`. It collects the notes into `CHANGELOG.md`, raises
   the version in `app/pubspec.yaml` by the largest change among them (from
   the last production release), and commits that to `main` as
   `[Release] <version>: collect the changelog`. Then it tags that commit
   `v<version>-alpha.<next>` and starts the release build, which uploads to
   the `alpha-testers` group. A commit SHA as the source works only when
   there are no notes left to collect.
3. **QA finds a bug:** fix it on `main` with a pull request and its note,
   then promote to alpha again. The fix joins the same version (it is not
   released yet), and the new build is `alpha.<next>`.
4. **Wider testing (optional):** Promote, channel `beta`, source the alpha tag
   QA approved, e.g. `v0.2.0-alpha.3`. Same commit, tagged `v0.2.0-beta.1`.
5. **Release:** Promote, channel `production`, source the approved alpha or
   beta tag. The run waits for a reviewer of the `release-production`
   environment to approve, then tags the same commit `v0.2.0` and starts the
   production build.
6. **After the stores serve it,** change the version's changelog heading from
   `Unreleased` to the date, in a normal pull request.

The production build is compiled again, not copied from the tested one: the
backend URLs are fixed at build time, so the staging build QA had cannot go to
the stores. The code is the same commit. Give the production build a short
check before submitting it for store review.

## Store uploads

Every release tag also sends its build to the three stores, once the GitHub
Release exists (every build of the tag succeeded). Nothing is submitted for
review and no rollout starts on its own: a person finishes each upload in the
store's console. Branch pushes and pull requests never upload.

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
  TestFlight group. For production, add the build to the App Store version,
  check the listing (`docs/store/listing-copy.md`) and submit for review.
- **Google Play Console:** alpha and beta reach their testers on their own.
  For production, open the draft release under Production, set the rollout
  percentage, add release notes, and send it for review. While the app has
  never been published, Play accepts only draft releases on every track: the
  alpha and beta uploads fail until the first release is out, or until the
  status in `release.yml` is changed to `draft` for that period.
- **AppGallery Connect:** open the app, check the package on the version
  information page, fill in what is new, and submit for review. AppGallery
  has no testing tracks in this flow, so alpha and beta packages replace the
  package on the draft version; only submit the production one.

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
tool/release_local.sh alpha --build-number=61 --dry-run   # check config, print the plan
tool/release_local.sh alpha --build-number=61             # all three stores
tool/release_local.sh beta --build-number=62 --stores=play,huawei
```

- **Channel** sets the backend and destination exactly as in CI: alpha and
  beta build against staging, production against prod (Play gets a draft).
- **Build number** is required and must be above every build already
  uploaded; the script reads Play's highest versionCode and refuses a lower
  one. CI numbers builds with the run number, so after a local release with
  N, a CI release with a run number of N or less is refused by Play: pick N
  just above the latest Release run, or set the next CI run past it.
- **Production** builds only a committed, clean commit tagged `v<version>`
  (Promote makes the tag). Alpha and beta refuse uncommitted changes unless
  `--allow-dirty`, for test builds.
- **Outputs** go to `dist/local/`; `--skip-build` uploads what is there.

Or from VS Code: **Tasks: Run Task** → **Stores: check (dry run)**, **Stores:
build & upload** or **Stores: upload last build**; each asks for the channel,
build number and stores.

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
| `PLAY_SERVICE_ACCOUNT` | `google-play-upload@balsm-health.iam.gserviceaccount.com` — keyless: the script impersonates it with your `gcloud auth login` (you need **Service Account Token Creator** on it). Alternatively `PLAY_SERVICE_ACCOUNT_JSON_FILE`, a JSON key, though the `balsm.health` org policy forbids creating new keys |
| `HUAWEI_CLIENT_ID`, `HUAWEI_CLIENT_SECRET`, `HUAWEI_APP_ID` | as the CI secrets |
| `CLOUDFLARE_API_TOKEN` | production only: deploys app.balsm.health (`--stores=web`, part of a production release by default) |
| `SHARED_ENV_JSON_FILE` | server list, used when `app/env/shared.json` is missing |

The script leaves nothing behind: the certificate goes into a temporary
keychain it deletes, the profile is installed only for the build (unless it
was already), and `app/android/key.properties` and
`app/ios/signing/appstore.plist` are restored afterwards. Uploads go through
`xcrun altool`, `tool/play_upload.sh` (Play Developer API, curl and openssl)
and `tool/appgallery_upload.sh`.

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
| `--build-number=N` | override the build number (local range only, see below) |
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

CI numbers builds with the Release workflow's run number (tens today). Local
test builds use a separate range, **100000000 and up**, so the two never
collide: by default the build number is the UTC time as `YYDDDHHMM` (year,
day of the year, hour, minute; `263371530` is 3 December 2026, 15:30 UTC). It
needs no coordination and every later local build is higher than the earlier
ones, whoever sends it. `--build-number=N` overrides it, within
100000000..2100000000 only. The version name (`0.8.0`) is the one in
`app/pubspec.yaml`.

The trade-off: Android refuses to install a lower versionCode over a higher
one. Once a tester has a local build, **CI alpha/beta builds no longer install
over it on Android**; the next local build does. To go back to CI builds they
uninstall the app first, which deletes what the app keeps on the device (back
up in the app first). Send local builds to testers who know this, and prefer
`alpha-testers`. iOS ad-hoc installs are not known to block a lower build
number, but check on a device before relying on it. The local range never
reaches a store: this script uploads to Firebase only, and CI's numbers stay
far below it.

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
- The version in the tag matches `app/pubspec.yaml` at the commit.
- A production tag sits on a commit that already has an alpha or beta release
  of the same version that finished (its GitHub Release exists, which happens
  only when every build succeeded), so nothing reaches the stores that testers
  never had.
- Promote only sends commits on `main` (or a `release/**` hotfix branch) to
  testers, never reuses a tag that exists, and refuses an alpha of a version
  already released when there are no notes to raise it.

The build number is `release.yml`'s run number, so it rises with every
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

- **Promote commits to `main`**: Settings → Rules → the `main` ruleset →
  Bypass list → add **GitHub Actions** (always allow). Promote pushes the
  collected changelog and raised version straight to the branch; without the
  bypass the ruleset refuses it and Promote stops before tagging. Do the same
  for any `release/**` ruleset. Every workflow with `contents: write` can then
  push to `main`, so keep that permission to Promote and Release.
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
- **Firebase App Distribution**: the `firebase-distribution` environment
  (tags `v*` only, no reviewers) holds its variables; the Google Cloud and
  Firebase setup, tester groups and signing secrets are in
  `docs/ci-secrets.md` → Firebase App Distribution. Without it, tags still
  release and the job skips with a notice.
