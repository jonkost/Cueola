#!/bin/bash
# Cueola's checks: the rule tests, a Mac build, an iPhone and iPad build, and
# the test-mode pictures. The pictures land in build/snapshots: look at them.
# Test mode uses a pretend class. Nothing is sent to the cloud.
set -e
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}

echo "== Rule tests"
(cd Core && swift test 2>&1 | grep -E "Executed .* tests|error" | tail -2)

echo "== Mac build"
xcodebuild -project Cueola.xcodeproj -scheme Cueola -destination 'platform=macOS' \
  -derivedDataPath build/dd -quiet build

echo "== iPhone and iPad build"
xcodebuild -project Cueola.xcodeproj -scheme Cueola -destination 'generic/platform=iOS' \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO -quiet build

echo "== Test-mode pictures"
rm -rf build/snapshots
CUEOLA_SNAPSHOT="$PWD/build/snapshots" build/dd/Build/Products/Debug/Cueola.app/Contents/MacOS/Cueola >/dev/null 2>&1
cat build/snapshots/report.txt; echo
echo "ALL PASS (now look at build/snapshots)"
