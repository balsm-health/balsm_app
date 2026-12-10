# CI/CD Secrets

GitHub Actions secrets consumed by `.github/workflows/ci.yml` and
`release.yml`. **Every signing/Firebase step is guarded** — if a secret or
variable is absent the step is skipped and an *unsigned* artifact is still built, so the
pipeline stays green before these are wired.

Add under **Repo → Settings → Secrets and variables → Actions**.

## Coverage

| Secret | What | How to get |
|---|---|---|
| `CODECOV_TOKEN` | Upload token | codecov.io → add the repo → copy the token |

## Server list (release builds)

| Secret | What |
|---|---|
| `SHARED_ENV_JSON` | Contents of a real `app/env/shared.json` (server list + Sentry DSN + PostHog project token) |

Optional. `release.yml` writes it to `app/env/shared.json` before building;
absent, the tracked `shared.example.json` template is used instead (builds
work, but with placeholder servers, no Sentry DSN and no product analytics —
both keys are empty in the template, which disables each SDK cleanly). CI builds
always use the template.

## Web deploy (app.balsm.health)

| Secret | What | How to get |
|---|---|---|
| `CLOUDFLARE_API_TOKEN` (environment `release-production`) | Lets `release.yml` deploy the `balsm-app-web` Worker | Cloudflare dashboard → My Profile → API Tokens → Create Token → **Edit Cloudflare Workers** template, scoped to the Balsm account and the `balsm.health` zone |

Optional. With it, a production tag (`v1.2.0`, no `-alpha`/`-beta`) builds the
web app for the domain root and deploys it with the Worker and the update
manifests, then smoke-checks the live site. Without it the `deploy-web` job
is skipped and the release still passes; deploy by hand as in
`docs/app-update.md`.

The job runs in the `release-production` environment, so the token is set
there (`gh secret set CLOUDFLARE_API_TOKEN --env release-production`) and each
deploy waits for one of its reviewers. Locally, `tool/release_local.sh
production --stores=web` deploys the same build (docs/releasing.md).

## Android signing (release APK)

| Secret | What |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -i upload-keystore.jks` (the whole file) |
| `ANDROID_KEY_ALIAS` | key alias |
| `ANDROID_KEY_PASSWORD` | key password |
| `ANDROID_STORE_PASSWORD` | keystore password |

Generate a keystore once:

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias upload
base64 -i upload-keystore.jks | pbcopy   # → ANDROID_KEYSTORE_BASE64
```

CI decodes it to `app/android/keystore.jks` and writes `app/android/key.properties`
with `storeFile=../keystore.jks`; `build.gradle.kts` picks it up automatically.
The `../` matters: Gradle resolves `storeFile` from `app/android/app/`, one
folder below where the keystore is written. Neither file is committed
(`.gitignore`).

## iOS signing (IPA)

| Secret | What |
|---|---|
| `APPLE_CERT_P12` | base64 of the distribution `.p12` (cert + private key) |
| `APPLE_CERT_PASSWORD` | password used when exporting the `.p12` |
| `APPLE_PROVISIONING_PROFILE` | base64 of the `.mobileprovision` |
| `APPLE_TEAM_ID` | 10-char Apple Team ID |
| `IOS_EXPORT_METHOD` | `ad-hoc` (default), `development`, or `app-store` |

Ad-hoc distributes to registered device UDIDs (fits Firebase). Use an App
Store Connect distribution cert + a matching profile whose bundle id is
`app.balsm.health`.

## Firebase App Distribution (Android + iOS)

No key. Release tags (alpha, beta, production) send the signed APK and the
ad-hoc IPA to the channel's tester group from the `firebase-distribution` job
in `release.yml`. Like Google Play, it signs in to Google Cloud keylessly
(Workload Identity Federation) and acts as a service account; the
`balsm.health` org policy forbids service-account keys, so there is no
`FIREBASE_SERVICE_ACCOUNT` secret any more.

