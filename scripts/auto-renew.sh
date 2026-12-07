#!/bin/zsh
# Keeps Keves installed for good on a free Apple account.
#
#   scripts/auto-renew.sh on     check every 30 minutes, reinstall when needed
#   scripts/auto-renew.sh off    stop
#   scripts/auto-renew.sh log    show what it did
#
# Free signatures last 7 days. This Mac renews them over Wi-Fi a few days early,
# so the app on the phone never stops opening. Your data is kept.
#
# macOS does not let background jobs read Desktop or Documents, so the job works
# from its own copy in ~/Library/Application Support/Keves, which pulls new
# versions from GitHub before each install.
set -euo pipefail
cd "$(dirname "$0")/.."
SOURCE=$PWD
REPO="$HOME/Library/Application Support/Keves/source"
PREFIX=$( (cat Config/Base.xcconfig Config/Local.xcconfig 2>/dev/null || true) | sed -nE 's/^KEVES_ID_PREFIX *= *(.*)$/\1/p' | tail -1)
LABEL="$PREFIX.keves.renew"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/Keves/renew.log"
mkdir -p "$(dirname "$LOG")" "$HOME/Library/LaunchAgents"

case "${1:-on}" in
  on)
    URL=$(git -C "$SOURCE" remote get-url origin 2>/dev/null || echo "$SOURCE")
    if [[ ! -d "$REPO/.git" ]]; then
      mkdir -p "$(dirname "$REPO")"
      git clone --quiet "$URL" "$REPO"
    fi
    [[ -f "$SOURCE/Config/Local.xcconfig" ]] && cp "$SOURCE/Config/Local.xcconfig" "$REPO/Config/Local.xcconfig"
    cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/bin/zsh</string><string>$REPO/scripts/install.sh</string></array>
  <key>StartInterval</key><integer>1800</integer>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    <key>KEVES_PULL</key><string>1</string>
  </dict>
</dict>
</plist>
PLIST
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$PLIST"
    echo "Auto-renew is on, working from $REPO. Log: $LOG"
    ;;
  off)
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
    rm -f "$PLIST"
    echo "Auto-renew is off."
    ;;
  log)
    tail -n 30 "$LOG" 2>/dev/null || echo "Nothing yet."
    ;;
  *)
    echo "Usage: scripts/auto-renew.sh on|off|log"; exit 2
    ;;
esac
