<p align="center"><img src="docs/icon.png" width="96" alt="Keves icon"></p>

<h1 align="center">Keves</h1>

<p align="center"><b>A calm habit tracker for iPhone, built around routines.</b><br>
Groups of habits with weights, widgets you can tap, and a grid that shows how each day went.<br>
Native SwiftUI and WidgetKit. No account, no server.</p>

<p align="center">
  <a href="docs/INSTALL.md">Install</a> ·
  <a href="docs/ARCHITECTURE.md">How it works</a> ·
  <a href="AGENTS.md">For AI assistants</a>
</p>

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/today-dark.png"><img src="docs/screenshots/today-light.png" width="23%" alt="Today: the Morning group with four habits, three done"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/progress-dark.png"><img src="docs/screenshots/progress-light.png" width="23%" alt="Progress: a grid of the last months and a row for each habit"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/detail-dark.png"><img src="docs/screenshots/detail-light.png" width="23%" alt="A group's detail: this week, 30 days and year, and each habit inside it"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/editor-dark.png"><img src="docs/screenshots/editor-light.png" width="23%" alt="Editing a group: icon, color, and the share of each habit"></picture>
</p>

## Why

Some goals are one action. Others are a routine made of several: waking up on time, making the bed, stretching and planning the day are one morning, and a morning half done is not the same as a morning skipped. Most trackers only count yes or no, so Keves treats a routine as a **group** whose habits each carry a weight, and colors each day by how much of it got done.

The name is from the daily offering: *et hakeves ha'echad ta'aseh vaboker, ve'et hakeves hasheni ta'aseh bein ha'arbayim*. The same thing, every morning and every evening.

## Features

- **One tap.** Tap a habit to mark it, tap again to undo. Tapping a group marks everything in it.
- **Groups with weights.** Waking up on time can count twice as much as making the bed. The group's progress and its color follow the weights.
- **Five kinds of habit.** *Do* (done or not), *Avoid* (kept unless you mark a slip, so a good day needs no tap), *Count* (like eight glasses of water), *Amount* (like 1.5 hours of study, against an optional goal) and *By a time* (wake up by 7; late counts as half).
- **Pause instead of delete.** Pause one habit, or everything at once, for a trip or a sick week. The habit and its history stay, and paused days don't count as missed.
- **A grid that shows effort.** Each day is a square whose color gets stronger the more you did. Days that do not count are left pale, not marked as missed.
- **Widgets everywhere.** Home Screen widgets you can tap, Lock Screen widgets, a Control Center control, and a Live Activity that puts the morning on the Lock Screen and in the Dynamic Island.
- **Fill in past days.** Pick any day in the week strip to mark what you forgot.
- **Optional Jewish calendar.** Turn it on to see the Hebrew date, let habits rest on Shabbat and Yom Tov, and skip reminders on those days.
- **Your day ends when you go to sleep.** Anything marked before 3:00 (you can change it) counts for the day before.
- **Reminders that only come when needed.** A reminder is sent only if the habit is not done yet, with a Done button right in the notification.
- **Private.** Data is one file on your iPhone, shared with the widgets through an app group. It is included in your iPhone's iCloud backup, and you can export it as JSON.
- **English and Spanish,** light and dark mode, and Dynamic Type.

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/widgets-dark.png"><img src="docs/screenshots/widgets-light.png" width="32%" alt="Widgets: a month grid, a one-tap habit, the Morning checklist and a progress grid"></picture>
</p>

## Install

Keves is not on the App Store. You build it with Xcode and a free Apple account, and a script on your Mac keeps it signed so it never expires. See **[docs/INSTALL.md](docs/INSTALL.md)**. In short:

```bash
git clone https://github.com/jfridzon/keves.git
cd keves
scripts/install.sh --force     # after signing in to Xcode and pairing your iPhone
scripts/auto-renew.sh on       # renews the 7-day free signature by itself over Wi-Fi
```

## How it is built

```text
Shared/Model     Days, habits, scoring and actions. Pure Swift, unit tested.
Shared/Intents   App Intents for widgets, controls, Shortcuts and the Live Activity
Shared/UI        Grid cells, rings and the widget views, used by the app and the widgets
Keves/           The app: Today, Progress, editor, settings
Widgets/         Widget, control and Live Activity configurations
Tests/           Swift Testing suite
scripts/         Install, auto-renew, screenshots, string sync
tools/           App icon renderer and Spanish strings
```

The whole state is one JSON file. Every change, from the app, a widget, a control or a notification, is a coordinated read-modify-write through the same small set of actions, so they all behave the same. More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Development

Requirements: Xcode 26 or newer, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) if you change `project.yml`.

```bash
open Keves.xcodeproj                 # run on a simulator, no signing needed
xcodebuild test -scheme Keves -destination 'platform=iOS Simulator,name=iPhone 17'
scripts/screenshots.sh               # README images from sample data
scripts/sync-strings.sh              # add new strings to the catalog and fill Spanish
swift tools/make-icon.swift          # redraw the app icon
```

Run with `-demo` to use sample data that is never saved. The icon is drawn in code so its geometry is exact: four cells whose corners use the same continuous curve as the iOS icon mask.

## License

[MIT](LICENSE)