| Variable (environment `firebase-distribution`) | Value |
|---|---|
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | `projects/398864750921/locations/global/workloadIdentityPools/github/providers/balsm-app` (same as release-production) |
| `GCP_FIREBASE_SERVICE_ACCOUNT` | `firebase-distributor@balsm-health.iam.gserviceaccount.com` |
| `FIREBASE_APP_ID_ANDROID` | Firebase app id of the Android app, e.g. `1:398864750921:android:…` |
| `FIREBASE_APP_ID_IOS` | Firebase app id of the iOS app, e.g. `1:398864750921:ios:…` |

**Status (3 December 2026): done.** The `firebase-distribution` environment
and the four variables above exist; `firebase-distributor@` exists with the
Firebase apps and the tester groups; `firebase-uploaders@balsm.health` may
impersonate `firebase-distributor@` (for `tool/firebase_local.sh`). The steps
below are kept for reference and for setting it up again.

For `tool/release_local.sh` (Play uploads from a Mac), the Google group
`store-uploaders@balsm.health` may impersonate `google-play-upload@` (granted
`roles/iam.serviceAccountTokenCreator`, 3 December 2026).

App ids are not secrets, so they are variables. The job skips a platform with
a notice when its app id is missing, its build failed, or its file is not
signed (no `ANDROID_KEYSTORE_BASE64`; no `APPLE_CERT_P12` /
`APPLE_PROVISIONING_PROFILE`): it never sends the debug-signed APK or the
unsigned iOS zip. Without the two `GCP_*` variables the whole job skips. The
IPA must be **ad-hoc** (`IOS_EXPORT_METHOD` unset or `ad-hoc`) and testers'
devices must be in that profile; Firebase collects the UDIDs when testers
register.

Tester groups (aliases must match exactly): `alpha-testers` (alpha),
`beta-testers` (beta), `production` (production). Release notes name the tag
and link to its GitHub Release and `CHANGELOG.md`; the Release appears once
every build of the tag has finished. Uploads run
`npx firebase-tools@<pinned> appdistribution:distribute`.

### One-time setup

The app itself uses no Firebase SDK; registering the apps only gives App
Distribution somewhere to put builds. Run with an account that owns
`balsm-health` (project number `398864750921`).

1. **Add Firebase to the project and register the apps** (or Firebase
   console → Add project → pick `balsm-health`, then add an Android and an
   Apple app; skip the config-file and SDK steps):

   ```bash
   gcloud services enable firebase.googleapis.com firebaseappdistribution.googleapis.com \
     iamcredentials.googleapis.com sts.googleapis.com --project=balsm-health
   npx firebase-tools@15.36.0 projects:addfirebase balsm-health
   npx firebase-tools@15.36.0 apps:create ANDROID "Balsm" --package-name app.balsm.health --project balsm-health
   npx firebase-tools@15.36.0 apps:create IOS "Balsm" --bundle-id app.balsm.health --project balsm-health
   npx firebase-tools@15.36.0 apps:list --project balsm-health   # → the two app ids
   ```

2. **Tester groups** (or console → App Distribution → Testers & Groups):

   ```bash
   npx firebase-tools@15.36.0 appdistribution:group:create "Alpha testers" alpha-testers --project balsm-health
   npx firebase-tools@15.36.0 appdistribution:group:create "Beta testers" beta-testers --project balsm-health
   npx firebase-tools@15.36.0 appdistribution:group:create "Production" production --project balsm-health
   ```

   In the console, open App Distribution once for each app and accept the
   terms, or the first upload is refused.

3. **Service account** that may only distribute builds:

   ```bash
   gcloud iam service-accounts create firebase-distributor --project=balsm-health \
     --display-name="Firebase App Distribution (GitHub Actions)"
   gcloud projects add-iam-policy-binding balsm-health --condition=None \
     --member=serviceAccount:firebase-distributor@balsm-health.iam.gserviceaccount.com \
     --role=roles/firebaseappdistro.admin
   ```

