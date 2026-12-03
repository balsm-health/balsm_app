#!/usr/bin/env bash
# Uploads a signed app bundle to Google Play through the Play Developer API and
# puts it on a track, or (--version-code) changes the release of a bundle that
# is already there. It never does more than the track status says:
# `completed` releases to that (testing) track, `draft` leaves a draft a
# person rolls out in Play Console, and `inProgress` with --user-fraction is a
# staged rollout, which on production goes to Google's review first. See
# docs/releasing.md.
#
# Steps (https://developers.google.com/android-publisher/edits):
#   1. POST oauth2.googleapis.com/token             service-account JWT → access token
#   2. POST .../edits                               open an edit
#   3. POST upload/.../edits/<id>/bundles           the .aab → its versionCode
#                                                   (--version-code: skipped, and the
#                                                   track is read first: GET .../tracks/<track>)
#   4. PUT  .../edits/<id>/tracks/<track>           one release with that versionCode
#   5. POST .../edits/<id>:commit                   publish the edit (or delete it on failure)
#
# Usage:
#   tool/play_upload.sh --file app.aab --track internal|alpha|beta|production \
#     [--status completed|draft] [--name "v1.2.0 (263371530)"] [--package app.balsm.health] [--dry-run]
#   tool/play_upload.sh --version-code 61 --track production --status inProgress \
#     --user-fraction 0.1 [--notes en-US=en.txt --notes ar=ar.txt] [--name ...] [--dry-run]
#
# --version-code submits a release already uploaded (the production draft the
# release workflow leaves): the track keeps its completed release, the draft
# for that versionCode becomes the new release, and other drafts are dropped.
# When that versionCode is already rolling out, completed or halted, it says
# so and changes nothing, so a re-run is harmless. Another release still
# rolling out on the track stops it: finish or halt that one first.
# --user-fraction 1 means a full release (status completed).
#
# Environment (one of):
#   PLAY_ACCESS_TOKEN                an OAuth access token with the androidpublisher
#                                    scope (CI: google-github-actions/auth, keyless)
#   PLAY_SERVICE_ACCOUNT             service account email; signs in keylessly by
#                                    impersonating it with your `gcloud` login
#                                    (needs Service Account Token Creator on it)
#   PLAY_SERVICE_ACCOUNT_JSON_FILE   path to a service account JSON key
#                                    (or PLAY_SERVICE_ACCOUNT_JSON: the JSON itself)
#
# --dry-run prints the requests it would make and touches no network, and
# needs no key. Requires bash, curl, openssl and python3.
set -euo pipefail

PACKAGE=app.balsm.health
FILE=""
TRACK=""
STATUS=completed
NAME=""
VERSION_CODE_ARG=""
USER_FRACTION=""
NOTES=()
DRY_RUN=false
API=https://androidpublisher.googleapis.com

die() { echo "play: error: $*" >&2; exit 1; }
step() { echo "==> $*"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --file) FILE="${2:-}"; shift 2 ;;
    --file=*) FILE="${1#*=}"; shift ;;
    --track) TRACK="${2:-}"; shift 2 ;;
    --track=*) TRACK="${1#*=}"; shift ;;
    --status) STATUS="${2:-}"; shift 2 ;;
    --status=*) STATUS="${1#*=}"; shift ;;
    --name) NAME="${2:-}"; shift 2 ;;
    --name=*) NAME="${1#*=}"; shift ;;
    --package) PACKAGE="${2:-}"; shift 2 ;;
    --package=*) PACKAGE="${1#*=}"; shift ;;
    --version-code) VERSION_CODE_ARG="${2:-}"; shift 2 ;;
    --version-code=*) VERSION_CODE_ARG="${1#*=}"; shift ;;
    --user-fraction) USER_FRACTION="${2:-}"; shift 2 ;;
    --user-fraction=*) USER_FRACTION="${1#*=}"; shift ;;
    --notes) NOTES+=("${2:-}"); shift 2 ;;
    --notes=*) NOTES+=("${1#*=}"); shift ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) sed -n '2,43p' "$0"; exit 0 ;;
    *) die "unknown argument: $1 (see --help)" ;;
  esac
done

if [ -n "$VERSION_CODE_ARG" ]; then
  [ -z "$FILE" ] || die "--file and --version-code exclude each other"
  [[ "$VERSION_CODE_ARG" =~ ^[1-9][0-9]*$ ]] || die "--version-code must be a positive integer"
