#!/usr/bin/env bash
# Submits the version being edited in Huawei AppGallery Connect for review,
# with its "What's new" text, through the AppGallery Connect Publishing API,
# as a PHASED release. The package is put there first by
# tool/appgallery_upload.sh (the release workflow's `appgallery` job). After
# Huawei approves, the version reaches --phased-percent of users (default
# 10%, as Play's staged rollout); a person raises, pauses or completes the
# phase in AppGallery Connect. See docs/releasing.md → Store submission.
#
# Steps (https://developer.huawei.com/consumer/en/doc/AppGallery-connect-References/agcapi-publishing-overview):
#   1. POST /api/oauth2/v1/token                 client id + secret → access token
#   2. GET  /api/publish/v2/app-info             state and version of the version being edited
#                                                (waits for the uploaded package to show
#                                                --version, up to --wait-minutes)
#   3. PUT  /api/publish/v2/app-language-info    newFeatures for each English and Arabic language
#   4. POST /api/publish/v2/app-submit           submit for review; query releaseType=3
#                                                (phased), body phasedReleaseStartTime,
#                                                phasedReleaseEndTime, phasedReleasePercent,
#                                                phasedReleaseDescription. At 100%:
#                                                releaseType=1 (everyone), no body fields.
#
# A version already in review, releasing, or live with --version says so and
# changes nothing, so a re-run is harmless.
#
# Usage:
#   tool/appgallery_submit.sh --version 1.2.0 --notes-en en.txt --notes-ar ar.txt \
#     [--phased-percent 10] [--phased-days 30] [--app-id 1234567] [--wait-minutes 15] [--dry-run]
#
#   --phased-percent P   share of users the phase starts at, 0 < P <= 100 (two
#                        decimals kept); 100 submits a full release. Default:
#                        $APPGALLERY_PHASED_PERCENT, else 10.
#   --phased-days N      the phase's end time, N days from now (default:
#                        $APPGALLERY_PHASED_DAYS, else 30). Its start time is ten
#                        minutes from now (AppGallery refuses one not in the
#                        future): the phase begins once Huawei approves.
#
# Environment:
#   HUAWEI_CLIENT_ID, HUAWEI_CLIENT_SECRET   AppGallery Connect API client (Connect API,
#                                            role "App administrator")
#   HUAWEI_APP_ID                            the app's id in AppGallery Connect (or --app-id)
#   AGC_API                                  API host; default https://connect-api.cloud.huawei.com
#   APPGALLERY_PHASED_PERCENT, APPGALLERY_PHASED_DAYS   defaults of the two options above
#
# --dry-run checks the notes and the phase and prints the requests it would
# make; it touches no network and needs none of the secrets. Requires bash, curl and python3.
set -euo pipefail

API="${AGC_API:-https://connect-api.cloud.huawei.com}"
APP_ID="${HUAWEI_APP_ID:-}"
VERSION=""
NOTES_EN=""
NOTES_AR=""
WAIT_MINUTES=15
DRY_RUN=false
LIMIT=500 # newFeatures, characters
PHASED_PERCENT="${APPGALLERY_PHASED_PERCENT:-10}"
PHASED_DAYS="${APPGALLERY_PHASED_DAYS:-30}"

