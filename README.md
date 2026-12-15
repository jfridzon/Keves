<p align="center"><img src="docs/icon.png" width="96" alt=""></p>

<h1 align="center">Keves</h1>

<p align="center"><b>Habit tracking for iPhone, built around routines.</b><br>
Weighted groups, widgets you can tap, and a grid of how each day went. Native SwiftUI and WidgetKit. Free and open source.</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="docs/INSTALL.md">Install guide</a> ·
  <a href="docs/ARCHITECTURE.md">How it works</a> ·
  <a href="AGENTS.md">For AI assistants</a>
</p>

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/today-dark.png"><img src="docs/screenshots/today-light.png" width="23%" alt="Today: the Morning group with four habits, three done"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/progress-dark.png"><img src="docs/screenshots/progress-light.png" width="23%" alt="Progress: the last 30 days of every habit, with streaks and a row for each one"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/detail-dark.png"><img src="docs/screenshots/detail-light.png" width="23%" alt="A group's detail: this week, 30 days and year, and each habit inside it"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/editor-dark.png"><img src="docs/screenshots/editor-light.png" width="23%" alt="Editing a group: icon, color, and the share of each habit"></picture>
</p>

## What it does

**Routines, not just checkboxes.** A group holds several habits, like a morning of waking up on time, making the bed and planning the day. Each habit carries a weight, so waking up on time can count twice as much as making the bed, and a morning done halfway shows as half done instead of missed.

**Five kinds of habit.**

| Kind | Example | A day counts as |
|---|---|---|
| Do | Journal | done when you tap it, or half if you did part of it |
| Avoid | No social media | kept unless you log a slip, so a good day needs no tap |
| Count | 8 glasses of water | the share of the goal you reached |
| Amount | 2 hours of study | the amount you logged, typed or timed, against an optional goal |
| By a time | Wake up by 7 | done on time, or half if late |

**One tap, anywhere.** Mark a habit in the app, on a Home Screen widget, from Control Center, with Siri in English or Spanish, or from the reminder itself. A Live Activity keeps a routine on the Lock Screen and in the Dynamic Island while you go through it.

**A grid that shows effort.** Every day is a square whose color gets stronger the more you did, with most of the shading spent between 65% and 95%, and a ring on days you finished completely. Days that don't count, like a day off in a "3 times a week" habit, stay pale instead of showing as misses.

**Some is better than none.** Mark a habit as partly done and the day counts half, so a short version still shows up in the grid.

**A timer for time-based habits.** Study, practice or work can run on a timer in Today, and the time is added for you. Give the habit planned times and a notification at the start starts the timer with a tap, and one at the end stops it. Nothing stays on the Lock Screen.

**Pause instead of delete.** Pick the habits to pause and for how long: hours, days, weeks, months, a date or until you resume. A few hours only quiets reminders. Longer pauses leave those days out of the score. The habits and their history stay.

**In the order of your day.** Today lists habits by their reminder or planned time, so the next one is near the top.

**Reminders only when needed.** A reminder is sent only if the habit isn't done yet, with a Done button in the notification.

**Fits your schedule.** Habits can be daily, on chosen weekdays, or a number of times a week. The day ends at 3:00 by default, so a late night still counts for the day before. Past days can be filled in. An optional Jewish calendar shows the Hebrew date and lets habits rest on Shabbat and Yom Tov.

**Private.** Your data is one file on your iPhone, shared with the widgets through an app group and included in your iCloud backup. No account, no server, no analytics. Export and import it as JSON at any time.

English and Spanish, light and dark mode, and every Dynamic Type size.

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/widgets-dark.png"><img src="docs/screenshots/widgets-light.png" width="32%" alt="Widgets: a month grid, a one-tap habit, the Morning checklist and a progress grid"></picture>
</p>

## Install

Keves isn't on the App Store. It installs from source with a free Apple account, and a job on your Mac renews the 7-day free signature over Wi-Fi, so the app never expires. You need a Mac with Xcode 26 or newer and an iPhone on iOS 26 or newer.

```sh
git clone https://github.com/jfridzon/keves.git
cd keves
scripts/install.sh --force     # after signing in to Xcode and pairing the iPhone
scripts/auto-renew.sh on       # keeps the signature fresh, and installs new versions
```

Step by step, including Developer Mode and trusting the app: [docs/INSTALL.md](docs/INSTALL.md).

## How it works

```
 app ─────────────┐
 widget tap ──────┤                                    ┌─▶ widgets and controls reload
 Control Center ──┼─▶ one action ─▶ keves.json ────────┼─▶ that day's reminder removed
 reminder ────────┤   (Actions.swift)  (app group,     └─▶ Live Activity updated
 Shortcuts ───────┘                    file-coordinated)
```

- **One file.** The whole state is a single JSON file in the app group container. Every writer, from the app to a widget tap, does a coordinated read-modify-write through the same small set of actions, so a tap means the same thing everywhere.
- **Days as numbers.** A `Day` is a day count with no time zone, so scoring, grids and streaks are integer math. The day start setting decides which day a late-night tap belongs to.
- **Scoring in one place.** `Scoring.swift` turns a habit and a day into a score from 0 to 1, or "doesn't count". Groups are weighted averages of their habits. The app, widgets and reminders all read from it.
- **Tested.** The model has no SwiftUI and is covered by Swift Testing: weights, deadlines past midnight, partial credit, timers, pauses, schedules, rest days and file round-trips.
- **One logo, drawn in code.** The lamb's fleece is a week of days, each as bright as it went. `KevesMark.swift` draws it for the app icon, Settings and the empty state, where the days fill in once.

More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

```text
Shared/Model     Days, habits, scoring and actions. Pure Swift, unit tested
Shared/Intents   App Intents for widgets, controls, Shortcuts and the Live Activity
Shared/UI        Grid cells, rings, the logo and widget views, shared by the app and the widgets
Keves/           The app: Today, Progress, editor, settings
Widgets/         Widget, control and Live Activity configurations
Tests/           Swift Testing suite
scripts/         Install, auto-renew, screenshots, string sync
tools/           App icon renderer and Spanish strings
```

## Develop

Requirements: Xcode 26 or newer, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) if you change `project.yml`.

```sh
open Keves.xcodeproj                 # run on a simulator, no signing needed
xcodebuild test -scheme Keves -destination 'platform=iOS Simulator,name=iPhone 17'
scripts/screenshots.sh               # README images from sample data
scripts/sync-strings.sh              # add new strings to the catalog and fill in Spanish
scripts/make-icon.sh                 # redraw the app icon from KevesMark.swift
```

Run with `-demo` for sample data that is never saved. Screenshots use it.

## Limits worth knowing

- A free Apple account signs apps for 7 days. The auto-renew job handles it, but the Mac has to be on the same Wi-Fi as the iPhone at least once in that time.
- Free accounts can't use CloudKit, so there is no sync between devices. Your data is still in your iPhone's iCloud backup, and you can export it.
- A free account can have up to 3 sideloaded apps on a device at once.

## License

[MIT](LICENSE)
