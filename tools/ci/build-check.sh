#!/usr/bin/env bash
# First compile check. Needs no Apple account and no secrets.
#   1. checks the string catalogs
#   2. builds the app for the iPhone simulator and runs the unit tests
#   3. packs the simulator app as build/out/BeforeCam-simulator.tar.gz
# Logs land in build/logs/. Run tools/ci/generate-project.sh first.
#   bash tools/ci/build-check.sh
set -uo pipefail

cd "$(dirname "$0")/../.."
mkdir -p build/logs build/out
status=0

echo "== String catalogs"
if command -v python3 >/dev/null 2>&1; then
  python3 tools/l10n/check_catalog.py \
    --catalog BeforeCam/Resources/Localizable.xcstrings --strict 2>&1 | tee build/logs/strings.log
  [ "${PIPESTATUS[0]}" -eq 0 ] || { echo "error: string catalog check failed"; status=1; }
else
  echo "python3 not found, skipping the string catalog check"
fi

echo "== Picking an iPhone simulator"
xcrun simctl list devices available > build/logs/simulators.log 2>&1
UDID="$(grep -E '^[[:space:]]+iPhone' build/logs/simulators.log | head -1 \
  | grep -oE '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' | head -1)"
if [ -z "$UDID" ]; then
  echo "error: no iPhone simulator on this machine. Available devices:"
  cat build/logs/simulators.log
  exit 1
fi
grep "$UDID" build/logs/simulators.log | head -1

echo "== Build and unit tests (simulator, unsigned)"
xcodebuild test \
  -project BeforeCam.xcodeproj \
  -scheme BeforeCam \
  -destination "id=$UDID" \
  -derivedDataPath build/DerivedData \
  -collect-test-diagnostics never \
  -test-timeouts-enabled YES \
  -default-test-execution-time-allowance 60 \
  CODE_SIGNING_ALLOWED=NO \
  > build/logs/build.log 2>&1
xcode_status=$?

# Show what matters; the full log is uploaded with the run.
grep -E "error:|warning: .*BeforeCam|Test Suite|Test Case .* failed|Executed|\*\* (BUILD|TEST)" build/logs/build.log \
  | sort -u | head -300

if [ "$xcode_status" -ne 0 ] || ! grep -q "TEST SUCCEEDED" build/logs/build.log; then
  errors="$(grep -c "error:" build/logs/build.log || true)"
  echo "error: build or tests failed ($errors lines with 'error:'). Full log: build/logs/build.log"
  echo "== Last 60 lines of the log"
  tail -60 build/logs/build.log
  status=1
fi

APP="build/DerivedData/Build/Products/Debug-iphonesimulator/BeforeCam.app"
if [ -d "$APP" ]; then
  tar -czf build/out/BeforeCam-simulator.tar.gz -C "$(dirname "$APP")" BeforeCam.app
  echo "== Simulator app: build/out/BeforeCam-simulator.tar.gz ($(du -h build/out/BeforeCam-simulator.tar.gz | cut -f1))"
else
  echo "No simulator app was produced."
fi

[ "$status" -eq 0 ] && echo "== BUILD CHECK PASSED"
exit "$status"
