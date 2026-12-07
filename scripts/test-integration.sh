#!/usr/bin/env bash
# Integration suite: UI tests that drive the app in the simulator like a user (FlasherUITests). Run before releasing to Apple.
# Usage: scripts/test-integration.sh [extra xcodebuild args, e.g. -only-testing:FlasherUITests/TranslateCopyUITests]
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="${TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5}"
start=$(date +%s)
# Part 1: the slow exhaustive data audits (unit-test target). Part 2: user-flow UI tests in the simulator.
# Both parts always run; the script fails if either did.
fail=0
run() {  # run <log> <xcodebuild args...>
  local log=$1; shift
  xcodebuild test -project Flasher.xcodeproj -destination "$DEST" "$@" 2>&1 | tee "$log" \
    | grep -E "error:|Test Case .* failed|Executed [0-9]+ tests|TEST (SUCCEEDED|FAILED)" || true
  grep -q "TEST SUCCEEDED" "$log" || fail=1
}
if [ $# -eq 0 ]; then
  run /tmp/flasher-audits.log -scheme Flasher \
    -only-testing:FlasherTests/DrillSentencesTests \
    -only-testing:FlasherTests/MoodCheckerCoverageTests/testReport
fi
run /tmp/flasher-integration.log -scheme FlasherUITests "$@"
echo "Integration suite finished in $(( $(date +%s) - start )) s (logs: /tmp/flasher-audits.log, /tmp/flasher-integration.log)"
exit $fail
