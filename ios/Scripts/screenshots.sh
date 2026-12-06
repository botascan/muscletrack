#!/usr/bin/env bash
# Screenshots of every main screen in light, dark and the largest accessibility text size, on
# the shared simulator, under the same machine-wide lock as sim-test.sh.
#
# Builds the Debug app, installs it, then launches it once per screen and appearance with the
# DEBUG launch arguments (-ui-testing -skip-onboarding -persona -today -tab -sheet), so the
# store is in memory and synthetic. Restores the simulator's appearance and text size after.
#
# Usage:  ios/Scripts/screenshots.sh <derived-data-path> <output-dir> [persona]
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
source "$(dirname "${BASH_SOURCE[0]}")/sim-env.sh"
DEVICE="$(muscletrack_sim_id)"
[[ -n "$DEVICE" ]] || { echo "No iPhone simulator found. Set MUSCLETRACK_SIM_ID to a simulator UDID." >&2; exit 1; }
DERIVED="${1:?derived data path required}"
OUT="${2:?output directory required}"
PERSONA="${3:-steadyGainer}"
TODAY="${MUSCLETRACK_TODAY:-2026-12-06}"
BUNDLE="local.muscletrack.dev.MuscleTrack"
mkdir -p "$DERIVED" "$OUT"
LOG="$DERIVED/screenshots.log"

cd "$ROOT"
echo "Waiting for the simulator lock..."
lockf -t 3600 "$LOCK" /bin/bash -c '
  set -o pipefail
  ROOT="$1"; DEVICE="$2"; DERIVED="$3"; OUT="$4"; PERSONA="$5"; TODAY="$6"; BUNDLE="$7"
  xcodegen generate --spec ios/project.yml --quiet || exit 1
  xcodebuild build -project ios/MuscleTrack.xcodeproj -scheme MuscleTrack \
    -destination "platform=iOS Simulator,id=$DEVICE" -derivedDataPath "$DERIVED" \
    >"$DERIVED/screenshots-build.log" 2>&1 || { echo "build failed"; exit 1; }
  APP="$DERIVED/Build/Products/Debug-iphonesimulator/MuscleTrack.app"
  xcrun simctl boot "$DEVICE" 2>/dev/null
  xcrun simctl bootstatus "$DEVICE" -b >/dev/null
  xcrun simctl install "$DEVICE" "$APP" || exit 1
  xcrun simctl status_bar "$DEVICE" override --time 9:41 --batteryState charged \
    --batteryLevel 100 --cellularBars 4 --wifiBars 3

  shoot() {  # name, launch arguments...
    local name="$1"; shift
    xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null
    xcrun simctl launch "$DEVICE" "$BUNDLE" "$@" >/dev/null || return 1
    sleep 6
    xcrun simctl io "$DEVICE" screenshot --type=png "$OUT/$name.png" >/dev/null 2>&1
    echo "$OUT/$name.png"
  }

  BASE=(-ui-testing -skip-onboarding -persona "$PERSONA" -today "$TODAY")
  # The first launch after an install is slow; let it finish before the first screenshot.
  xcrun simctl launch "$DEVICE" "$BUNDLE" "${BASE[@]}" >/dev/null && sleep 8
  for look in light dark ax5; do
    case $look in
      light) xcrun simctl ui "$DEVICE" appearance light
             xcrun simctl ui "$DEVICE" content_size large ;;
      dark)  xcrun simctl ui "$DEVICE" appearance dark
             xcrun simctl ui "$DEVICE" content_size large ;;
      ax5)   xcrun simctl ui "$DEVICE" appearance light
             xcrun simctl ui "$DEVICE" content_size accessibility-extra-extra-extra-large ;;
    esac
    shoot "onboarding-$look" -ui-testing -today "$TODAY"
    for tab in today progress coach food; do
      shoot "$tab-$look" "${BASE[@]}" -tab "$tab"
    done
    shoot "log-$look" "${BASE[@]}" -sheet log
    shoot "settings-$look" "${BASE[@]}" -sheet settings
  done
  xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null
  xcrun simctl ui "$DEVICE" appearance light
  xcrun simctl ui "$DEVICE" content_size large
  xcrun simctl status_bar "$DEVICE" clear
' _ "$ROOT" "$DEVICE" "$DERIVED" "$OUT" "$PERSONA" "$TODAY" "$BUNDLE" 2>&1 | tee "$LOG"
exit "${PIPESTATUS[0]}"
