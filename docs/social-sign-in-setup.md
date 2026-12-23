# Sign in with Google / Apple — console setup

> **Status: ENABLED, switched by the API, braked by PostHog flags.** The app
> shows a provider when the API offers it (`GET /auth/providers`, see
> [Who sees a button](#who-sees-a-button)) and its PostHog flag
> (`sign_in_apple` / `sign_in_google`) is not explicitly off. Google also needs
> its client ids in the build env. The Apple entitlement is in
> `Runner.entitlements`. The API gate is `SocialSignIn:Enabled`. With it on,
> the API refuses to boot if `Google:ClientId` or `Apple:ClientId` is missing.
>
> **Switching off** (e.g. to stop accruing users):
> 1. Turn the PostHog flag `sign_in_apple` and/or `sign_in_google` off; the
>    button hides on the next flag refresh, with no release. This reaches only
>    patients whose app reads flags: one who opted out of analytics still sees
>    the button.
> 2. Set the GitHub Actions variable `SOCIAL_SIGN_IN_ENABLED` to `false` (or
>    `PROD_SOCIAL_SIGN_IN_ENABLED` for production only) and redeploy the API; it
>    becomes `SocialSignIn__Enabled` in the container. `GET /auth/providers`
>    then answers both off, and every app hides both buttons (on Welcome, the
>    email screen and Account details) the next time it asks: at start or when
>    one of those screens opens; the answer may be cached for up to 5 minutes.
>    At the API this stops **new** accounts only: a `/auth/google` or
>    `/auth/apple` sign-in from a subject that has no Balsm account yet returns
>    404 (the app says sign-in is unavailable and points to email). Users who
>    already signed in with Apple or Google can still sign in at the API, but
>    the app no longer shows them the button, and for many it is their only way
>    in: before switching off, make sure those users have added email &
>    password (Account details → Connected accounts). `/auth/apple/notifications`
>    keeps working, so an Apple user who withdraws consent is still signed
>    out. Leave `Google:ClientId` and `Apple:ClientId` set: without them the
>    existing users are refused too (404) and Apple notifications return 404.
>
> Leave the Apple entitlement in place: removing it only matters if the
> capability is removed from the App ID. An Apple account identifier is scoped
> to the developer team that owns the app, so transferring the app to another
> team changes it and every Apple user needs a migration through Apple.

The code is complete on both sides: `modules/auth` obtains the provider token
natively and posts it to `POST /auth/google` / `POST /auth/apple`, which
validates it (`GoogleOidcValidator` / `AppleOidcValidator` in
`Balsm-API-DotNet`) and mints a Balsm session. What is left is the one-time
console configuration that produces the identifiers both sides validate against.

Every value below is a **public** OAuth identifier, not a secret — client ids
are designed to be shipped inside apps. Nothing here belongs in a secret store.

**Google Cloud project:** `balsm-health` (number 398864750921). The same clients serve Google Drive backup (`drive.appdata`, requested only when backup is turned on).

**macOS:** not offered. `availableSocialProviders` leaves Google out on macOS, because Google sign-in there needs the Keychain Sharing entitlement (`keychain-access-groups` = `$(AppIdentifierPrefix)com.google.GIDSignIn`) and a macOS provisioning profile, which the Mac app does not have, and because App Review 4.8 would need Apple next to it. Add macOS back in that function once both exist.

**Firebase:** not used. Do not add `GoogleService-Info.plist` or `google-services.json` to the app.

**Scope:** Google on iOS and Android; Apple on iOS only. Provider
availability lives in `social_providers.dart`, and the buttons are
`social_sign_in_block.dart` (Welcome and email screens) and
`sign_in_methods_section.dart` (Account details → Connected accounts). The
Apple button is hidden off iOS because the Android web flow needs
a Service ID whose token audience differs from the bundle id the API validates.

## Who sees a button

One rule, `offeredSocialProviders` in `social_providers.dart`, decides for
Welcome, the email screen and Account details alike. A provider shows when all
of these hold:

1. **This build can run it here.** Apple on iOS only; Google on Android, and
   on iOS only with `GOOGLE_IOS_CLIENT_ID`; never on macOS, web, Windows or
   Linux.
2. **The API offers it.** `GET /auth/providers` (anonymous) answers
   `{"data":{"apple":true|false,"google":true|false}}`: a provider is `true`
   when `SocialSignIn:Enabled` is on and its client id is set. The app asks at
   start and whenever Welcome, the email screen or Account details opens, and
   keeps the last answer on the device. Never answered on this device: hidden.
   An API older than the route answers 404: the PostHog flag alone decides,
   and must be on.
3. **Its PostHog flag is not explicitly off.** `sign_in_apple` /
   `sign_in_google` are a rollout brake only: off hides the button; on, or
   unreadable (analytics opted out, flags not loaded yet), follows the API.
4. **On iOS, Google only alongside Apple** (App Review guideline 4.8).

With nothing on offer, Account details shows no Connected accounts section and
does not request the account's sign-in methods.

## Values to fill in

| Setting | Lives in | Becomes |
|---|---|---|
| `GOOGLE_SERVER_CLIENT_ID` | `app/env/balsm/{dev,staging,prod}.json` (tracked; Balsm Pro: `app/env/balsm_pro/*.json`) | Web client `398864750921-cbpq873b9r1pp6gkvc46joalrt7n61uo.apps.googleusercontent.com` |
| `GOOGLE_IOS_CLIENT_ID` | `app/env/balsm/{dev,staging,prod}.json` (tracked; Balsm Pro: `app/env/balsm_pro/*.json`) | iOS client `398864750921-nbusmk3hu7p1ampa9a3td01p2m4e92jo.apps.googleusercontent.com` |
| URL type `com.googleusercontent.apps.398864750921-nbusmk3hu7p1ampa9a3td01p2m4e92jo` | `app/ios/Runner/Info.plist`, `app/macos/Runner/Info.plist` | added — must change if the iOS client is recreated |
| `Google:ClientId` | API `appsettings.Development.json` / `.Local.json`; deployed: GitHub secret `GOOGLE_CLIENT_ID` (`PROD_GOOGLE_CLIENT_ID` overrides for production) | Google **Web** client id |
| `Apple:ClientId` | API `appsettings.*.json`; deployed: GitHub secret `APPLE_CLIENT_ID` (`PROD_APPLE_CLIENT_ID`) | `app.balsm.health` |

The placeholders are empty strings, not `REPLACE_ME`: a placeholder in a URL
scheme is rejected by App Store Connect (error 90158).

## 1. Google Cloud console

<https://console.cloud.google.com> → create or select the Balsm project.

1. **APIs & Services → OAuth consent screen**
   - User type **External**, publish when ready.
   - Scopes: `openid`, `email`, `profile` — nothing else. (Drive backup adds
     `drive.appdata` separately; see *Interaction with Drive backup* below.)
   - While the app is unverified, add every tester under **Test users** or their
     sign-in fails with `access_denied`.

2. **Credentials → Create credentials → OAuth client ID**, three times:

   | Type | Input | Where the output goes |
   |---|---|---|
   | **Web application** | no redirect URIs needed | `GOOGLE_SERVER_CLIENT_ID` **and** the API's `Google:ClientId` |
   | **iOS** | bundle id `app.balsm.health` | `GOOGLE_IOS_CLIENT_ID`, and its *reversed* form into `Info.plist` |
   | **Android** | package name `app.balsm.health` + SHA-1 (below) | nothing to paste — Google matches it by signature at runtime |

   The Web client is the one that matters most: the app passes it to the Google
   SDK as `serverClientId`, so **every** platform mints an ID token whose `aud`
   is the web client id. That is why the API validates a single audience, and
   why Android returns a null `idToken` when it is missing.

3. **Android SHA-1 fingerprints.** Get them with:

   ```bash
   cd app/android && ./gradlew signingReport
   ```

   An Android client holds one SHA-1, so there are three clients, all for
   package `app.balsm.health`:
   - **Play** — the **Google Play app signing** SHA-1, from Play Console →
     *Test and release → Setup → App signing* → *App signing key
     certificate*. Every Play install carries Play's signature, not your
     upload key's: without this client sign-in fails for all real users.
   - **Play, original key** — the app's signing key was upgraded (key
     rotation, e.g. around the app transfer), so Play signs with **two** keys:
     the new one, which Play Console shows (`8E:79:F0:…:3C:09`), counts only on
     Android 17 and later; Android 16 and older, nearly every phone, still
     identify the app by the original key,
     `37:B5:6D:D3:AD:37:CD:45:C9:14:81:9C:DA:46:8D:63:21:3C:64:23`. Each needs
     its own Android client (`balsm-android-play` and
     `balsm-android-play-legacy`). Read both from a Play-installed APK:

     ```bash
     adb shell pm path app.balsm.health          # → package:/data/app/…/base.apk
     adb pull /data/app/…/base.apk /tmp/base.apk
     apksigner verify --print-certs /tmp/base.apk # V3.0 signer = original, V3.2 = new
     ```
   - **Upload** — `AC:EF:89:02:47:07:37:37:5D:80:8B:87:A1:A0:46:FA:F5:FB:53:6E`
     (the upload keystore): direct-install release APKs, AppGallery.
   - **Debug** — `69:53:27:33:60:FC:6B:51:AA:AF:51:D6:16:6A:B6:E2:8E:B9:8D:4C`,
     the team's **shared debug keystore**.

   **Shared debug keystore.** All developers sign debug builds with one
   keystore so one debug client covers everyone. It is kept privately (the
   team's `Safe/Android/debug.keystore`), **never in this repo** — the repo is
   public, and a public debug key would let anyone build an app Google accepts
   as Balsm's debug client. To use it:

   ```bash
   mv ~/.android/debug.keystore ~/.android/debug.keystore.own   # keep yours
   cp <Safe>/Android/debug.keystore ~/.android/debug.keystore
   ```

   Store and key password are Android's default (`android`, alias
   `androiddebugkey`). Valid until 2056.

4. **iOS reversed client id.** The iOS client id `123-abc.apps.googleusercontent.com`
   reverses to `com.googleusercontent.apps.123-abc`. Add it as a second
   `CFBundleURLTypes` entry in `app/ios/Runner/Info.plist`:

   ```xml
   <dict>
     <key>CFBundleTypeRole</key><string>Editor</string>
     <key>CFBundleURLName</key><string>health.balsm.auth.google</string>
     <key>CFBundleURLSchemes</key>
     <array><string>com.googleusercontent.apps.123-abc</string></array>
   </dict>
   ```

   Add the iOS client's `REVERSED_CLIENT_ID` as a URL type only once the real id
   exists; a placeholder must never be committed (App Store Connect error 90158:
   `_` is not allowed in a URL scheme). Google's console
   shows it directly; a downloaded `GoogleService-Info.plist` has it as
   `REVERSED_CLIENT_ID`. The app does not need that plist file — the client ids
   come from the tracked `app/env/<brand>/*.json` files.

## 2. Apple Developer portal

<https://developer.apple.com/account> → **Certificates, Identifiers & Profiles**.

1. **Identifiers** → App ID `app.balsm.health` → tick **Sign in with Apple** →
   *Save*. Leave it as a primary App ID (no grouping needed).
2. The entitlement `com.apple.developer.applesignin` is already in
   `app/ios/Runner/Runner.entitlements`. It signs only once step 1 is done: a
   build carrying it without the capability on the App ID fails provisioning.
   With automatic signing, Xcode regenerates the profile on the next build.
3. The API's `Apple:ClientId` is the **bundle id** `app.balsm.health`: for the
   native iOS flow, that is the `aud` claim Apple puts in the ID token.

**Personal-team signing.** `Runner-Personal.entitlements` deliberately omits the
capability, because free personal-team signing rejects it. Apple sign-in does
not work in personal-team builds (`scripts/ios_personal_signing.sh on`) — use a
paid-team build to test it.

Sign-in itself needs no Service ID, key, or client secret: the native flow
validates the ID token against Apple's public JWKS, which the API fetches and
caches. Account deletion does need a key, to revoke the user's Apple token (see
*Apple token revocation* in section 3).