4. **Let the `firebase-distribution` environment, and only it, act as that
   account.** The provider so far admits only `release-production`, and the
   Play account trusts every token of this repo the provider admits. So the
   provider must also map the environment, each account must trust only its
   own environment, and only then may the condition admit the new one;
   otherwise a `firebase-distribution` job (no reviewers) could upload to
   Google Play. First look at the current mapping, since `update-oidc`
   replaces it whole:

   ```bash
   gcloud iam workload-identity-pools providers describe balsm-app \
     --project=balsm-health --location=global --workload-identity-pool=github \
     --format='yaml(attributeMapping,attributeCondition)'
   ```

   a. Add `attribute.environment` to the mapping (keep every existing entry;
   the ones below are the usual GitHub set):

   ```bash
   gcloud iam workload-identity-pools providers update-oidc balsm-app \
     --project=balsm-health --location=global --workload-identity-pool=github \
     --attribute-mapping="google.subject=assertion.sub,attribute.actor=assertion.actor,attribute.repository=assertion.repository,attribute.repository_owner=assertion.repository_owner,attribute.repository_id=assertion.repository_id,attribute.environment=assertion.environment"
   ```

   b. Narrow the Play account to `release-production`, then remove its
   repo-wide binding:

   ```bash
   POOL=principalSet://iam.googleapis.com/projects/398864750921/locations/global/workloadIdentityPools/github
   gcloud iam service-accounts add-iam-policy-binding \
     google-play-upload@balsm-health.iam.gserviceaccount.com --project=balsm-health \
     --role=roles/iam.workloadIdentityUser --member="$POOL/attribute.environment/release-production"
   gcloud iam service-accounts remove-iam-policy-binding \
     google-play-upload@balsm-health.iam.gserviceaccount.com --project=balsm-health \
     --role=roles/iam.workloadIdentityUser --member="$POOL/attribute.repository_id/1173167451"
   ```

   c. Let `firebase-distribution` act as the Firebase account:

   ```bash
   gcloud iam service-accounts add-iam-policy-binding \
     firebase-distributor@balsm-health.iam.gserviceaccount.com --project=balsm-health \
     --role=roles/iam.workloadIdentityUser --member="$POOL/attribute.environment/firebase-distribution"
   ```

   d. Admit the new environment (the repository check stays, so an
   environment of the same name in another repo gets nothing):

   ```bash
   gcloud iam workload-identity-pools providers update-oidc balsm-app \
     --project=balsm-health --location=global --workload-identity-pool=github \
     --attribute-condition="assertion.repository_id == '1173167451' && (assertion.environment == 'release-production' || assertion.environment == 'firebase-distribution')"
   ```

   IAM changes take a few minutes to apply.

5. **GitHub environment** `firebase-distribution`, deployable from tags `v*`
   (release.yml) and the branches `develop`, `feat/*` and `fix/*`
   (firebase-develop.yml, which only sends to `alpha-testers`), no required
   reviewers (alpha builds go straight to QA), and its variables:

   ```bash
   R=balsm-health/balsm_app
   gh api -X PUT repos/$R/environments/firebase-distribution --input - <<'JSON'
   {"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
   JSON
   gh api -X POST repos/$R/environments/firebase-distribution/deployment-branch-policies -f name='v*' -f type=tag
   for b in develop 'feat/*' 'fix/*'; do
     gh api -X POST repos/$R/environments/firebase-distribution/deployment-branch-policies -f name="$b" -f type=branch
   done
   gh variable set GCP_WORKLOAD_IDENTITY_PROVIDER -R $R --env firebase-distribution \
     --body projects/398864750921/locations/global/workloadIdentityPools/github/providers/balsm-app
   gh variable set GCP_FIREBASE_SERVICE_ACCOUNT -R $R --env firebase-distribution \
     --body firebase-distributor@balsm-health.iam.gserviceaccount.com
   gh variable set FIREBASE_APP_ID_ANDROID -R $R --env firebase-distribution --body '<android app id>'
   gh variable set FIREBASE_APP_ID_IOS -R $R --env firebase-distribution --body '<ios app id>'
   ```

   Then delete the old secrets if they exist: `gh secret delete
   FIREBASE_SERVICE_ACCOUNT -R $R`, and likewise `FIREBASE_APP_ID_ANDROID` and
   `FIREBASE_APP_ID_IOS`.

