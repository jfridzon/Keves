# Install

Keves installs from source with a free Apple account. A free account signs apps for 7 days, so a small job on your Mac renews the signature over Wi-Fi a few days early. The app never stops opening and your data is kept.

You need a Mac with Xcode 26 or newer and an iPhone on iOS 26 or newer.

## Once

1. **Get the code.**
   ```bash
   git clone https://github.com/jfridzon/keves.git
   cd keves
   ```
   If you are not the author, put your own identifier in `Config/Local.xcconfig` (it is ignored by git), because each free account needs identifiers no one else has used:
   ```text
   KEVES_ID_PREFIX = io.github.yourname
   ```
2. **Sign in to Xcode.** Open Xcode, then **Settings › Accounts › + › Apple Account**. This creates your free "Personal Team".
3. **Pair the iPhone.** Connect it with a cable, unlock it and tap **Trust**.
4. **Turn on Developer Mode** on the iPhone: **Settings › Privacy & Security › Developer Mode**. It restarts; confirm with your passcode.
5. **Install.**
   ```bash
   scripts/install.sh --force
   ```
6. **Trust the app** on the iPhone, the first time only: **Settings › General › VPN & Device Management ›** your Apple account **› Trust**.
7. **Turn on auto-renew.**
   ```bash
   scripts/auto-renew.sh on
   ```

From now on the Mac checks every 30 minutes. Once a day has passed since the last install, or there is a new version on GitHub, it rebuilds and installs over Wi-Fi. It needs the Mac awake and the iPhone on the same Wi-Fi at least once a week, and warns you two days before the signature runs out. See what it did with `scripts/auto-renew.sh log`.

## Widgets and controls

- **Home Screen:** touch and hold, tap **Edit › Add Widget**, search Keves. *Today* lets you tap habits; *Progress* shows the grid. Touch and hold a widget and tap **Edit Widget** to pick a habit or group.
- **Lock Screen:** touch and hold the Lock Screen, **Customize › Lock Screen**, then add Keves widgets.
- **Control Center:** add **Log a Habit** and pick the habit.
- **Morning on the Lock Screen:** touch and hold a group in Today and tap **Show on Lock Screen**. To start it when you wake up, in Shortcuts create an automation **When my alarm is stopped › Start Routine** in Keves.

## Limits of a free account

- Up to 3 apps signed this way can be on the phone at once.
- No iCloud sync between devices. Your data is included in the iPhone's own iCloud backup, and **Settings › Export Data** saves a copy.
- If the Mac is off for a week, the app stops opening until the Mac renews it. Nothing is lost.