else
  [ -n "$FILE" ] || die "--file or --version-code is required"
  case "$FILE" in *.aab) ;; *) die "$FILE is not an .aab" ;; esac
fi
case "$TRACK" in internal|alpha|beta|production) ;; *) die "--track must be internal, alpha, beta or production" ;; esac
case "$STATUS" in completed|draft|inProgress) ;; *) die "--status must be completed, draft or inProgress" ;; esac
if [ "$STATUS" = inProgress ]; then
  [ -n "$USER_FRACTION" ] || die "--status inProgress needs --user-fraction (0 < f <= 1)"
  python3 -I -c 'import sys; f=float(sys.argv[1]); sys.exit(0 if 0 < f <= 1 else 1)' "$USER_FRACTION" 2>/dev/null \
    || die "--user-fraction must be a number above 0 and at most 1, not '$USER_FRACTION'"
  # Play takes a full rollout as `completed`, never as inProgress at 100%.
  if python3 -I -c 'import sys; sys.exit(0 if float(sys.argv[1]) >= 1 else 1)' "$USER_FRACTION"; then
    STATUS=completed; USER_FRACTION=""
  fi
elif [ -n "$USER_FRACTION" ]; then
  die "--user-fraction goes with --status inProgress"
fi
for n in ${NOTES[@]+"${NOTES[@]}"}; do
  case "$n" in *=*) ;; *) die "--notes takes LANG=FILE, not '$n'" ;; esac
  [ -f "${n#*=}" ] || $DRY_RUN || die "--notes ${n%%=*}: ${n#*=} does not exist"