die() {
  if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::error::appgallery: $*" >&2; else echo "appgallery: error: $*" >&2; fi
  exit 1
}
notice() {
  if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::notice::appgallery: $*"; else echo "appgallery: $*"; fi
}
step() { echo "==> $*"; }
mask() { if [ -n "${GITHUB_ACTIONS:-}" ] && [ -n "$1" ]; then echo "::add-mask::$1"; fi; }
result() { echo "APPGALLERY_RESULT=$1" >> "${GITHUB_OUTPUT:-/dev/null}"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --version) VERSION="${2:-}"; shift 2 ;;
    --version=*) VERSION="${1#*=}"; shift ;;
    --notes-en) NOTES_EN="${2:-}"; shift 2 ;;
    --notes-en=*) NOTES_EN="${1#*=}"; shift ;;
    --notes-ar) NOTES_AR="${2:-}"; shift 2 ;;
    --notes-ar=*) NOTES_AR="${1#*=}"; shift ;;
    --app-id) APP_ID="${2:-}"; shift 2 ;;
    --app-id=*) APP_ID="${1#*=}"; shift ;;
    --phased-percent) PHASED_PERCENT="${2:-}"; shift 2 ;;
    --phased-percent=*) PHASED_PERCENT="${1#*=}"; shift ;;
    --phased-days) PHASED_DAYS="${2:-}"; shift 2 ;;
    --phased-days=*) PHASED_DAYS="${1#*=}"; shift ;;
    --wait-minutes) WAIT_MINUTES="${2:-}"; shift 2 ;;
    --wait-minutes=*) WAIT_MINUTES="${1#*=}"; shift ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) sed -n '2,44p' "$0"; exit 0 ;;
    *) die "unknown argument: $1 (see --help)" ;;
  esac
done

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "--version X.Y.Z is required"
[[ "$WAIT_MINUTES" =~ ^[0-9]+$ ]] || die "--wait-minutes must be a whole number"
command -v python3 >/dev/null || die "python3 is required"
[[ "$PHASED_DAYS" =~ ^[1-9][0-9]*$ ]] || die "--phased-days must be a whole number of days above 0, not '$PHASED_DAYS'"
# 0 < P <= 100, kept to two decimals as AppGallery takes it ("10.00").
PCT="$(python3 -I -c 'import sys
try: p=float(sys.argv[1])
except ValueError: sys.exit(1)
if not (0 < p <= 100) or round(p, 2) <= 0: sys.exit(1)
print("%.2f" % p)' "$PHASED_PERCENT")" \
  || die "--phased-percent (APPGALLERY_PHASED_PERCENT) must be a number above 0 and at most 100, not '$PHASED_PERCENT'"
PHASED_PERCENT="$PCT"
if [ "$PHASED_PERCENT" = 100.00 ]; then RELEASE_TYPE=1; else RELEASE_TYPE=3; fi
for pair in "en:$NOTES_EN" "ar:$NOTES_AR"; do
  lang="${pair%%:*}"; f="${pair#*:}"
  [ -n "$f" ] || die "--notes-$lang is required"
  [ -f "$f" ] || die "--notes-$lang: $f does not exist"
  n="$(python3 -I -c 'import sys; print(len(open(sys.argv[1], encoding="utf-8").read().strip()))' "$f")"
  [ "$n" -gt 0 ] || die "--notes-$lang: $f is empty"
  [ "$n" -le "$LIMIT" ] || die "--notes-$lang: $f is $n characters; AppGallery takes $LIMIT"
done

if $DRY_RUN; then
  APP_ID="${APP_ID:-<HUAWEI_APP_ID>}"
  echo "appgallery: dry run, no network"
  step "POST $API/api/oauth2/v1/token  (grant_type=client_credentials, client_id=<HUAWEI_CLIENT_ID>)"
  step "GET  $API/api/publish/v2/app-info?appId=$APP_ID  (until versionNumber is $VERSION, up to $WAIT_MINUTES min; stop if already in review or live)"
  step "PUT  $API/api/publish/v2/app-language-info?appId=$APP_ID  (newFeatures, each en* language ← $NOTES_EN)"
  step "PUT  $API/api/publish/v2/app-language-info?appId=$APP_ID  (newFeatures, each ar* language ← $NOTES_AR)"
  if [ "$RELEASE_TYPE" = 3 ]; then
    step "POST $API/api/publish/v2/app-submit?appId=$APP_ID&releaseType=3  (submit $VERSION for review, phased: {phasedReleaseStartTime: now + 10 min, phasedReleaseEndTime: start + $PHASED_DAYS days, phasedReleasePercent: \"$PHASED_PERCENT\", phasedReleaseDescription})"
  else
    step "POST $API/api/publish/v2/app-submit?appId=$APP_ID&releaseType=1  (submit $VERSION for review, full release: 100%)"
  fi
  exit 0
fi

