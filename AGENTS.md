# Guide for AI assistants

Read this before helping someone install or change Keves.

## Helping a user install it

Follow [docs/INSTALL.md](docs/INSTALL.md).

| Step | What you can do | What only the user can do |
| --- | --- | --- |
| Identifiers | Write `KEVES_ID_PREFIX` in `Config/Local.xcconfig` | Choose it |
| Apple account | Explain where to click | Sign in to Xcode (password, two-factor code) |
| Pair the iPhone | Check with `xcrun devicectl list devices` | Plug it in, tap Trust, enter the passcode |
| Developer Mode | Explain where it is | Turn it on and restart |
| Install | Run `scripts/install.sh --force` | Trust the developer in Settings the first time |
| Auto-renew | Run `scripts/auto-renew.sh on` | Keep the Mac on the same Wi-Fi now and then |

Never type the user's Apple ID password or verification codes. Never commit `Config/Local.xcconfig`, provisioning profiles or real habit data.

## Changing the code

- Logic goes in `Shared/Model` with no SwiftUI, and gets a test in `Tests/KevesTests.swift`.
- Every change to data goes through an action in `Shared/Model/Actions.swift` and `StoreFile.update`. Never write the file another way.
- New fields need a default in the type's `init(from:)`, so older files still open.
- User-facing text is in English in code. Run `scripts/sync-strings.sh` and add the Spanish to `tools/translations-es.json`; the script lists anything missing.
- Motion uses `Animation.keves` (smooth, no bounce). Continuous motion is limited to the seamless periodic wave on `KevesIcon` (respecting `accessibilityReduceMotion`).
- The logo lives in `Shared/UI/KevesMark.swift`. After changing it, run `scripts/make-icon.sh` to redraw the app icon.
- Copy is short and plain.
- Check light and dark mode and large Dynamic Type sizes. `scripts/screenshots.sh` renders the main screens with sample data.
- Run the tests before finishing.