done
RELEASE_DESC="status $STATUS${USER_FRACTION:+, userFraction $USER_FRACTION}${NAME:+, name \"$NAME\"}"
if [ ${#NOTES[@]} -gt 0 ]; then
  LANGS=(); for n in "${NOTES[@]}"; do LANGS+=("${n%%=*}"); done
  RELEASE_DESC="$RELEASE_DESC, release notes $(IFS=/; echo "${LANGS[*]}")"
fi

EDITS="$API/androidpublisher/v3/applications/$PACKAGE/edits"
if $DRY_RUN; then
  step "POST https://oauth2.googleapis.com/token  (service-account JWT, scope androidpublisher)"
  step "POST $EDITS"
  if [ -n "$VERSION_CODE_ARG" ]; then
    step "GET  $EDITS/<id>/tracks/$TRACK  (is versionCode $VERSION_CODE_ARG there, and already released?)"
    step "PUT  $EDITS/<id>/tracks/$TRACK  (completed releases kept + versionCode $VERSION_CODE_ARG: ${RELEASE_DESC})"
  else
    step "POST $API/upload/androidpublisher/v3/applications/$PACKAGE/edits/<id>/bundles?uploadType=media  ($FILE)"
    step "PUT  $EDITS/<id>/tracks/$TRACK  (${RELEASE_DESC})"
  fi
  step "POST $EDITS/<id>:commit"
  for n in ${NOTES[@]+"${NOTES[@]}"}; do
    f="${n#*=}"; [ -f "$f" ] && echo "    notes ${n%%=*}: $(wc -m < "$f" | tr -d ' ') characters"
  done
  exit 0
fi

[ -z "$FILE" ] || [ -f "$FILE" ] || die "$FILE does not exist"
for t in curl openssl python3; do command -v "$t" >/dev/null || die "$t is required"; done

WORK="$(mktemp -d)"
EDIT_ID=""
TOKEN=""
cleanup() {
  # An edit left open blocks nothing, but delete it so the console stays clean.
  if [ -n "$EDIT_ID" ] && [ -n "$TOKEN" ]; then
    curl -sS -o /dev/null -X DELETE "$EDITS/$EDIT_ID" -H "Authorization: Bearer $TOKEN" || true
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT
chmod 700 "$WORK"

if [ -n "${PLAY_ACCESS_TOKEN:-}" ] || [ -n "${PLAY_SERVICE_ACCOUNT:-}" ]; then
  :
elif [ -n "${PLAY_SERVICE_ACCOUNT_JSON_FILE:-}" ]; then
  [ -f "$PLAY_SERVICE_ACCOUNT_JSON_FILE" ] || die "PLAY_SERVICE_ACCOUNT_JSON_FILE: $PLAY_SERVICE_ACCOUNT_JSON_FILE does not exist"
  cp "$PLAY_SERVICE_ACCOUNT_JSON_FILE" "$WORK/sa.json"
elif [ -n "${PLAY_SERVICE_ACCOUNT_JSON:-}" ]; then
  (umask 077; printf '%s' "$PLAY_SERVICE_ACCOUNT_JSON" > "$WORK/sa.json")
else
  die "set PLAY_ACCESS_TOKEN or PLAY_SERVICE_ACCOUNT (keyless), or PLAY_SERVICE_ACCOUNT_JSON_FILE"
fi

# JSON field from a file: json <file> <python expression on d>
json() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$1" "$2"; }
b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

if [ -n "${PLAY_ACCESS_TOKEN:-}" ]; then
step "Signing in with the access token in PLAY_ACCESS_TOKEN"
TOKEN="$PLAY_ACCESS_TOKEN"
elif [ -n "${PLAY_SERVICE_ACCOUNT:-}" ]; then
step "Signing in as $PLAY_SERVICE_ACCOUNT (impersonated with gcloud)"
TOKEN="$(gcloud auth print-access-token --impersonate-service-account="$PLAY_SERVICE_ACCOUNT" \
  --scopes=https://www.googleapis.com/auth/androidpublisher 2>/dev/null)" || die "gcloud could not impersonate $PLAY_SERVICE_ACCOUNT (gcloud auth login; Service Account Token Creator)"
else
step "Signing in as $(json "$WORK/sa.json" "d['client_email']")"
(umask 077; json "$WORK/sa.json" "d['private_key']" > "$WORK/key.pem")
TOKEN_URI="$(json "$WORK/sa.json" "d.get('token_uri') or 'https://oauth2.googleapis.com/token'")"
NOW="$(date +%s)"
HEADER="$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)"
CLAIMS="$(EMAIL="$(json "$WORK/sa.json" "d['client_email']")" AUD="$TOKEN_URI" NOW="$NOW" python3 -I -c '
import json, os
n = int(os.environ["NOW"])
print(json.dumps({"iss": os.environ["EMAIL"], "scope": "https://www.googleapis.com/auth/androidpublisher",
                  "aud": os.environ["AUD"], "iat": n, "exp": n + 3600}, separators=(",", ":")), end="")' | b64url)"
SIG="$(printf '%s.%s' "$HEADER" "$CLAIMS" | openssl dgst -sha256 -sign "$WORK/key.pem" | b64url)"
rm -f "$WORK/key.pem"
RESP="$(curl -sS -X POST "$TOKEN_URI" \
  --data-urlencode grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer \
  --data-urlencode "assertion=$HEADER.$CLAIMS.$SIG")"
TOKEN="$(printf '%s' "$RESP" | python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("access_token",""))')"
[ -n "$TOKEN" ] || die "sign-in failed: $RESP"
fi
AUTH=(-H "Authorization: Bearer $TOKEN")

# call <method> <url> [curl args...] → body on stdout; fails on HTTP >= 400
call() {
  local method="$1" url="$2"; shift 2
  local out code
  out="$(curl -sS -w '\n%{http_code}' -X "$method" "$url" "${AUTH[@]}" "$@")"
  code="${out##*$'\n'}"; out="${out%$'\n'*}"
  [ "$code" -lt 400 ] || die "$method $url → HTTP $code: $out"
  printf '%s' "$out"
}

step "Opening an edit for $PACKAGE"
OUT="$(call POST "$EDITS" -H 'Content-Type: application/json' -d '{}')"
EDIT_ID="$(printf '%s' "$OUT" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["id"])')"

# The release notes as JSON: [{"language": ..., "text": ...}, ...]
NOTES_JSON="$(python3 -I -c '
import json, sys
out = []
for n in sys.argv[1:]:
    lang, path = n.split("=", 1)
    out.append({"language": lang, "text": open(path, encoding="utf-8").read().strip()})
print(json.dumps(out))' ${NOTES[@]+"${NOTES[@]}"})"

if [ -n "$VERSION_CODE_ARG" ]; then
  VERSION_CODE="$VERSION_CODE_ARG"
  step "Reading track $TRACK"
  CURRENT="$(call GET "$EDITS/$EDIT_ID/tracks/$TRACK")"
  # Decides from the track as it is: prints `done <status>` when this
  # versionCode is already released (nothing to do), or the new track body.
  PLAN="$(printf '%s' "$CURRENT" | TRACK="$TRACK" STATUS="$STATUS" VC="$VERSION_CODE" NAME="$NAME" \
    FRACTION="$USER_FRACTION" NOTES_JSON="$NOTES_JSON" python3 -I -c '
import json, os, sys
env = os.environ
vc = env["VC"]
releases = json.load(sys.stdin).get("releases", [])
mine = [r for r in releases if vc in r.get("versionCodes", [])]
for r in mine:
    if r.get("status") in ("inProgress", "completed", "halted"):
        print("done", r["status"], r.get("userFraction", "")); sys.exit(0)
if not mine:
    print("missing"); sys.exit(0)
others = [r for r in releases if vc not in r.get("versionCodes", [])]
rolling = [r for r in others if r.get("status") == "inProgress"]
if rolling:
    r = rolling[0]
    print("rolling", ",".join(r.get("versionCodes", [])), r.get("userFraction", "")); sys.exit(0)
new = {"versionCodes": [vc], "status": env["STATUS"]}
if env["FRACTION"]: new["userFraction"] = float(env["FRACTION"])
new["name"] = env["NAME"] or mine[0].get("name") or vc
notes = json.loads(env["NOTES_JSON"])
if notes: new["releaseNotes"] = notes
elif mine[0].get("releaseNotes"): new["releaseNotes"] = mine[0]["releaseNotes"]
# Only one completed release stays: the one users have now.
kept = [r for r in others if r.get("status") == "completed"][:1]
dropped = [r for r in others if r.get("status") not in ("completed",)]
for r in dropped:
    print("    dropping the %s release of versionCode %s" % (r.get("status"), ",".join(r.get("versionCodes", []))), file=sys.stderr)
print("put " + json.dumps({"track": env["TRACK"], "releases": kept + [new]}))')"
  case "$PLAN" in
    done\ *)
      read -r _ WAS FRACTION_WAS <<<"$PLAN"
      echo "versionCode $VERSION_CODE is already $WAS${FRACTION_WAS:+ ($FRACTION_WAS)} on track $TRACK; nothing to change."
      echo "PLAY_RESULT=already-$WAS" >> "${GITHUB_OUTPUT:-/dev/null}"
      exit 0 ;;
    missing)
      die "versionCode $VERSION_CODE is not on track $TRACK: upload it first (the release workflow's google-play job leaves it as a draft)" ;;
    rolling\ *)
      read -r _ OTHER_VC OTHER_FRACTION <<<"$PLAN"
      die "versionCode $OTHER_VC is still rolling out on $TRACK (${OTHER_FRACTION:-?}): complete or halt it in Play Console, then run this again" ;;
    put\ *) BODY="${PLAN#put }" ;;
    *) die "could not read track $TRACK: $PLAN" ;;
  esac
  step "Releasing versionCode $VERSION_CODE on track $TRACK ($RELEASE_DESC)"