## Store uploads (environment secrets)

The store jobs in `release.yml` read their secrets from the
**`release-production` environment**, not the repository: **Repo → Settings →
Environments → release-production**, then add each secret there. Store
signing is production, so every upload waits for a reviewer. Each job
warns and passes when its secrets are missing. What each upload does and what
a person finishes in each console: `docs/releasing.md` → Store uploads.

They reuse the repository-level `ANDROID_*` signing secrets above (the AAB
and APK are built in the `android` job) and `SHARED_ENV_JSON`.

### App Store Connect / TestFlight

| Secret | What | Where to create it |
|---|---|---|
| `APPLE_DIST_CERT_P12` | base64 of an **Apple Distribution** certificate + private key, exported as `.p12` (`base64 -i dist.p12 \| pbcopy`) | developer.apple.com → Certificates → + → Apple Distribution; install, then Keychain Access → export as `.p12` |
| `APPLE_DIST_CERT_PASSWORD` | the `.p12` export password | chosen when exporting |
| `APPSTORE_PROVISIONING_PROFILE` | base64 of an **App Store** provisioning profile for `app.balsm.health` signed with that certificate | developer.apple.com → Profiles → + → App Store Connect |
| `APPLE_TEAM_ID` | 10-character Team ID (same value as the repository secret) | developer.apple.com → Membership details |
| `ASC_KEY_ID` | App Store Connect API key id | App Store Connect → Users and Access → Integrations → App Store Connect API → Team Keys → + (role **App Manager**) |
| `ASC_ISSUER_ID` | the issuer id shown above the key list | same page |
| `ASC_PRIVATE_KEY` | the whole `AuthKey_<id>.p8` file, as text | downloaded once when the key is made |

The job builds its own App Store IPA (`balsm ipa-appstore`), imports the
certificate into a temporary keychain that it deletes afterwards, and uploads
with `xcrun altool --upload-app` and the API key. altool ships with Xcode, so
the runner needs no Ruby or fastlane; `notarytool` only notarises software
distributed outside the store and cannot upload to App Store Connect. The app
record must already exist in App Store Connect.

### Google Play

No key. The `google-play` job signs in to Google Cloud keylessly (Workload
Identity Federation) and acts as a service account that Play trusts. Org policy
on `balsm.health` forbids service-account keys, so do not create one. The
scripts accept no key either (`tool/play_upload.sh` takes `PLAY_ACCESS_TOKEN`
or `PLAY_SERVICE_ACCOUNT`, never a JSON key).

The GitHub secret `PLAY_SERVICE_ACCOUNT_JSON` was deleted from
`release-production` on 2026-12-03. It held a key of the deleted old GCP
project, so it was already dead.

| Variable (release-production) | Value |
|---|---|
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | `projects/398864750921/locations/global/workloadIdentityPools/github/providers/balsm-app` |
| `GCP_PLAY_SERVICE_ACCOUNT` | `google-play-upload@balsm-health.iam.gserviceaccount.com` |

Set up once in Google Cloud project `balsm-health`:

- Workload identity pool `github`, OIDC provider `balsm-app` (issuer
  `https://token.actions.githubusercontent.com`), condition
  `assertion.repository_id == '1173167451' && assertion.environment == 'release-production'`
  — only this repo's `release-production` jobs can get a token (Firebase App
  Distribution adds `firebase-distribution`, below).