**Server-to-server notifications.** In the portal, set the notification endpoint
for the App ID to `https://api.balsm.health/auth/apple/notifications`. Consent
revoked and account deleted sign the user out everywhere (unless the event is
older than the user's latest Apple sign-in); email disabled/enabled refresh the
stored email snapshot.

## 3. API configuration

Local and Development read the two ids from `appsettings`. Staging and
Production supply them as environment variables:

```
Google__ClientId=<web client id>.apps.googleusercontent.com
Apple__ClientId=app.balsm.health
```

With `SocialSignIn:Enabled=true`, `AddSharedInfrastructure` throws at startup
when either is missing, so a misconfigured deployment fails to boot instead of
500-ing on the first user's sign-in tap. While the flag is off the audiences are
not required, existing Apple/Google identities still sign in, and a sign-in that
would create an account returns 404; a provider whose client id is missing also
returns 404, for everyone. The three endpoints share a rate limit per client IP
of 20 requests per 10 minutes, counted whatever the flag says.

Apple sign-in sends a per-attempt nonce: its SHA-256 goes to Apple and the raw
value to the API, which compares them. `/auth/apple` returns 401 without it.

### Before deploying and enabling

1. **Email collision check (before the deploy).** The migration
   `KeyEmailIdentitiesOnStableId` keys email identities on a canonical address
   (lowercase; Gmail dots and `+tag` dropped, `googlemail.com` folded into
   `gmail.com`) and **aborts the deploy** if two email identities share one.
   Run this read-only query against production first; it must return no rows:

   ```sql
   SELECT canonical, string_agg(id::text, ', ' ORDER BY id) AS identity_ids
   FROM (
       SELECT id, CASE
           WHEN position('@' IN lower(btrim(email_normalized))) = 0
               THEN lower(btrim(email_normalized))
           WHEN substr(lower(btrim(email_normalized)), position('@' IN lower(btrim(email_normalized))) + 1)
                IN ('gmail.com', 'googlemail.com')
               THEN replace(split_part(split_part(lower(btrim(email_normalized)), '@', 1), '+', 1), '.', '')
                    || '@gmail.com'
           ELSE lower(btrim(email_normalized))
       END AS canonical
       FROM public.user_identities
       WHERE provider = 'email' AND email_normalized IS NOT NULL
   ) c
   GROUP BY canonical
   HAVING count(*) > 1;
   ```

   Any row is two accounts on one mailbox: resolve them by hand (support
   decides which account keeps the address) before deploying.

2. **Proxy hop count (before enabling).** The social endpoints rate-limit per
   client IP (20 requests per 10 minutes), read from `X-Forwarded-For` by
   `UseForwardedHeaders` in `Program.cs`, which trusts one hop (the default
   `ForwardLimit = 1`). Confirm how many proxies append to `X-Forwarded-For`
   in production. Staging and production run behind Traefik on the deploy
   host, which alone is one hop, which is correct. With a CDN in front of the
   host (Cloudflare, for example) there are two: set
   `ForwardLimit = 2`, or key the limit on `CF-Connecting-IP`; otherwise every
   user behind one CDN edge shares that edge's IP and its 20-request budget.

### Apple token revocation

At sign-in the API exchanges the Apple authorization code for a refresh token
and stores it encrypted (AES-256-GCM, with a key HKDF-SHA256-derived
from `DobEncryption:Key`, info `balsm/apple-refresh-token/v1`, so that key must be set and must not be rotated casually).
When an account is purged the token is revoked with Apple, which needs a Sign in
with Apple key from the portal (Keys → Sign in with Apple). Set these in the
API repo's GitHub Actions settings; the staging and production deploy
workflows copy them into the server's `.env` file, and `docker-compose.yml`
maps them to `Apple__TeamId`, `Apple__KeyId`, `Apple__PrivateKey`. A `PROD_`
prefixed name overrides the shared one for production.

| Name | Kind | Value |
|---|---|---|
| `APPLE_TEAM_ID` | variable | 10-character team id |
| `APPLE_KEY_ID` | secret | key id |
| `APPLE_PRIVATE_KEY` | secret | the `.p8` file's base64 body on **one line** (drop the `BEGIN`/`END` lines and line breaks) |
| `SOCIAL_SIGN_IN_ENABLED` | variable | `true` to offer new sign-ups |

The dev API (Azure Web App `Balsm-API-Dev`) reads app settings instead: set
`SocialSignIn__Enabled`, `Google__ClientId`, `Apple__ClientId`, `Apple__TeamId`,
`Apple__KeyId`, `Apple__PrivateKey` there.

A revocation that fails (Apple unreachable, or these secrets missing:
`config_missing`) is recorded as `failed_retrying` on the deletion log, and the
account is kept, auth identities and stored token included, for the next nightly
purge. Five days past the deletion grace period the purge gives up: it records
`failed_final` and erases the account's auth identities, refresh tokens and
account anyway. So set these secrets before the first Apple user can reach the
end of a deletion grace period.

### Account linking

Email identities are keyed on a stable id, and Gmail dot and `+tag` variants are
treated as one address.

## 4. Verify

1. `Google:ClientId` on the API and `GOOGLE_SERVER_CLIENT_ID` in the app are the
   **same** string. A mismatch surfaces as `Google ID token validation failed`
   in the API log and a generic failure in the app.
2. Android: tap Continue with Google. Reaching the account chooser but landing
   on a Google sign-in error means `serverClientId` is unset or the signing
   SHA-1 is not registered: `adb logcat` shows
   `UNREGISTERED_ON_API_CONSOLE` and `[16] Account reauth failed.`, and the
   SHA-1 to register is the installed APK's (`apksigner verify --print-certs`).
3. iOS: the Google flow opens `SFSafariViewController` and returns via the
   reversed-client-id URL scheme. A "safari cannot open the page" style failure
   means the `Info.plist` scheme does not match the iOS client id.
4. First-ever sign-in returns `is_new_user: true` and creates the account under
   the country the app sent — check `user_accounts.country_code` matches the
   country chosen in onboarding.

## Interaction with Drive backup

Sign-in and `packages/core/lib/src/backup/drive_backup_adapter.dart` (the
`drive.appdata` scope) share one native Google session, and both initialise it
through `GoogleSignInGate` (`packages/core/lib/src/backup/google_sign_in_gate.dart`):
google_sign_in 7 allows `initialize` only once, so whichever runs first sets it
up with the flavor's client ids from `FlavorConfig`. `docs/google-drive-backup-setup.md`
still names an older bundle id (`health.balsm.app`; the app is `app.balsm.health`).
