#!/usr/bin/env bash
# Adds the strings used in source to the String Catalogs.
#
# Xcode updates catalogs in the IDE only. After a command-line build, this script finds the
# `.stringsdata` files the compiler emitted for the app target and for GainUI in a derived
# data folder and merges them with `xcstringstool sync`:
#
#   app target -> ios/App/Resources/Localizable.xcstrings
#   GainUI     -> ios/Packages/GainUI/Sources/GainUI/Resources/Localizable.xcstrings
#
# Strings no longer in source are marked stale (translations are kept).
#
# Usage:  ios/Scripts/sync-strings.sh [derived-data-path]
#         default derived data: ios/.build-dd (as used by build-check.sh)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
IOS="$ROOT/ios"
DERIVED="${1:-$IOS/.build-dd}"
INTERMEDIATES="$DERIVED/Build/Intermediates.noindex"

if [[ ! -d "$INTERMEDIATES" ]]; then
  echo "No build products in $DERIVED. Run ios/Scripts/build-check.sh first." >&2
  exit 1
fi

# Prints the .stringsdata files of one target, from a single architecture so the same
# string is not listed twice. Generated sources (asset and string symbols, App Shortcuts
# metadata) are skipped: they carry no source strings.
#   $1 = project folder under Intermediates.noindex (MuscleTrack.build, GainUI.build)
#   $2... = the target's build folder names; Xcode names a package target `<Name>-t.build`.
stringsdata_for() {
  local project="$1"
  shift
  local objects="" target candidate
  for target in "$@"; do
    candidate="$(find "$INTERMEDIATES/$project" -type d -path "*/$target/Objects-normal/*" \
      2>/dev/null | sort | head -1)"
    if [[ -n "$candidate" ]]; then
      objects="$candidate"
      break
    fi
  done
  if [[ -z "$objects" ]]; then
    return 0
  fi
  find "$objects" -maxdepth 1 -name "*.stringsdata" \
    -not -name "GeneratedAssetSymbols*" \
    -not -name "GeneratedStringSymbols*" \
    -not -name "ExtractedAppShortcutsMetadata*" | sort
}

# Merges the given .stringsdata files into a catalog. $1 = label, $2 = catalog, rest = files.
sync_catalog() {
  local label="$1" catalog="$2"
  shift 2
  if [[ $# -eq 0 ]]; then
    echo "$label: no .stringsdata found; build first (SWIFT_EMIT_LOC_STRINGS)." >&2
    return 1
  fi
  local args=()
  for file in "$@"; do
    args+=(--stringsdata "$file")
  done
  xcrun xcstringstool sync "$catalog" "${args[@]}"
  local count
  count="$(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["strings"]))' "$catalog")"
  echo "$label: synced $# stringsdata files into ${catalog#"$ROOT/"} ($count strings)."
}

APP_FILES=()
while IFS= read -r line; do APP_FILES+=("$line"); done < <(stringsdata_for "MuscleTrack.build" "MuscleTrack.build")
GAINUI_FILES=()
while IFS= read -r line; do GAINUI_FILES+=("$line"); done < <(stringsdata_for "GainUI.build" "GainUI-t.build" "GainUI.build")

STATUS=0
sync_catalog "App" "$IOS/App/Resources/Localizable.xcstrings" "${APP_FILES[@]+"${APP_FILES[@]}"}" || STATUS=1
sync_catalog "GainUI" "$IOS/Packages/GainUI/Sources/GainUI/Resources/Localizable.xcstrings" \
  "${GAINUI_FILES[@]+"${GAINUI_FILES[@]}"}" || STATUS=1
exit "$STATUS"
