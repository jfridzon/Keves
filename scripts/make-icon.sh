#!/bin/bash
# Renders the app icon from Shared/UI/KevesMark.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
out="$(mktemp -d)/make-icon"
xcrun swiftc -parse-as-library -O tools/make-icon.swift Shared/UI/KevesMark.swift -o "$out"
"$out"
