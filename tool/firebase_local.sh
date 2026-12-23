#!/usr/bin/env bash
# Builds a TEST build on this Mac and sends it to Firebase App Distribution:
# the signed Android APK and the ad-hoc iOS IPA, against the staging backend,
# to the alpha or beta tester group. Nothing goes to a store, and never to the
# `production` group. See docs/releasing.md → Sending a test build from a Mac.
#
#   tool/firebase_local.sh <alpha|beta> [options]
#
#   --platforms=android,ios   which apps (default: both)
#   --notes="..."             added to the release notes
#   --build-number=N          override the build number, 1..2100000000
#                             (default: the pubspec build plus one, as CI
#                             numbers it)
#   --skip-build              send what dist/local/ already holds
#   --allow-dirty             build with uncommitted changes
#   --dry-run                 check the set-up and print the plan; reads no
#                             secret, signs in to nothing, builds and sends
#                             nothing (works without .env.release)
#
# Channel → backend and Firebase group:
#   alpha   staging   alpha-testers
#   beta    staging   beta-testers
#
# Sign-in is keyless: your `gcloud auth login` impersonates
# firebase-distributor@balsm-health.iam.gserviceaccount.com, which only members
# of firebase-uploaders@balsm.health may do. No key file is ever used.
#
# Signing material comes from .env.release (or $BALSM_RELEASE_ENV), the same
# file and conventions as tool/release_local.sh: mode 600, KEY=value lines,
# never sourced; `keychain:<service>` and `file:<path>` values. The
# distribution certificate goes into a temporary keychain deleted at the end,
# the ad-hoc profile is installed only for the build, and key.properties and
# ios/signing/adhoc.plist are restored afterwards.
#
# Firebase is called through its REST API (the same requests as
# `firebase-tools appdistribution:distribute`, which CI uses) because
# firebase-tools cannot take a gcloud-impersonated access token without
# rewriting your application-default credentials.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

die() { echo "firebase: error: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }
note() { echo "    $*"; }

# Public identifiers (not secrets); docs/ci-secrets.md → Firebase App Distribution.
PROJECT_NUMBER=398864750921
APP_ID_ANDROID="1:398864750921:android:b81324ce9c4c2d648ba298"
APP_ID_IOS="1:398864750921:ios:20dd594aa1a15c2e8ba298"
DEFAULT_SA=firebase-distributor@balsm-health.iam.gserviceaccount.com
UPLOADERS_GROUP=firebase-uploaders@balsm.health
BUNDLE_ID=app.balsm.health
API=https://firebaseappdistribution.googleapis.com
# Build numbers: the pubspec build plus one, as CI (release.yml → setup) and
# tool/release_local.sh number them.
MAX_BUILD_NUMBER=2100000000   # Play's versionCode ceiling, kept for the APK

CHANNEL=""
PLATFORMS="android,ios"
NOTES=""
BUILD_NUMBER=""
SKIP_BUILD=false
ALLOW_DIRTY=false
DRY_RUN=false
for arg in "$@"; do
  case "$arg" in
    alpha|beta) CHANNEL="$arg" ;;
    production) die "production is CI only: local builds go to alpha-testers or beta-testers" ;;
    --platforms=*) PLATFORMS="${arg#*=}" ;;
    --notes=*) NOTES="${arg#*=}" ;;
    --build-number=*) BUILD_NUMBER="${arg#*=}" ;;
    --skip-build) SKIP_BUILD=true ;;
    --allow-dirty) ALLOW_DIRTY=true ;;
    --dry-run) DRY_RUN=true ;;
    -h|--help) sed -n '2,39p' "$0"; exit 0 ;;
    *) die "unknown argument: $arg (see --help)" ;;
  esac
done
[ -n "$CHANNEL" ] || die "name the channel: alpha or beta (see --help)"
case "$CHANNEL" in
  alpha) GROUP=alpha-testers ;;
  beta)  GROUP=beta-testers ;;
