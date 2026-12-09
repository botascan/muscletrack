#!/usr/bin/env bash
# Runs tests on the shared iPhone simulator, one run at a time across all agents.
#
# The brief allows one simulator build at a time, and every agent regenerates the same
# MuscleTrack.xcodeproj, so project generation, the build and the test run all happen under
# one machine-wide lock (`lockf`). Callers wait their turn (up to 60 minutes).
#
# Usage:  ios/Scripts/sim-test.sh <derived-data-path> [xcodebuild test arguments...]
#   e.g.  ios/Scripts/sim-test.sh /tmp/dd-me -only-testing:MuscleTrackUITests/LoggingUITests
# Prints our diagnostics, test results and audit issues; the full log is <dd>/sim-test.log.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
source "$(dirname "${BASH_SOURCE[0]}")/sim-env.sh"
DEVICE="$(muscletrack_sim_id)"
[[ -n "$DEVICE" ]] || { echo "No iPhone simulator found. Set MUSCLETRACK_SIM_ID to a simulator UDID." >&2; exit 1; }
DERIVED="${1:?derived data path required}"
shift
mkdir -p "$DERIVED"
LOG="$DERIVED/sim-test.log"
RESULT="$DERIVED/sim-test-$(date +%Y%m%d-%H%M%S).xcresult"

cd "$ROOT"
echo "Waiting for the simulator lock..."
lockf -t 3600 "$LOCK" /bin/bash -c '
  set -o pipefail
  xcodegen generate --spec ios/project.yml --quiet || exit 1
  xcodebuild test -project ios/MuscleTrack.xcodeproj -scheme MuscleTrack \
    -destination "platform=iOS Simulator,id='"$DEVICE"'" \
    -derivedDataPath "'"$DERIVED"'" -resultBundlePath "'"$RESULT"'" "$@" >"'"$LOG"'" 2>&1
' _ "$@"
STATUS=$?
grep -E -e "^$ROOT/ios/[^:]+:[0-9]+:([0-9]+:)? (warning|error):" -e "✘" -e "Test run with" \
  -e "Test Case .*(passed|failed)" -e "Audit issue" -e "\*\* TEST" -e "error: " "$LOG" \
  | grep -v "/.build/" | awk '!seen[$0]++' | tail -80
echo "exit=$STATUS log=$LOG result=$RESULT"
exit $STATUS