else
  step "Uploading $(basename "$FILE") ($(wc -c < "$FILE" | tr -d ' ') bytes)"
  OUT="$(call POST "$API/upload/androidpublisher/v3/applications/$PACKAGE/edits/$EDIT_ID/bundles?uploadType=media" \
    -H 'Content-Type: application/octet-stream' --data-binary "@$FILE")"
  VERSION_CODE="$(printf '%s' "$OUT" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["versionCode"])')"
  echo "    versionCode $VERSION_CODE"

  step "Putting versionCode $VERSION_CODE on track $TRACK ($RELEASE_DESC)"
  BODY="$(TRACK="$TRACK" STATUS="$STATUS" VC="$VERSION_CODE" NAME="$NAME" FRACTION="$USER_FRACTION" \
    NOTES_JSON="$NOTES_JSON" python3 -I -c '
import json, os
r = {"versionCodes": [os.environ["VC"]], "status": os.environ["STATUS"]}
if os.environ["NAME"]: r["name"] = os.environ["NAME"]
if os.environ["FRACTION"]: r["userFraction"] = float(os.environ["FRACTION"])
notes = json.loads(os.environ["NOTES_JSON"])
if notes: r["releaseNotes"] = notes
print(json.dumps({"track": os.environ["TRACK"], "releases": [r]}))')"
fi
call PUT "$EDITS/$EDIT_ID/tracks/$TRACK" -H 'Content-Type: application/json' -d "$BODY" > /dev/null

step "Committing the edit"
call POST "$EDITS/$EDIT_ID:commit" > /dev/null
EDIT_ID=""
echo "PLAY_RESULT=$STATUS" >> "${GITHUB_OUTPUT:-/dev/null}"
echo "Google Play: versionCode $VERSION_CODE on track $TRACK ($RELEASE_DESC)."
