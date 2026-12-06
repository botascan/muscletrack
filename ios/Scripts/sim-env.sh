#!/usr/bin/env bash
# Shared settings for sim-test.sh, build-check.sh and screenshots.sh. Sourced, not run.
#
# MUSCLETRACK_SIM_LOCK  lock file that serialises builds and simulator runs across agents
#                       (default: muscletrack-sim.lock in $TMPDIR).
# MUSCLETRACK_SIM_ID    simulator UDID (default: a booted iPhone, else the first iPhone of
#                       the newest installed iOS runtime).

TMP_DIR="${TMPDIR:-/tmp}"
LOCK="${MUSCLETRACK_SIM_LOCK:-${TMP_DIR%/}/muscletrack-sim.lock}"

muscletrack_sim_id() {
  if [[ -n "${MUSCLETRACK_SIM_ID:-}" ]]; then
    echo "$MUSCLETRACK_SIM_ID"
    return
  fi
  xcrun simctl list devices available | awk '
    /^-- iOS / { section++; next }
    /iPhone/ && match($0, /\([0-9A-F-]{36}\)/) {
      id = substr($0, RSTART + 1, RLENGTH - 2)
      if ($0 ~ /\(Booted\)/ && booted == "") booted = id
      first[section] = (first[section] == "" ? id : first[section])
      last = section
    }
    END { if (booted != "") print booted; else if (last != "") print first[last] }'
}
