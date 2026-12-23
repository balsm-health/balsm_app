#!/usr/bin/env bash
# What a release tag ships, as Markdown on stdout: the version, build number,
# backend and destinations, then the changelog notes. Promote shows it before
# the release is approved, and release.yml in the run's summary and as the
# GitHub Release's description, so all three say the same.
#
#   release_overview.sh <tag> <build-number> [path to changelog.py]
#
# Run it in a full checkout (history and tags) of the commit being released.
# It collects the notes there, which edits files: use a scratch checkout.
set -euo pipefail

TAG="$1"
BUILD="$2"
CHANGELOG_PY="${3:-.github/scripts/changelog.py}"

VERSION="${TAG#v}"; VERSION="${VERSION%%-*}"
case "$TAG" in
  *-alpha.*) CHANNEL=alpha; BACKEND=staging; TO='Firebase `alpha-testers`' ;;
  *-beta.*)  CHANNEL=beta;  BACKEND=staging; TO='Firebase `beta-testers`' ;;
  *)         CHANNEL=production; BACKEND=production
             TO='App Store, Google Play, Huawei AppGallery, app.balsm.health, Firebase `production`' ;;
esac

python3 -I "$CHANGELOG_PY" collect --as "$VERSION" >&2
NOTES="$(awk -v h="## [$VERSION]" 'index($0, h) == 1 { on = 1; next } /^## \[/ { on = 0 } on' CHANGELOG.md)"
[ -n "${NOTES//[[:space:]]/}" ] || { echo "::error::CHANGELOG.md has no notes for $VERSION" >&2; exit 1; }

cat <<MD
| Version | Build | Channel | Backend | Goes to |
|---|---|---|---|---|
| **$VERSION** | **$BUILD** | $CHANNEL | $BACKEND | $TO |
MD

# The short texts patients read in the stores, when written for this version.
if [ "$CHANNEL" = production ]; then
  printf '\n## Store "What'"'"'s new"\n'
  for lang in en ar; do
    f="docs/store/whats-new/$VERSION.$lang.txt"
    if [ -f "$f" ]; then
      printf '\n**%s**\n\n```\n%s\n```\n' "$lang" "$(cat "$f")"
    else
      printf '\n**%s**: `%s` is not written.\n' "$lang" "$f"
    fi
  done
fi

printf '\n## Release notes\n%s\n' "$NOTES"