- The service account grants `roles/iam.workloadIdentityUser` to
  `principalSet://iam.googleapis.com/projects/398864750921/locations/global/workloadIdentityPools/github/attribute.repository_id/1173167451`;
  once Firebase App Distribution is set up, to
  `.../attribute.environment/release-production` instead (see
  [Firebase App Distribution](#firebase-app-distribution-android--ios), step 4).
- **Google Play Android Developer API** enabled.
- Play Console → Users and permissions → invite the service account's email
  with **Release to testing tracks** and **Release to production / manage
  releases** for this app.

Uploaded with `r0adkll/upload-google-play` (pinned to a commit). Package
`app.balsm.health`. Tracks: alpha → `internal`, beta → `alpha` (closed
testing), production → `production` as a **draft**. Play App Signing must be
on and the first AAB uploaded by hand once, so Play knows the upload key.

### Huawei AppGallery

| Secret | What | Where to create it |
|---|---|---|
| `HUAWEI_CLIENT_ID` | AppGallery Connect API client id | AppGallery Connect → Users and permissions → API key → Connect API → Create (project: N/A, role **App administrator**) |
| `HUAWEI_CLIENT_SECRET` | that client's secret | shown with the client id |
| `HUAWEI_APP_ID` | the app's numeric id | AppGallery Connect → My apps → the app → App information |

Uploaded by `tool/appgallery_upload.sh` (bash, curl, python3): token → upload
URL → upload → attach to the app. It never submits for review. Run
`tool/appgallery_upload.sh --file <apk> --dry-run` to see the requests
without network or secrets. The APK is signed with the same upload key as the
Play build; the app record must exist in AppGallery Connect first.

## Store submission (environment `store-submission`)

Production tags submit their store uploads for review in the `submit-*` jobs
of `release.yml` (what they do: `docs/releasing.md` → Store submission).
Those jobs run in their own environment, **`store-submission`**, which needs
required reviewers: approving it is what sends a release to Apple, Google and
Huawei. GitHub environments do not share secrets, so it holds its own copies
of the store credentials. Each job skips with a notice when its secrets are
missing; alpha and beta never reach these jobs.

**Status (3 December 2026): done.** Everything in this section is set up:

- GitHub environment `store-submission` exists, with required reviewer
  `hossameldinmi` and deployments from tags `v*` only.
- Its secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`,
  `HUAWEI_CLIENT_ID`, `HUAWEI_CLIENT_SECRET`, `HUAWEI_APP_ID` and variables
  `GCP_WORKLOAD_IDENTITY_PROVIDER`, `GCP_PLAY_SERVICE_ACCOUNT` are set. The
  optional variables (`PLAY_ROLLOUT_FRACTION`, `APPGALLERY_PHASED_PERCENT`,
  `ASC_CONTENT_RIGHTS`) are not, so the defaults apply.
- Google Cloud: `google-play-upload@` trusts
  `attribute.environment/store-submission`, and the provider's condition
  admits `release-production`, `firebase-distribution` and
  `store-submission`.

The commands below are kept for reference and for setting it up again.

### The environment

```bash
R=balsm-health/balsm_app
gh api -X PUT repos/$R/environments/store-submission --input - <<'JSON'
{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true},
 "reviewers": [{"type": "User", "id": <reviewer user id>}], "prevent_self_review": false}
JSON
gh api -X POST repos/$R/environments/store-submission/deployment-branch-policies -f name='v*' -f type=tag
```

(Or Settings → Environments → New environment `store-submission` → Required
reviewers; Deployment branches and tags → Selected → add tag rule `v*`.)
`gh api users/<login> --jq .id` gives a reviewer's id.

### Secrets and variables

| Name | Kind | Value |
|---|---|---|
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` | secrets | same as in `release-production` (the App Store Connect API key, role **App Manager**) |
| `HUAWEI_CLIENT_ID`, `HUAWEI_CLIENT_SECRET`, `HUAWEI_APP_ID` | secrets | same as in `release-production` |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | variable | `projects/398864750921/locations/global/workloadIdentityPools/github/providers/balsm-app` |
| `GCP_PLAY_SERVICE_ACCOUNT` | variable | `google-play-upload@balsm-health.iam.gserviceaccount.com` |
| `PLAY_ROLLOUT_FRACTION` | variable, optional | share of Play users for the staged rollout, `0 < f <= 1`; default `0.1` |
| `APPGALLERY_PHASED_PERCENT` | variable, optional | share of AppGallery users the phased release starts at, in percent, `0 < p <= 100`; default `10`; `100` is a full release |
| `ASC_CONTENT_RIGHTS` | variable, optional | `DOES_NOT_USE_THIRD_PARTY_CONTENT` or `USES_THIRD_PARTY_CONTENT`; read only when the app has no content-rights answer in App Store Connect yet (the job stops and names this variable then) |

```bash
for s in ASC_KEY_ID ASC_ISSUER_ID HUAWEI_CLIENT_ID HUAWEI_CLIENT_SECRET HUAWEI_APP_ID; do
  gh secret set $s -R $R --env store-submission      # paste the value
done
gh secret set ASC_PRIVATE_KEY -R $R --env store-submission < AuthKey_<id>.p8
gh variable set GCP_WORKLOAD_IDENTITY_PROVIDER -R $R --env store-submission \
  --body projects/398864750921/locations/global/workloadIdentityPools/github/providers/balsm-app
gh variable set GCP_PLAY_SERVICE_ACCOUNT -R $R --env store-submission \
  --body google-play-upload@balsm-health.iam.gserviceaccount.com
```

Export compliance is not a setting: `submit-app-store` answers it from
`ITSAppUsesNonExemptEncryption` in `app/ios/Runner/Info.plist` (false today)
when a build has no answer, and stops if the key is missing or true.

### Google: let `store-submission` act as the Play account

`submit-google-play` signs in keylessly like `google-play`, asking for a
short-lived access token (scope `androidpublisher`) for
`google-play-upload@`. Google refuses it until the provider admits the
`store-submission` environment and the account trusts it. Run these once in
project `balsm-health` (after the Firebase steps above, which add
`attribute.environment` to the mapping and narrow the Play account to
`release-production`). Check the current condition first, since
`update-oidc` replaces it whole:

```bash
gcloud iam workload-identity-pools providers describe balsm-app \
  --project=balsm-health --location=global --workload-identity-pool=github \
  --format='yaml(attributeMapping,attributeCondition)'
```

1. Let `store-submission` act as the Play account (it must never be able to
   act as the Firebase one, so no repo-wide binding):

   ```bash
   POOL=principalSet://iam.googleapis.com/projects/398864750921/locations/global/workloadIdentityPools/github
   gcloud iam service-accounts add-iam-policy-binding \
     google-play-upload@balsm-health.iam.gserviceaccount.com --project=balsm-health \
     --role=roles/iam.workloadIdentityUser --member="$POOL/attribute.environment/store-submission"
   ```

2. Admit the environment in the provider (keep every environment already
   there):

   ```bash
   gcloud iam workload-identity-pools providers update-oidc balsm-app \
     --project=balsm-health --location=global --workload-identity-pool=github \
     --attribute-condition="assertion.repository_id == '1173167451' && (assertion.environment == 'release-production' || assertion.environment == 'firebase-distribution' || assertion.environment == 'store-submission')"
   ```

`roles/iam.workloadIdentityUser` covers minting the access token; no
Token Creator role is needed. The Play Console permissions the account
already has (**Release to production / manage releases**) cover starting a
staged rollout. If Play's *Managed publishing* is on, approved changes wait
until someone publishes them in Play Console.

## Channel → tag cheatsheet

Release with the **Promote** workflow (Actions → Promote), which picks the tag
for you; the full flow is in `docs/releasing.md`. The tags it makes:

```
v1.2.0-alpha.N   # alpha       (staging backend, alpha-testers)
v1.2.0-beta.N    # beta        (staging backend, beta-testers)
v1.2.0           # production  (prod backend), only on a commit already
                 #             tagged alpha or beta
```

Branch pushes build every platform too, but upload no artifacts, make no
release, send nothing to Firebase and deploy nothing:

```
git push origin main            # builds against the prod backend
git push origin release/1.0     # builds against the staging backend
```

A newer push to the same branch cancels the build still running for it.
