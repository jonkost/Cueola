#!/bin/bash
# Flowmingo's checks: the rule tests, a Mac build, an iPad build, and the
# test-mode pictures. The pictures land in build/snapshots: look at them.
set -e
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}

echo "== Rule tests"
(cd Core && swift test 2>&1 | grep -E "Executed .* tests|error" | tail -2)

echo "== Mac build"
xcodebuild -project Flowmingo.xcodeproj -scheme Flowmingo -destination 'platform=macOS' \
  -derivedDataPath build/dd -quiet build

echo "== iPad build"
xcodebuild -project Flowmingo.xcodeproj -scheme Flowmingo -destination 'generic/platform=iOS' \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO -quiet build

echo "== Test-mode pictures"
rm -rf build/snapshots
FLOWMINGO_SNAPSHOT="$PWD/build/snapshots" build/dd/Build/Products/Debug/Flowmingo.app/Contents/MacOS/Flowmingo >/dev/null 2>&1
cat build/snapshots/report.txt; echo
echo "ALL PASS (now look at build/snapshots)"
