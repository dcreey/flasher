#!/usr/bin/env bash
# CI suite: fast unit tests (FlasherTests). Run before every TestFlight upload or push to GitHub. Target: under 5 minutes.
# The slow exhaustive audits (DrillSentencesTests x3, MoodCheckerCoverageTests.testReport) are skipped here and run in scripts/test-integration.sh.
# Usage: scripts/test-ci.sh [extra xcodebuild args, e.g. -only-testing:FlasherTests/CopyFeedbackTests]
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="${TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5}"
start=$(date +%s)
xcodebuild test \
  -project Flasher.xcodeproj -scheme Flasher \
  -destination "$DEST" \
  -only-testing:FlasherTests \
  -parallel-testing-enabled NO \
  -skip-testing:FlasherTests/DrillSentencesTests/testMostCommonVerbsInEveryDrillTense \
  -skip-testing:FlasherTests/DrillSentencesTests/testRarerVerbsAreWellFormed \
  -skip-testing:FlasherTests/DrillSentencesTests/testSentenceVariantsPassTheChecker \
  -skip-testing:FlasherTests/MoodCheckerCoverageTests/testReport \
  "$@" 2>&1 | tee /tmp/flasher-ci.log | grep -E "error:|Test Case .* failed|Executed [0-9]+ tests|TEST (SUCCEEDED|FAILED)" || true

echo "CI suite finished in $(( $(date +%s) - start )) s (full log: /tmp/flasher-ci.log)"
grep -q "TEST SUCCEEDED" /tmp/flasher-ci.log
