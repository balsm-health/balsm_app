#!/usr/bin/env bash
# Decides which CI jobs this commit needs, or whether the last green run
# already covers it.
#
#   ci-needs-build.sh <last-green-sha or empty> <base ref, e.g. origin/develop>
#
# Prints three lines for $GITHUB_OUTPUT, with the reasons on stderr:
#   dart=true|false   analyze, tests and coverage: Dart and what it reads
#   build=true|false  the web build: all of that plus native code
#   native=true|false the Android/iOS builds: only when something other than
#                     Dart, tests and assets changed (a pubspec, a platform
#                     folder, env, build tooling, or any file not known here).
#                     The web build and Analyze already prove the Dart compiles.
#                     With no green run yet, measured from the base branch,
#                     whose pushes always build both.
# A change under a package's own platform folder (app/android/, app/ios/,
# modules/<m>/ios/, …) is native only: it rebuilds but cannot move analysis,
# tests or coverage. Dart under lib/ — even lib/src/web/ — is Dart.
#
# Skipping is only safe against the last *successful* run: a skipped job counts
# as passed, so measuring from the previous push would let a docs-only commit
# turn a failed build green. Measured from the last green run, a red build
# stays red until code changes and a new run passes.
set -euo pipefail

green=${1:-}
base=${2:-}
say() { echo "$*" >&2; }

# True when pubspec $2 changed since $1 in more than its `version:` line (the
# version raise builds the same app).
pubspec_changed() {
  git diff -U0 "$1" HEAD -- "$2" | grep -E '^[+-]' | grep -vE '^(\+\+\+|---)' | grep -vE '^[+-]version:' >/dev/null
}

# Prints native=true|false for the changes since $1 (empty: cannot tell, build).
print_native() {
  local from=$1 f
  if [ -z "$from" ]; then say "No commit to compare native code with: build Android and iOS."; echo native=true; return; fi
  while IFS= read -r f; do
    [[ -z "$f" || "$f" =~ $not_native ]] && continue
    if [[ "$f" == *pubspec.yaml ]] && ! pubspec_changed "$from" "$f"; then continue; fi
    say "Android and iOS build: $f changed since $from."; echo native=true; return
  done < <(git diff --name-only "$from" HEAD -- . "${not_build[@]}"
           git diff --name-only "$from" HEAD -- "${ci_files[@]}")
  say "Only Dart, tests or assets changed since $from: skip Android and iOS."
  echo native=false
}

# Files that cannot change what CI analyzes, tests or builds. Anything else —
# Dart, assets, native android/ios code, Gradle/Xcode/pubspec settings, env
# files, this workflow — rebuilds. Unknown files rebuild too.
not_build=(
  ':(exclude)*.md'
  ':(exclude)docs/**'
  ':(exclude).claude/**'
  ':(exclude).agents/**'
  ':(exclude).cursor/**'
  ':(exclude).vscode/**'
  ':(exclude).idea/**'
  ':(exclude).github/**'
  ':(exclude)LICENSE*'
)
# Excluded above but still build-relevant: ci.yml and this script decide what
# runs.
ci_files=(.github/workflows/ci.yml .github/scripts/ci-needs-build.sh .github/actions)
not_native='^((app|modules/[^/]+|packages/[^/]+)/(lib|test)/|test/|app/assets/)'

if [ -z "$green" ]; then
  say "No earlier green run on this pull request: run everything."
  printf 'dart=true\nbuild=true\n'
  print_native "$(git merge-base "$base" HEAD 2>/dev/null || true)"; exit 0
fi
if ! git cat-file -e "$green^{commit}" 2>/dev/null || ! git merge-base --is-ancestor "$green" HEAD; then
  say "Last green run ($green) is not in this branch's history (force-push?): run everything."
  printf 'dart=true\nbuild=true\n'
  print_native "$(git merge-base "$base" HEAD 2>/dev/null || true)"; exit 0
fi

changed=$(git diff --name-only "$green" HEAD -- . "${not_build[@]}")
# Anything under app/assets/ ships in the bundle, .md files included.
changed+=$'\n'$(git diff --name-only "$green" HEAD -- "${ci_files[@]}" app/assets)

# A Flutter platform folder directly under a package root.
native='^(app|modules/[^/]+|packages/[^/]+)/(android|ios|macos|linux|windows|web)/'

dart=(); native_only=()
while IFS= read -r f; do
  [ -z "$f" ] && continue
  if [[ "$f" == *pubspec.yaml ]] && ! pubspec_changed "$green" "$f"; then continue; fi
  # ci.yml and this script decide what runs, so they count as both.
  if [[ "$f" =~ $native ]]; then native_only+=("$f"); else dart+=("$f"); fi
done <<< "$(printf '%s\n' "$changed" | sort -u)"

if [ ${#dart[@]} -gt 0 ]; then
  say "Dart-relevant changes since the last green run ($green):"
  printf '  %s\n' "${dart[@]:0:20}" >&2
fi
if [ ${#native_only[@]} -gt 0 ]; then
  say "Native-only changes since the last green run ($green):"
  printf '  %s\n' "${native_only[@]:0:20}" >&2
fi
if [ ${#dart[@]} -eq 0 ] && [ ${#native_only[@]} -eq 0 ]; then
  say "Nothing build-relevant changed since the last green run ($green): skip."
fi

has_dart=false; [ ${#dart[@]} -gt 0 ] && has_dart=true
has_build=false; [ ${#dart[@]} -gt 0 ] || [ ${#native_only[@]} -gt 0 ] && has_build=true
printf 'dart=%s\nbuild=%s\n' "$has_dart" "$has_build"
print_native "$green"