esac
ENVF=staging
has() { case ",$PLATFORMS," in *",$1,"*) return 0 ;; *) return 1 ;; esac; }
[ -n "$PLATFORMS" ] || die "--platforms is empty"
for p in ${PLATFORMS//,/ }; do case "$p" in android|ios) ;; *) die "unknown platform: $p (android, ios)" ;; esac; done
if has ios && [ "$(uname)" != Darwin ]; then die "iOS needs macOS"; fi

if [ -z "$BUILD_NUMBER" ]; then
  PUBSPEC_BUILD="$(sed -n 's/^version: *[0-9.]*[+]\([0-9][0-9]*\).*/\1/p' app/pubspec.yaml)"
  [ -n "$PUBSPEC_BUILD" ] || die "no MAJOR.MINOR.PATCH+BUILD version in app/pubspec.yaml"
  BUILD_NUMBER=$((PUBSPEC_BUILD + 1))
fi
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]{0,9}$ ]] && [ "$BUILD_NUMBER" -le "$MAX_BUILD_NUMBER" ] \
  || die "--build-number must be a whole number above 0 and at most $MAX_BUILD_NUMBER, not '$BUILD_NUMBER'"
BUILD_NAME="$(sed -n 's/^version: *\([0-9][0-9.]*\).*/\1/p' app/pubspec.yaml)"
[ -n "$BUILD_NAME" ] || die "no version in app/pubspec.yaml"
DIST="$ROOT/dist/local"
APK="$DIST/balsm-$CHANNEL-firebase.apk"
IPA="$DIST/balsm-$CHANNEL-adhoc.ipa"

# ── Config ────────────────────────────────────────────────────────────────
# Same file and value conventions as tool/release_local.sh; keep in step.
CONFIG="${BALSM_RELEASE_ENV:-$ROOT/.env.release}"
PROBLEMS=()
# A dry run lists what is wrong and carries on; a real run stops at the first.
problem() { if $DRY_RUN; then PROBLEMS+=("$*"); else die "$*"; fi; }
HAVE_CONFIG=false
if [ ! -f "$CONFIG" ]; then
  problem "no credentials file: cp .env.release.example .env.release, chmod 600 it and fill it in"