[ -n "$APP_ID" ] || die "HUAWEI_APP_ID (or --app-id) is not set"
[ -n "${HUAWEI_CLIENT_ID:-}" ] || die "HUAWEI_CLIENT_ID is not set"
[ -n "${HUAWEI_CLIENT_SECRET:-}" ] || die "HUAWEI_CLIENT_SECRET is not set"
command -v curl >/dev/null || die "curl is required"

# json <python expression over `d`> — reads JSON on stdin, prints the value
# ('' when missing). Isolated mode: nothing from the working directory loads.
json() { python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: sys.exit(0)
try: v=eval(sys.argv[1], {}, {"d": d})
except Exception: v=""
print(json.dumps(v) if isinstance(v,(dict,list)) else ("" if v is None else v))' "$1"; }
ret_code() { printf '%s' "$1" | json 'd.get("ret",{}).get("code","")'; }
ret_msg() { printf '%s' "$1" | json 'd.get("ret",{}).get("msg","")'; }

step "Getting an access token"
TOKEN_BODY="$(python3 -I -c 'import json,os; print(json.dumps({"grant_type":"client_credentials","client_id":os.environ["HUAWEI_CLIENT_ID"],"client_secret":os.environ["HUAWEI_CLIENT_SECRET"]}))')"
RESP="$(curl -sS --fail-with-body -X POST "$API/api/oauth2/v1/token" \
  -H 'Content-Type: application/json' --data-binary @- <<<"$TOKEN_BODY")" \
  || die "token request failed: $(printf '%s' "${RESP:-}" | head -c 300)"
TOKEN="$(printf '%s' "$RESP" | json 'd.get("access_token","")')"
[ -n "$TOKEN" ] || die "no access_token in the token response (check HUAWEI_CLIENT_ID / HUAWEI_CLIENT_SECRET)"
mask "$TOKEN"
AUTH=(-H "client_id: $HUAWEI_CLIENT_ID" -H "Authorization: Bearer $TOKEN")

# releaseState of the version AppGallery Connect returns (the one being edited,
# or the live one when none is):
#   0 released · 1 release rejected · 2 removed · 3 releasing · 4 in review
#   5 update in review · 6 removal requested · 7 draft · 8 update rejected
#   9/10 removed by the developer · 11 release cancelled
DEADLINE=$(( $(date +%s) + WAIT_MINUTES * 60 ))
while :; do
  step "Reading the version being edited"
  RESP="$(curl -sS --fail-with-body -G "$API/api/publish/v2/app-info" "${AUTH[@]}" \
    --data-urlencode "appId=$APP_ID")" || die "app-info request failed: $(printf '%s' "${RESP:-}" | head -c 300)"
  [ "$(ret_code "$RESP")" = 0 ] || die "app-info failed (ret.code=$(ret_code "$RESP"): $(ret_msg "$RESP"))"
  STATE="$(printf '%s' "$RESP" | json 'd.get("appInfo",{}).get("releaseState","")')"
  ON="$(printf '%s' "$RESP" | json 'd.get("appInfo",{}).get("versionNumber","")')"
  echo "    releaseState ${STATE:-?}, version ${ON:-?}"
  case "$STATE" in
    3|4|5)
      notice "version ${ON:-?} is already submitted (releaseState $STATE); nothing to do."
      result already-submitted; exit 0 ;;
    0)
      if [ "$ON" = "$VERSION" ]; then
        notice "$VERSION is already live on AppGallery; nothing to do."
        result already-live; exit 0
      fi ;;
    2|6|9|10)
      die "the app is removed or being removed (releaseState $STATE); sort that out in AppGallery Connect first" ;;
  esac
  [ "$ON" = "$VERSION" ] && break
  if [ "$(date +%s)" -ge "$DEADLINE" ]; then
    die "the version being edited is ${ON:-unknown}, not $VERSION, after $WAIT_MINUTES minutes: did the appgallery upload job finish, and has the package been processed?"
  fi
  echo "    waiting for the uploaded $VERSION package to be processed"
  sleep 30
done

