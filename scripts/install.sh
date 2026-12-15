#!/bin/zsh
# Builds Keves and installs it on your iPhone with a free Apple account.
#
#   scripts/install.sh           install if needed (new code, or the 7-day signature is running out)
#   scripts/install.sh --force   install now
#
# Needs, once: your Apple ID signed in to Xcode (Settings > Accounts), the iPhone
# paired with this Mac, and Developer Mode on. After that it works over Wi-Fi.
# scripts/auto-renew.sh runs this every 30 minutes so the app never expires.
set -uo pipefail
cd "$(dirname "$0")/.."
REPO=$PWD
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
STATE="$REPO/.renew"
mkdir -p "$STATE"
FORCE=0; [[ "${1:-}" == "--force" ]] && FORCE=1
# Renew as soon as a day has passed, so any day the Mac and the iPhone meet restarts the 7 days.
RENEW_BELOW=$(( 6 * 86400 ))

log() { print -r -- "$(date '+%Y-%m-%d %H:%M:%S') $*"; }
notify() { osascript -e "display notification \"$1\" with title \"Keves\"" 2>/dev/null || true; }

# The auto-renew copy follows GitHub, so new versions reach the phone by themselves.
[[ "${KEVES_PULL:-0}" == 1 ]] && git pull --quiet --ff-only 2>/dev/null

# 1. Team: read the personal team Xcode created when you signed in.
if ! grep -q '^DEVELOPMENT_TEAM *= *[A-Z0-9]' Config/Local.xcconfig 2>/dev/null; then
  TEAM=$(defaults export com.apple.dt.Xcode - 2>/dev/null | python3 -c '
import plistlib, sys
data = plistlib.loads(sys.stdin.buffer.read())
found = []
def walk(x):
    if isinstance(x, dict):
        if "teamID" in x:
            found.append((0 if x.get("isFreeProvisioningTeam") or "Personal" in str(x.get("teamType", "")) else 1, x["teamID"]))
        for v in x.values(): walk(v)
    elif isinstance(x, list):
        for v in x: walk(v)
walk(data)
print(sorted(found)[0][1] if found else "")
')
  if [[ -z "$TEAM" ]]; then
    log "No Apple ID in Xcode yet. Open Xcode > Settings > Accounts and sign in."
    exit 0
  fi
  { grep -v '^DEVELOPMENT_TEAM' Config/Local.xcconfig 2>/dev/null; print "DEVELOPMENT_TEAM = $TEAM"; } > Config/Local.xcconfig.tmp
  mv Config/Local.xcconfig.tmp Config/Local.xcconfig
  log "Using team $TEAM"
fi

# 2. iPhone: the first paired iPhone that is reachable now, by cable or Wi-Fi.
DEVICES=$(mktemp)
xcrun devicectl list devices --json-output "$DEVICES" >/dev/null 2>&1
read -r DEVICE_ID DEVICE_UDID <<<"$(python3 - "$DEVICES" <<'PY'
import json, sys
try:
    devices = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception:
    devices = []
for d in devices:
    hw, conn = d.get("hardwareProperties", {}), d.get("connectionProperties", {})
    if hw.get("platform") == "iOS" and hw.get("reality") == "physical" \
       and conn.get("pairingState") == "paired" and conn.get("tunnelState") != "unavailable":
        print(d["identifier"], hw.get("udid", ""))
        break
PY
)"
rm -f "$DEVICES"
if [[ -z "${DEVICE_ID:-}" ]]; then
  log "iPhone not reachable. It needs to be on the same Wi-Fi, or plugged in."
  EXPIRES=$(cat "$STATE/expires" 2>/dev/null || echo 0)
  LEFT=$(( EXPIRES - $(date +%s) ))
  # Warn once a day when the signature is close to running out.
  if (( EXPIRES > 0 && LEFT < 2 * 86400 )) && [[ "$(cat "$STATE/warned" 2>/dev/null)" != "$(date +%F)" ]]; then
    notify "Keves needs to renew. Bring your iPhone near this Mac, on the same Wi-Fi."
    date +%F > "$STATE/warned"
  fi
  exit 0
fi

BUNDLE=$( (cat Config/Base.xcconfig Config/Local.xcconfig 2>/dev/null || true) | sed -nE 's/^KEVES_ID_PREFIX *= *(.*)$/\1/p' | tail -1).keves