else
  HAVE_CONFIG=true
  case "$(cd "$(dirname "$CONFIG")" && pwd)/" in
    "$ROOT"/*) git check-ignore -q "$CONFIG" || die "$CONFIG is inside the repo but not git-ignored; it must never be committed" ;;
  esac
  [ "$(stat -f '%Lp' "$CONFIG")" = 600 ] || problem "$CONFIG must be readable by you only: chmod 600 '$CONFIG'"
fi
# The value as written, unresolved (empty when the file is missing).
raw() {
  $HAVE_CONFIG || return 0
  local v
  v="$(sed -n "s/^$1=//p" "$CONFIG" | tail -1)"
  v="${v%\"}"; v="${v#\"}"; v="${v%\'}"; v="${v#\'}"
  printf '%s' "$v"
}
# The value resolved: keychain:<service>, file:<path>, or plain (~ expanded).
cfg() {
  local v; v="$(raw "$1")"
  case "$v" in
    keychain:*) security find-generic-password -s "${v#keychain:}" -w 2>/dev/null || die "$1: keychain item '${v#keychain:}' not found" ;;
    file:*) local f="${v#file:}"; f="${f/#\~/$HOME}"; [ -f "$f" ] || die "$1: $f does not exist"; head -1 "$f" | tr -d '\r\n' ;;
    *) printf '%s' "${v/#\~/$HOME}" ;;
  esac
}
need() { local v; v="$(cfg "$1")"; [ -n "$v" ] || die "$1 is not set in $CONFIG"; printf '%s' "$v"; }
need_file() { local v; v="$(need "$1")"; [ -f "$v" ] || die "$1: $v does not exist"; printf '%s' "$v"; }
# Dry run: a key is set (and, for a plain path, the file exists), without
# reading any secret.
check_set() { # <key> [path]
  local v; v="$(raw "$1")"
  if [ -z "$v" ]; then problem "$1 is not set"; return; fi
  if [ "${2:-}" = path ]; then
    case "$v" in keychain:*|file:*) ;; *) [ -f "${v/#\~/$HOME}" ] || problem "$1: ${v/#\~/$HOME} does not exist" ;; esac
  fi
}
# Android: ANDROID_KEY_PROPERTIES (an existing key.properties) fills in
# whichever ANDROID_* keys are left out, as in release_local.sh.
KEYPROPS_SRC="$(raw ANDROID_KEY_PROPERTIES)"; KEYPROPS_SRC="${KEYPROPS_SRC/#\~/$HOME}"
kp() { [ -n "$KEYPROPS_SRC" ] || return 0; [ -f "$KEYPROPS_SRC" ] || die "ANDROID_KEY_PROPERTIES: $KEYPROPS_SRC does not exist"
  sed -n "s/^$1=//p" "$KEYPROPS_SRC" | tail -1 | tr -d '\r\n'; }
android_cfg() { # <config key> <key.properties key>
  local v; v="$(cfg "$1")"
  if [ -z "$v" ]; then
    v="$(kp "$2")"
    if [ "$2" = storeFile ] && [ -n "$v" ] && [ "${v#/}" = "$v" ]; then
      local d; d="$(dirname "$KEYPROPS_SRC")"
      if [ -f "$d/$v" ]; then v="$d/$v"; else v="$d/$(basename "$v")"; fi
    fi
  fi
  [ -n "$v" ] || die "$1 is not set in $CONFIG (nor in ANDROID_KEY_PROPERTIES)"
  printf '%s' "$v"
}

step "Checking $CONFIG"
SA="$(raw FIREBASE_SERVICE_ACCOUNT)"; SA="${SA:-$DEFAULT_SA}"
note "Firebase: $SA → group $GROUP"
if $DRY_RUN; then
  if has android; then
    if [ -n "$KEYPROPS_SRC" ]; then
      [ -f "$KEYPROPS_SRC" ] || problem "ANDROID_KEY_PROPERTIES: $KEYPROPS_SRC does not exist"
    else
      check_set ANDROID_KEYSTORE path; check_set ANDROID_KEY_ALIAS
      check_set ANDROID_STORE_PASSWORD; check_set ANDROID_KEY_PASSWORD
    fi
  fi
  if has ios; then
    check_set APPLE_TEAM_ID; check_set APPLE_DIST_CERT_P12 path
    check_set APPLE_DIST_CERT_PASSWORD; check_set ADHOC_PROFILE path
  fi
  if ! $SKIP_BUILD && [ ! -f app/env/shared.json ]; then check_set SHARED_ENV_JSON_FILE path; fi
else
  if has android; then
    KEYSTORE="$(android_cfg ANDROID_KEYSTORE storeFile)"
    [ -f "$KEYSTORE" ] || die "ANDROID_KEYSTORE: $KEYSTORE does not exist"
    ANDROID_KEY_ALIAS="$(android_cfg ANDROID_KEY_ALIAS keyAlias)"
    ANDROID_STORE_PASSWORD="$(android_cfg ANDROID_STORE_PASSWORD storePassword)"
    ANDROID_KEY_PASSWORD="$(android_cfg ANDROID_KEY_PASSWORD keyPassword)"
    note "Android: keystore $(basename "$KEYSTORE"), alias $ANDROID_KEY_ALIAS"
  fi
  if has ios && ! $SKIP_BUILD; then
    APPLE_TEAM_ID="$(need APPLE_TEAM_ID)"
    P12="$(need_file APPLE_DIST_CERT_P12)"
    P12_PASSWORD="$(need APPLE_DIST_CERT_PASSWORD)"
    PROFILE="$(need_file ADHOC_PROFILE)"
    note "iOS: team $APPLE_TEAM_ID, profile $(basename "$PROFILE")"
  fi
  SHARED_ENV="$(cfg SHARED_ENV_JSON_FILE)"
fi

# ── Tools ─────────────────────────────────────────────────────────────────
for t in curl python3 git; do command -v "$t" >/dev/null || problem "$t is required"; done
command -v gcloud >/dev/null || problem "gcloud is required: brew install --cask google-cloud-sdk, then gcloud auth login"
APKSIGNER=""
if has android; then
  for sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk"; do
    [ -n "$sdk" ] && [ -d "$sdk/build-tools" ] || continue
    APKSIGNER="$(find "$sdk/build-tools" -maxdepth 2 -name apksigner -type f 2>/dev/null | sort -V | tail -1)"
    [ -n "$APKSIGNER" ] && break
  done
  [ -n "$APKSIGNER" ] || problem "apksigner not found (Android SDK build-tools); set ANDROID_HOME"
  command -v keytool >/dev/null || problem "keytool not found (a JDK)"
fi
ACCOUNT=""
if command -v gcloud >/dev/null; then
  ACCOUNT="$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null | head -1)"
  [ -n "$ACCOUNT" ] || problem "gcloud is not signed in: gcloud auth login (your @balsm.health account)"
fi

# ── Source ────────────────────────────────────────────────────────────────
step "Source"
BRANCH="$(git rev-parse --abbrev-ref HEAD)"
COMMIT="$(git rev-parse --short HEAD)"
DIRTY="$(git status --porcelain --untracked-files=no)"
UPLOADER="$(git config user.email || true)"
note "branch $BRANCH, commit $COMMIT, version $BUILD_NAME, build $BUILD_NUMBER → $ENVF backend"
if [ -n "$DIRTY" ] && ! $SKIP_BUILD; then
  $ALLOW_DIRTY || problem "uncommitted changes (commit them, or pass --allow-dirty)"
  note "warning: building with uncommitted changes (the release notes say so)"
fi
[ -n "$UPLOADER" ] || problem "git config user.email is not set (the release notes name the uploader)"

# Release notes: what testers see in the Firebase app.
NOTES_TEXT="Local test build (not CI) — $CHANNEL, staging backend
Branch: $BRANCH @ $COMMIT$([ -n "$DIRTY" ] && echo ' + uncommitted changes')
Version: $BUILD_NAME$($SKIP_BUILD || echo " (build $BUILD_NUMBER)")
Sent by: ${UPLOADER:-unknown} on $(date -u '+%Y-%m-%d %H:%M UTC')"
[ -n "$NOTES" ] && NOTES_TEXT="$NOTES_TEXT

$NOTES"

if $DRY_RUN; then
  step "Plan (dry run)"
  if ! $SKIP_BUILD; then
    has android && note "build  bin/balsm apk balsm $ENVF --build-name=$BUILD_NAME --build-number=$BUILD_NUMBER → $(basename "$APK")"
    has ios && note "build  bin/balsm ipa balsm $ENVF --build-name=$BUILD_NAME --build-number=$BUILD_NUMBER (ad-hoc) → $(basename "$IPA")"
  fi
  has android && note "check  APK signed with the upload key (apksigner), not the debug key"
  has ios && note "check  IPA carries an ad-hoc profile for $BUNDLE_ID"
  note "auth   gcloud auth print-access-token --impersonate-service-account=$SA (as ${ACCOUNT:-<not signed in>})"
  has android && note "send   $APP_ID_ANDROID → group $GROUP"
  has ios && note "send   $APP_ID_IOS → group $GROUP"
  note "notes:"
  while IFS= read -r l; do note "  | $l"; done <<<"$NOTES_TEXT"
  if [ ${#PROBLEMS[@]} -gt 0 ]; then
    step "A real run would stop here (${#PROBLEMS[@]}):"
    for p in "${PROBLEMS[@]}"; do note "- $p"; done
  else
    step "Set-up looks complete (secrets and group membership are checked on a real run)"
  fi
  exit 0
fi

# ── Clean-up of everything the run puts in place ────────────────────────────
WORK="$(mktemp -d)"; chmod 700 "$WORK"
KEYCHAIN=""; PROFILE_UUID=""; KEYPROPS_BACKUP=""; PLIST_BACKUP=""; SHARED_WRITTEN=false
cleanup() {
  [ -n "$KEYCHAIN" ] && security delete-keychain "$KEYCHAIN" 2>/dev/null || true
  if [ -n "$PROFILE_UUID" ]; then
    rm -f "$HOME/Library/MobileDevice/Provisioning Profiles/$PROFILE_UUID.mobileprovision" \
          "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles/$PROFILE_UUID.mobileprovision"
  fi
  if [ -n "$KEYPROPS_BACKUP" ]; then mv "$KEYPROPS_BACKUP" app/android/key.properties; else rm -f app/android/key.properties; fi
  [ -n "$PLIST_BACKUP" ] && mv "$PLIST_BACKUP" app/ios/signing/adhoc.plist || true
  $SHARED_WRITTEN && rm -f app/env/shared.json || true
  rm -rf "$WORK"
}
trap cleanup EXIT

# ── Sign-in (before a long build, so a missing permission shows at once) ─────
token() {
  local err="$WORK/gcloud.err"
  if ! gcloud auth print-access-token --impersonate-service-account="$SA" \
      --scopes=https://www.googleapis.com/auth/cloud-platform 2>"$err"; then
    if grep -qiE 'PERMISSION_DENIED|getAccessToken|403' "$err"; then
      die "$ACCOUNT may not act as $SA.
    Only members of $UPLOADERS_GROUP may send test builds. Ask a Google
    Workspace admin of balsm.health to add $ACCOUNT to that group (Admin
    console → Directory → Groups), wait a few minutes, and run again.
    Make sure gcloud is signed in as your balsm.health account: gcloud auth login"
    fi
    sed 's/^/    gcloud: /' "$err" >&2
    die "gcloud could not get a token for $SA (try: gcloud auth login)"
  fi
}
step "Signing in as $SA (via $ACCOUNT)"
token >/dev/null
note "ok"

# ── Build ───────────────────────────────────────────────────────────────────
mkdir -p "$DIST"
if ! $SKIP_BUILD; then
  if [ ! -f app/env/shared.json ]; then
    [ -n "$SHARED_ENV" ] || die "app/env/shared.json is missing; set SHARED_ENV_JSON_FILE in $CONFIG"
    cp "$SHARED_ENV" app/env/shared.json; SHARED_WRITTEN=true
  fi
  step "Code generation"
  ./bin/balsm gen
fi

# Ad-hoc = installs on the profile's listed devices only: a device list, no
# debugger entitlement (that is a development profile), not enterprise.
check_adhoc() { # <decoded profile plist> <what>
  local pl="$1" what="$2"
  /usr/libexec/PlistBuddy -c 'Print :ProvisionedDevices' "$pl" >/dev/null 2>&1 \
    || die "$what is not ad-hoc: it lists no devices (an App Store or enterprise profile)"
  [ "$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:get-task-allow' "$pl" 2>/dev/null)" = false ] \
    || die "$what is a development profile, not ad-hoc"
  ! /usr/libexec/PlistBuddy -c 'Print :ProvisionsAllDevices' "$pl" >/dev/null 2>&1 \
    || die "$what is an enterprise profile, not ad-hoc"
  case "$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$pl" 2>/dev/null)" in
    *".$BUNDLE_ID") ;;
    *) die "$what is not for $BUNDLE_ID" ;;
  esac
}

if has ios && ! $SKIP_BUILD; then
  step "iOS: signing set-up"
  security cms -D -i "$PROFILE" > "$WORK/profile.plist"
  check_adhoc "$WORK/profile.plist" "ADHOC_PROFILE"
  UUID="$(/usr/libexec/PlistBuddy -c 'Print :UUID' "$WORK/profile.plist")"
  PROFILE_NAME="$(/usr/libexec/PlistBuddy -c 'Print :Name' "$WORK/profile.plist")"
  DEVICES="$(/usr/libexec/PlistBuddy -c 'Print :ProvisionedDevices' "$WORK/profile.plist" | grep -c '^ ' || true)"
  note "profile \"$PROFILE_NAME\" ($DEVICES devices)"
  KEYCHAIN="$WORK/adhoc-signing.keychain-db"
  KC_PASSWORD="$(openssl rand -hex 24)"
  security create-keychain -p "$KC_PASSWORD" "$KEYCHAIN"
  security set-keychain-settings -lut 21600 "$KEYCHAIN"
  security unlock-keychain -p "$KC_PASSWORD" "$KEYCHAIN"
  security import "$P12" -P "$P12_PASSWORD" -A -t cert -f pkcs12 -k "$KEYCHAIN" >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -k "$KC_PASSWORD" "$KEYCHAIN" >/dev/null
  EXISTING=()
  while IFS= read -r k; do EXISTING+=("$k"); done < <(security list-keychains -d user | sed 's/^ *"//; s/"$//')
  security list-keychains -d user -s "$KEYCHAIN" "${EXISTING[@]}"
  # The search list is restored by deleting the keychain (cleanup).
  for d in "$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"; do
    mkdir -p "$d"
    [ -f "$d/$UUID.mobileprovision" ] || { cp "$PROFILE" "$d/$UUID.mobileprovision"; PROFILE_UUID="$UUID"; }
  done
  # `balsm ipa` exports with ios/signing/adhoc.plist (a template others keep
  # local edits in): write this build's, put theirs back afterwards.
  PLIST_BACKUP="$WORK/adhoc.plist.orig"; cp app/ios/signing/adhoc.plist "$PLIST_BACKUP"
  cat > app/ios/signing/adhoc.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>release-testing</string>
  <key>teamID</key><string>$APPLE_TEAM_ID</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key><dict>
    <key>$BUNDLE_ID</key><string>$PROFILE_NAME</string>
  </dict>
  <key>compileBitcode</key><false/>
  <key>uploadSymbols</key><false/>
  <key>destination</key><string>export</string>
</dict></plist>
PLIST
  step "iOS: building the ad-hoc IPA"
  rm -rf app/build/ios/ipa
  ./bin/balsm ipa balsm "$ENVF" --build-name="$BUILD_NAME" --build-number="$BUILD_NUMBER"
  BUILT="$(find app/build/ios/ipa -maxdepth 1 -name '*.ipa' | head -1)"
  [ -n "$BUILT" ] || die "the iOS build produced no IPA"
  cp "$BUILT" "$IPA"
fi

if has android && ! $SKIP_BUILD; then
  step "Android: signing set-up"
  [ -f app/android/key.properties ] && { KEYPROPS_BACKUP="$WORK/key.properties.orig"; mv app/android/key.properties "$KEYPROPS_BACKUP"; }
  (umask 077; cat > app/android/key.properties <<EOF
storeFile=$KEYSTORE
storePassword=$ANDROID_STORE_PASSWORD
keyAlias=$ANDROID_KEY_ALIAS
keyPassword=$ANDROID_KEY_PASSWORD
EOF
)
  step "Android: building the APK"
  rm -rf app/build/app/outputs/flutter-apk
  ./bin/balsm apk balsm "$ENVF" --build-name="$BUILD_NAME" --build-number="$BUILD_NUMBER"
  BUILT="$(find app/build/app/outputs/flutter-apk -maxdepth 1 -name '*-release.apk' | head -1)"
  [ -n "$BUILT" ] || die "the Android build produced no release APK"
  cp "$BUILT" "$APK"
fi

# ── Check what is about to be sent ──────────────────────────────────────────
if has android; then
  step "Android: checking the APK's signature"
  [ -s "$APK" ] || die "no $APK (build it first)"
  # The upload key's certificate, read with the password from the environment
  # (never on a command line).
  KS_PASS="$ANDROID_STORE_PASSWORD" keytool -exportcert -rfc -keystore "$KEYSTORE" -alias "$ANDROID_KEY_ALIAS" \
    -storepass:env KS_PASS > "$WORK/upload.pem" 2>"$WORK/keytool.err" \
    || { cat "$WORK/keytool.err" >&2; die "could not read alias $ANDROID_KEY_ALIAS from $(basename "$KEYSTORE")"; }
  WANT="$(openssl x509 -in "$WORK/upload.pem" -noout -fingerprint -sha256 | sed 's/.*=//; s/://g' | tr 'A-F' 'a-f')"
  "$APKSIGNER" verify --print-certs "$APK" > "$WORK/apk.certs" 2>&1 \
    || { cat "$WORK/apk.certs" >&2; die "$(basename "$APK") does not verify"; }
  if grep -q 'certificate DN: .*CN=Android Debug' "$WORK/apk.certs"; then
    die "$(basename "$APK") is signed with the debug key; testers must get the upload-key build"
  fi
  GOT="$(sed -nE 's/^(Signer #1|V[0-9]+ Signer:?) certificate SHA-256 digest: //p' "$WORK/apk.certs" | head -1 | tr 'A-F' 'a-f')"
  # apksigner up to build-tools 36 prints "Signer #1 certificate ...", 37+
  # "V2 Signer: certificate ..."; the first signer's digest either way.
  [ "$GOT" = "$WANT" ] || die "$(basename "$APK") is not signed with the upload key (alias $ANDROID_KEY_ALIAS)"
  note "signed with the upload key ($ANDROID_KEY_ALIAS)"
fi
if has ios; then
  step "iOS: checking the IPA is ad-hoc"
  [ -s "$IPA" ] || die "no $IPA (build it first)"
  unzip -p "$IPA" 'Payload/*.app/embedded.mobileprovision' > "$WORK/embedded.mobileprovision" 2>/dev/null \
    && [ -s "$WORK/embedded.mobileprovision" ] || die "$(basename "$IPA") has no provisioning profile (unsigned?)"
  security cms -D -i "$WORK/embedded.mobileprovision" > "$WORK/embedded.plist"
  check_adhoc "$WORK/embedded.plist" "$(basename "$IPA")"
  note "ad-hoc, profile \"$(/usr/libexec/PlistBuddy -c 'Print :Name' "$WORK/embedded.plist")\""
fi

# ── Send ────────────────────────────────────────────────────────────────────
# The same requests as `firebase-tools appdistribution:distribute`:
# upload → wait for the operation → release notes → distribute to the group.
case "$GROUP" in alpha-testers|beta-testers) ;; *) die "refusing group $GROUP" ;; esac
HDR="$WORK/auth.hdr"
TOKEN="$(token)" || exit 1
(umask 077; printf 'Authorization: Bearer %s\n' "$TOKEN" > "$HDR")
unset TOKEN
call() { # <method> <url> [curl args...] → body in $WORK/resp.json; dies on HTTP >= 400
  local method="$1" url="$2"; shift 2
  local code
  code="$(curl -sS -o "$WORK/resp.json" -w '%{http_code}' -X "$method" -H @"$HDR" "$@" "$url")" \
    || die "$method $url failed (network)"
  if [ "$code" -ge 400 ]; then
    echo "    HTTP $code: $(python3 -I -c 'import json,sys
try: e=json.load(open(sys.argv[1]))["error"]; print(e.get("status",""), e.get("message",""))
except Exception: print(open(sys.argv[1]).read()[:500])' "$WORK/resp.json")" >&2
    return 1
  fi
}
field() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    d=d.get(k) if isinstance(d,dict) else None
print("" if d is None else (str(d).lower() if isinstance(d,bool) else d))' "$WORK/resp.json" "$1"; }

send() { # <file> <app id> <label>
  local file="$1" app="$2" label="$3" op rel i finished
  step "$label: uploading $(basename "$file") to Firebase"
  call POST "$API/upload/v1/projects/$PROJECT_NUMBER/apps/$app/releases:upload" \
    -H "X-Goog-Upload-File-Name: $(basename "$file")" -H "X-Goog-Upload-Protocol: raw" \
    -H "Content-Type: application/octet-stream" -T "$file" \
    || die "upload refused (on 404: open App Distribution for this app in the Firebase console once and accept the terms)"
  op="$(field name)"; [ -n "$op" ] || die "upload returned no operation"
  finished=false
  for i in $(seq 1 60); do
    call GET "$API/v1/$op" || die "could not read the upload's progress"
    [ "$(field "done")" = true ] && { finished=true; break; }
    sleep $(( i < 10 ? 2 : 5 ))
  done
  $finished || die "Firebase is still processing the upload after several minutes; check the console"
  [ -z "$(field error.message)" ] || die "Firebase refused the build: $(field error.message)"
  rel="$(field response.release.name)"; [ -n "$rel" ] || die "upload finished without a release"
  note "$(field response.result): $(field response.release.displayVersion) ($(field response.release.buildVersion))"
  local console; console="$(field response.release.firebaseConsoleUri)"
  NOTES_TEXT="$NOTES_TEXT" REL="$rel" python3 -I -c 'import json,os
print(json.dumps({"name": os.environ["REL"], "releaseNotes": {"text": os.environ["NOTES_TEXT"]}}))' > "$WORK/notes.json"
  call PATCH "$API/v1/$rel?updateMask=release_notes.text" -H "Content-Type: application/json" \
    --data-binary @"$WORK/notes.json" || die "could not set the release notes"
  printf '{"groupAliases":["%s"]}' "$GROUP" > "$WORK/dist.json"
  call POST "$API/v1/$rel:distribute" -H "Content-Type: application/json" --data-binary @"$WORK/dist.json" \
    || die "could not distribute to $GROUP (does the group exist in App Distribution?)"
  note "sent to $GROUP"
  [ -n "$console" ] && note "console: $console"
  return 0
}
has android && send "$APK" "$APP_ID_ANDROID" "Android"
has ios && send "$IPA" "$APP_ID_IOS" "iOS"

step "Done: $BUILD_NAME ($($SKIP_BUILD && echo 'as built earlier' || echo "build $BUILD_NUMBER")) from $COMMIT → $GROUP"
if has ios; then note "iOS testers install only on devices listed in the ad-hoc profile"; fi
