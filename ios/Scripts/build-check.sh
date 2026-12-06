#!/usr/bin/env bash
# Compile-checks every target without a simulator runtime.
#
# Regenerates the Xcode project from ios/project.yml, runs `xcodebuild build-for-testing`
# for a generic iOS Simulator destination, then prints the warnings and errors that come
# from our own sources (SDK and tooling noise filtered out) and the result line.
#
# Usage:  ios/Scripts/build-check.sh [derived-data-path]
#         default derived data: ios/.build-dd (ignored by the root .gitignore)
# Exit status is xcodebuild's. The full log is kept at <derived-data>/build-check.log.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
IOS="$ROOT/ios"
DERIVED="${1:-$IOS/.build-dd}"
mkdir -p "$DERIVED"
DERIVED="$(cd "$DERIVED" && pwd -P)"
LOG="$DERIVED/build-check.log"

cd "$ROOT"
# Same machine-wide lock as sim-test.sh: agents share one generated project.
source "$(dirname "${BASH_SOURCE[0]}")/sim-env.sh"
echo "Waiting for the build lock, then generating and building (log: $LOG)"
set +e
lockf -t 3600 "$LOCK" /bin/bash -c '
  xcodegen generate --spec ios/project.yml --quiet || exit 1
  xcodebuild build-for-testing -project ios/MuscleTrack.xcodeproj -scheme MuscleTrack \
    -destination "generic/platform=iOS Simulator" -derivedDataPath "$1" >"$2" 2>&1
' _ "$DERIVED" "$LOG"
STATUS=$?
set -e

# Diagnostics located in our source folders, excluding anything under derived data or
# package build directories, plus diagnostics inside macro expansions (only our sources are
# compiled, so those are ours too). Duplicates (one per architecture) are removed.
OURS="$(grep -E -e "^$IOS/(App|Packages|Tests|Widgets|Watch|WatchWidgets|Scripts)/[^:]+:[0-9]+:([0-9]+:)? (warning|error):" \
  -e "^macro expansion [^:]+:[0-9]+:[0-9]+: (warning|error):" "$LOG" \
  | grep -v -e "/.build/" -e "/.build-dd/" -e "/DerivedData/" \
  | sort -u || true)"

# Target-level warnings without a file location, minus known tooling noise.
TARGET_WARNINGS="$(grep -E "^(warning|error): .*\(in target '(MuscleTrack|MuscleTrackTests|MuscleTrackUITests|GainCore|GainData|GainUI)'" "$LOG" \
  | grep -v -e "Metadata extraction skipped" -e "Run script build phase" \
  | sort -u || true)"

WARNINGS=0
ERRORS=0
if [[ -n "$OURS" ]]; then
  WARNINGS=$(grep -c ": warning:" <<<"$OURS" || true)
  ERRORS=$(grep -c ": error:" <<<"$OURS" || true)
  echo
  echo "Diagnostics from our sources:"
  echo "$OURS"
fi
if [[ -n "$TARGET_WARNINGS" ]]; then
  echo
  echo "Target diagnostics:"
  echo "$TARGET_WARNINGS"
  WARNINGS=$((WARNINGS + $(grep -c "^warning:" <<<"$TARGET_WARNINGS" || true)))
  ERRORS=$((ERRORS + $(grep -c "^error:" <<<"$TARGET_WARNINGS" || true)))
fi

if [[ "$STATUS" -ne 0 ]]; then
  echo
  echo "Failed build commands:"
  sed -n '/^The following build commands failed:/,/failure/p' "$LOG" | sed '1d'
fi

echo
echo "Warnings from our code: $WARNINGS. Errors: $ERRORS."
RESULT="$(grep -E '^\*\* (TEST )?BUILD (SUCCEEDED|FAILED|INTERRUPTED) \*\*' "$LOG" | tail -1 || true)"
if [[ -z "$RESULT" ]]; then
  echo "No result line; last lines of the log:"
  tail -20 "$LOG"
else
  echo "$RESULT"
fi
exit "$STATUS"
