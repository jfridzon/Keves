#!/bin/zsh
# Builds the app, runs it in the simulator with sample data and saves README screenshots
# in light and dark mode. Usage: scripts/screenshots.sh [simulator name]
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
SIM="${1:-iPhone 14 Pro}"
OUT=docs/screenshots
mkdir -p "$OUT"
xcodebuild -project Keves.xcodeproj -scheme Keves -destination "platform=iOS Simulator,name=$SIM" \
  -derivedDataPath build/dd build -quiet
UDID=$(xcrun simctl list devices available | grep -m1 "$SIM (" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl install "$UDID" build/dd/Build/Products/Debug-iphonesimulator/Keves.app
shoot() { # name, appearance, args...
  local name=$1 look=$2; shift 2
  xcrun simctl ui "$UDID" appearance "$look"
  xcrun simctl launch --terminate-running-process "$UDID" io.github.jfridzon.keves -demo "$@" >/dev/null
  sleep 5
  xcrun simctl io "$UDID" screenshot "$OUT/$name-$look.png" >/dev/null 2>&1
  echo "saved $OUT/$name-$look.png"
}
for look in light dark; do
  shoot today $look
  shoot progress $look -screen progress
  shoot detail $look -screen detail
  shoot editor $look -screen editor
  shoot widgets $look -gallery
done
xcrun simctl ui "$UDID" appearance light