# 3. Backup: once a day, copy the app's latest backup to this Mac over the local network.
# Keeps 60 days in ~/Library/Application Support/Keves/backups. Never committed.
BACKUPS="$HOME/Library/Application Support/Keves/backups"
TODAY_BACKUP="$BACKUPS/keves-$(date +%F).json"
if [[ ! -s "$TODAY_BACKUP" ]]; then
  mkdir -p "$BACKUPS"
  if xcrun devicectl device copy from --device "$DEVICE_ID" --domain-type appDataContainer \
       --domain-identifier "$BUNDLE" --source Documents/Backups/latest.json \
       --destination "$TODAY_BACKUP.part" >/dev/null 2>&1 && [[ -s "$TODAY_BACKUP.part" ]]; then
    mv "$TODAY_BACKUP.part" "$TODAY_BACKUP"
    log "Backed up to $TODAY_BACKUP"
    ls -1 "$BACKUPS"/keves-*.json(N) | sort | head -n -60 2>/dev/null | while read -r old; do rm -f "$old"; done
  else
    rm -f "$TODAY_BACKUP.part"
  fi
fi

# 4. Decide: new code, or a day has passed since the last signature.
HEAD=$(git rev-parse HEAD 2>/dev/null || echo none)
NOW=$(date +%s)
EXPIRES=$(cat "$STATE/expires" 2>/dev/null || echo 0)
INSTALLED=$(cat "$STATE/commit" 2>/dev/null || echo "")
if (( FORCE == 0 )) && [[ "$INSTALLED" == "$HEAD" ]] && (( EXPIRES - NOW > RENEW_BELOW )); then
  exit 0
fi
log "Installing $HEAD on $DEVICE_ID (signature expires $(date -r $EXPIRES '+%b %d' 2>/dev/null || echo never))"

# A fresh profile restarts the 7 days. Check Xcode still has an active Apple ID
# session before deleting cached profiles or building with -allowProvisioningUpdates.
HAS_ACCOUNT=$(defaults export com.apple.dt.Xcode - 2>/dev/null | python3 -c '
import plistlib, sys
try:
    data = plistlib.loads(sys.stdin.buffer.read())
    lists = data.get("DVTDeveloperAccountManagerAppleIDLists", {})
    print("1" if any(isinstance(v, list) and len(v) > 0 for v in lists.values()) else "0")
except Exception:
    print("0")
')
# Newer Xcode versions can keep the session where this check doesn't see it, so it is
# only a hint for the log. Removing cached profiles on this Mac is safe either way: the
# app on the iPhone keeps working until its own profile runs out.
[[ "$HAS_ACCOUNT" != "1" ]] && log "No Apple ID session found in Xcode's settings; trying anyway."
if (( EXPIRES - NOW < RENEW_BELOW )); then
  for dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" "$HOME/Library/MobileDevice/Provisioning Profiles"; do
    [[ -d "$dir" ]] || continue
    for p in "$dir"/*.mobileprovision(N); do
      if security cms -D -i "$p" 2>/dev/null | grep -q "\.$BUNDLE"; then rm -f "$p"; fi
    done
  done
fi

# 5. Build and install.
BUILD="$REPO/build/device"
if ! xcodebuild -project Keves.xcodeproj -scheme Keves -configuration Release \
     -destination "id=$DEVICE_UDID" -derivedDataPath "$BUILD" \
     -allowProvisioningUpdates -allowProvisioningDeviceRegistration build -quiet; then
  log "Build failed."
  if [[ "$HAS_ACCOUNT" != "1" ]] && (( EXPIRES - NOW < 2 * 86400 )); then
    notify "Keves can't renew. Check Xcode > Settings > Accounts, then run scripts/install.sh --force."
  else
    (( EXPIRES - NOW < 86400 )) && notify "Couldn't renew Keves. Open Terminal and run scripts/install.sh --force."
  fi
  exit 1
fi
APP="$BUILD/Build/Products/Release-iphoneos/Keves.app"
if ! xcrun devicectl device install app --device "$DEVICE_ID" "$APP" >/dev/null; then
  log "Install failed. Is the iPhone unlocked?"
  exit 1
fi

NEW_EXPIRES=$(security cms -D -i "$APP/embedded.mobileprovision" 2>/dev/null | python3 -c '
import plistlib, sys
print(int(plistlib.loads(sys.stdin.buffer.read())["ExpirationDate"].timestamp()))' 2>/dev/null || echo $(( NOW + 6 * 86400 )))
print "$NEW_EXPIRES" > "$STATE/expires"
print "$HEAD" > "$STATE/commit"
log "Installed. Good until $(date -r $NEW_EXPIRES '+%b %d %H:%M')."
[[ -z "$INSTALLED" ]] && notify "Keves is on your iPhone."
exit 0
