#!/bin/zsh
# Adds new strings from the code to the catalog, then fills in Spanish.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcodebuild -project Keves.xcodeproj -scheme Keves -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/strings build -quiet SWIFT_EMIT_LOC_STRINGS=YES
xcrun xcstringstool sync Shared/Resources/Localizable.xcstrings \
  --stringsdata $(find build/strings -name '*.stringsdata' | tr '\n' ' ')
python3 tools/localize.py