# Every English language gets the English text and every Arabic one the
# Arabic text; when the app lists neither, en-US and ar.
LANGS="$(printf '%s' "$RESP" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
langs=[l.get("lang","") for l in d.get("languages",[]) if isinstance(l,dict)]
out=[l for l in langs if l.lower().startswith(("en","ar"))]
print(" ".join(out or ["en-US","ar"]))')"
for lang in $LANGS; do
  case "$lang" in [Ee][Nn]*) f="$NOTES_EN" ;; *) f="$NOTES_AR" ;; esac
  step "Setting What's new for $lang"
  BODY="$(LANG_CODE="$lang" F="$f" python3 -I -c 'import json,os
print(json.dumps({"lang": os.environ["LANG_CODE"], "newFeatures": open(os.environ["F"], encoding="utf-8").read().strip()}))')"
  R="$(curl -sS --fail-with-body -X PUT "$API/api/publish/v2/app-language-info?appId=$APP_ID" "${AUTH[@]}" \
    -H 'Content-Type: application/json' --data-binary @- <<<"$BODY")" \
    || die "app-language-info ($lang) failed: $(printf '%s' "${R:-}" | head -c 300)"
  [ "$(ret_code "$R")" = 0 ] || die "app-language-info ($lang) failed (ret.code=$(ret_code "$R"): $(ret_msg "$R"))"
done

# Phased release: from a few minutes from now (it begins once Huawei
# approves; AppGallery refuses a start time that is not after the moment it
# receives the request) for PHASED_DAYS days, at PHASED_PERCENT of users. Times are UTC in AppGallery's
# yyyy-MM-dd'T'HH:mm:ssZZ form. A full release (100%) sends no phase.
SUBMIT_BODY="$(RT="$RELEASE_TYPE" P="$PHASED_PERCENT" DAYS="$PHASED_DAYS" V="$VERSION" python3 -I -c 'import datetime,json,os
if os.environ["RT"] != "3":
    print("{}"); raise SystemExit
now = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
start = now + datetime.timedelta(minutes=10)
end = start + datetime.timedelta(days=int(os.environ["DAYS"]))
fmt = lambda t: t.strftime("%Y-%m-%dT%H:%M:%S+0000")
print(json.dumps({"phasedReleaseStartTime": fmt(start), "phasedReleaseEndTime": fmt(end),
    "phasedReleasePercent": os.environ["P"],
    "phasedReleaseDescription": "Balsm %s, phased release from %s%%" % (os.environ["V"], os.environ["P"])}))')"
if [ "$RELEASE_TYPE" = 3 ]; then
  echo "    phased release: $SUBMIT_BODY"
else
  echo "    full release (100%)"
fi

# A package still being processed is refused for a while; try again then.
for attempt in 1 2 3 4 5 6; do
  step "Submitting $VERSION for review (attempt $attempt)"
  R="$(curl -sS --fail-with-body -X POST "$API/api/publish/v2/app-submit?appId=$APP_ID&releaseType=$RELEASE_TYPE" "${AUTH[@]}" \
    -H 'Content-Type: application/json' --data-binary @- <<<"$SUBMIT_BODY")" \
    || die "app-submit request failed: $(printf '%s' "${R:-}" | head -c 300)"
  CODE="$(ret_code "$R")"; MSG="$(ret_msg "$R")"
  if [ "$CODE" = 0 ]; then
    if [ "$RELEASE_TYPE" = 3 ]; then
      echo "appgallery: $VERSION submitted for review as a phased release. Once Huawei approves, it reaches $PHASED_PERCENT% of users; raise, pause or complete the phase in AppGallery Connect."
      result submitted
    else
      echo "appgallery: $VERSION submitted for review as a full release. It goes live for everyone once Huawei approves it."
      result submitted-full
    fi
    exit 0
  fi
  case "$MSG" in
    *[Cc]ompil*|*[Pp]rocess*|*[Pp]arsing*|*[Bb]eing*) echo "    not ready yet ($CODE: $MSG); waiting a minute"; sleep 60 ;;
    *) die "app-submit failed (ret.code=$CODE: $MSG)" ;;
  esac
done
die "app-submit still refused after 6 attempts (ret.code=$CODE: $MSG)"
