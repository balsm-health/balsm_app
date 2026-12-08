#!/usr/bin/env bash
# Drives the cloud-backup Maestro flows on one Android phone.
# Maestro cannot uninstall/reinstall an app, so the "new phone" steps
# (uninstall + reinstall) and the flag override live here.
#
#   run.sh install            install the dev debug APK (+ cloud_backup flag)
#   run.sh flag               write the cloud_backup flag override (on)
#   run.sh noflag             override cloud_backup to off (row 11)
#   run.sh reinstall          uninstall + install + flag ("new phone")
#   run.sh uninstall          remove Balsm from the phone
#   run.sh flow <file.yaml> [maestro opts, e.g. -e APP_PASSWORD=...]
#                             run one flow (junit + screenshots to evidence dir)
#   run.sh row <NN>           run a matrix row (handles reinstall rows)
#   run.sh all                run every row in order
#   run.sh logcat <file>      dump the app's logcat (pid-filtered) to <file>
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SERIAL="${SERIAL:-RKGL900W6FN}"
PKG="app.balsm.health"
APK="${APK:-$ROOT/app/build/app/outputs/flutter-apk/app-balsm-debug.apk}"
EVIDENCE="${EVIDENCE:-$ROOT/docs/qa/evidence/cloud-backup/maestro}"
MAESTRO="${MAESTRO:-$HOME/.maestro/bin/maestro}"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"

adb_() { adb -s "$SERIAL" "$@"; }

flag() {
  local value="${1:-true}"
  # Launch once so the prefs file exists, then merge the override in.
  adb_ shell am force-stop "$PKG"
  local f=shared_prefs/FlutterSharedPreferences.xml
  if ! adb_ shell run-as "$PKG" test -f "$f"; then
    adb_ shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    sleep 6
    adb_ shell am force-stop "$PKG"
  fi
  local tmp
  tmp="$(mktemp)"
  adb_ shell run-as "$PKG" cat "$f" >"$tmp" 2>/dev/null || true
  python3 - "$tmp" "$value" <<'PY'
import sys, re
p = sys.argv[1]
s = open(p).read()
entry = '<string name="flutter.balsm.flags.overrides">{&quot;cloud_backup&quot;:%s}</string>' % sys.argv[2]
if 'flutter.balsm.flags.overrides' in s:
    s = re.sub(r'<string name="flutter\.balsm\.flags\.overrides">.*?</string>', entry, s)
elif '<map>' in s:
    s = s.replace('<map>', '<map>\n    ' + entry, 1)
elif '<map />' in s:
    s = s.replace('<map />', '<map>\n    ' + entry + '\n</map>')
else:
    s = "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n    " + entry + "\n</map>\n"
open(p, 'w').write(s)
PY
  adb_ push "$tmp" /data/local/tmp/cb_prefs.xml >/dev/null
  adb_ shell "run-as $PKG sh -c 'mkdir -p shared_prefs && cat /data/local/tmp/cb_prefs.xml > $f'"
  adb_ shell rm -f /data/local/tmp/cb_prefs.xml
  rm -f "$tmp"
  echo "flag: cloud_backup override = $value"
}

install() {
  adb_ install -r "$APK" | tail -1
  # Play Protect may still be verifying; wait until the package is visible.
  for _ in $(seq 1 30); do adb_ shell pm path "$PKG" >/dev/null 2>&1 && break; sleep 2; done
  flag
}
uninstall() { adb_ uninstall "$PKG" >/dev/null 2>&1 || true; echo "uninstalled $PKG"; }
reinstall() { uninstall; install; }

flow() {
  local file="$1" name
  shift
  name="$(basename "$file" .yaml)"
  local out rc=0
  out="$(mktemp -d)"
  mkdir -p "$EVIDENCE/$name"
  "$MAESTRO" --device "$SERIAL" test \
    --format junit --output "$EVIDENCE/$name/junit.xml" \
    --test-output-dir "$out" \
    "$@" "$HERE/$file" || rc=$?
  # takeScreenshot files land under the test output dir; keep them as evidence.
  find "$out" -path '*takeScreenshot*' -name '*.png' -exec cp {} "$EVIDENCE/$name/" \;
  # On failure keep Maestro's own failure screenshot too.
  [[ $rc -ne 0 ]] && find "$out" -name 'screenshot-*.png' -exec cp {} "$EVIDENCE/$name/" \; || true
  rm -rf "$out"
  echo "flow $name: exit $rc"
  return $rc
}

logcat() {
  local pid
  pid="$(adb_ shell pidof "$PKG" || true)"
  if [[ -n "$pid" ]]; then adb_ logcat -d --pid="$pid" >"$1"; else adb_ logcat -d >"$1"; fi
}

# Each row: its setup (fresh install / backup) and, for "new phone" rows, the
# uninstall + reinstall between the flows.
row() {
  case "$1" in
    00)
      reinstall; flow _make_backup.yaml
      adb_ logcat -c
      local r=0; flow 00-back-up-now.yaml || r=$?
      logcat "$EVIDENCE/00-back-up-now/logcat-app.txt"; return $r ;;
    # 03: restore on a "new phone" goes Use on this device only -> "Account on this device"
    # -> "Restore from a backup" -> Look in Google Drive -> the backup found -> whose journal.
    03) reinstall; flow _make_backup.yaml; reinstall; flow 03-restore-password.yaml ;;
    08)
      reinstall; flow _make_backup.yaml; flow 08-remove-account-guard.yaml
      reinstall; flow 08b-restore-after-remove.yaml ;;
    11)
      reinstall; flow _make_backup.yaml; flag false
      local r=0; flow 11-flag-off-kept-copy.yaml || r=$?
      flag true; return $r ;;
    12)
      reinstall; adb_ logcat -c
      local r=0; flow 12-arabic-rtl.yaml || r=$?
      adb_ logcat -d -s flutter >"$EVIDENCE/12-arabic-rtl/logcat-flutter.txt"
      grep -i overflowed "$EVIDENCE/12-arabic-rtl/logcat-flutter.txt" && r=1
      return $r ;;
    13) reinstall; flow _make_backup.yaml; reinstall; flow 13-block-store-restore.yaml ;;
    # 18 needs a restored account whose backup is off ("kept · Restore"): row 03's end state.
    18) row 03; flow 18-restore-while-in-use.yaml ;;
    20) reinstall; flow _make_backup.yaml; flow 20-start-over-restore.yaml ;;
    23) reinstall; flow _make_backup.yaml; flow 23-storage-breakdown.yaml ;;
    # 24: a backup made by one device-only account, restored while another is signed in
    # (listed under "Other backups in the same cloud", then "This is <name>'s backup",
    # only ever a separate profile; replacing asks on its own page, _replace_confirm.yaml).
    # 25/26 (restore offered after signing in; an online backup from Use on this device
    # only) need an online test account: run by hand (README).
    24) reinstall; flow _make_backup.yaml; reinstall; flow 24-someone-elses-backup.yaml ;;
    *) echo "no flow for row $1 (see README: N/A or not automatable)"; return 2 ;;
  esac
}

case "${1:-}" in
  install|flag|reinstall|uninstall) "$1" ;;
  noflag) flag false ;;
  flow) shift; flow "$@" ;;
  row) row "$2" ;;
  logcat) logcat "$2" ;;
  all)
    rc=0
    for r in 00 03 13 18 20 08 11 23 24 12; do row "$r" || rc=1; done
    uninstall
    exit $rc ;;
  *) sed -n '2,14p' "$0"; exit 2 ;;
esac
