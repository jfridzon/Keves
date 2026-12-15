# How it works

## One file, many writers

Everything Keves knows is a single `KevesData` value saved as `keves.json` in the app group container. The app, the widget extension, Control Center, notification actions and Shortcuts can all change it, sometimes at the same moment. So every change goes through `StoreFile.update`, which reads the latest file, applies the change and writes it back inside an `NSFileCoordinator` block. After a write it reloads widgets and controls and posts a notification so the app refreshes.

```text
tap in app ─┐
widget tap ─┼─▶ StoreFile.update { data.tap(id, on: day) } ─▶ keves.json
control    ─┤                                               ├─▶ widgets reload
reminder   ─┘                                               ├─▶ reminder for that day removed
                                                            └─▶ Live Activity updated
```

The actions themselves (`tap`, `setDone`, `setPartial`, `setCount`, `setAmount`, `setTime`, `startTimer`, `stopTimer`, `pause`, `resume`) live in `Shared/Model/Actions.swift`, so a tap means the same thing everywhere.

## Days

`Day` is a calendar date stored as a day count, so it compares and hashes like an integer and has no time zone. A moment belongs to a day according to the **day start** setting (3:00 by default): 1:00 on Tuesday is still Monday. Deadlines like "lights out by 12:15" are measured from the day start, so they work across midnight.

## Scoring

`Shared/Model/Scoring.swift` answers one question: how did this habit do on this day, from 0 to 1, or not at all.

| Kind | Score |
| --- | --- |
| Do | 1 if done, 0.5 if partly done |
| Avoid | 1 unless a slip was logged |
| Count | count ÷ goal, up to 1 |
| Amount | amount ÷ goal, up to 1; with no goal, 1 if anything was logged |
| By a time | 1 on time, 0.5 late |
| Group | weighted average of the habits inside it that count that day |

A day's overall score is the weighted average of its top-level habits and groups (`weight` 1 to 10). A day "does not count" (nil) when it is before the habit existed, in the future, not on the habit's schedule, inside a pause (the habit's, its group's, or an older "pause all"), a resting Shabbat or Yom Tov when the Jewish calendar is on, or a skipped day of an "X times a week" habit. Those days are drawn pale, not as misses, and are left out of averages.

The grid color comes from `KevesData.visualIntensity`, a piecewise curve that gives most of its range to the 65–95% band where real days land (80% and 90% differ clearly, 1% and 30% barely). Anything short of 100% stays under 0.88 opacity; a complete day is full color with a white inner ring, in the app and in the widgets.

## Jewish calendar

Off by default. `JewishCalendar` uses Foundation's Hebrew calendar. Yom Tov is Rosh Hashana, Yom Kippur, the first and last days of Sukkot, Pesach and Shavuot, with the second days outside Israel. Nothing needs the internet. With it on, the Today bubble shows "Shabbat" instead of Saturday and the holiday instead of the weekday (`JewishCalendar.holiday`: also the middle days of Sukkot and Pesach, Hanukkah with its night, Purim and Tisha B'Av).

## Reminders

Local notifications only, no server. `Reminders.reschedule` rebuilds the next 7 days whenever the app opens or data changes, skipping days that are done, not scheduled, or Shabbat and Yom Tov. Marking a habit done removes that day's reminder. A notification's **Done** button marks the habit without opening the app. A pause of a few hours sets `quietUntil`, which silences reminders without changing the score.

## Timers

An amount habit can run on a timer, measured in hours or minutes. The running timer is a start date in `KevesData.timers`, so it survives the app closing; stopping it adds the elapsed time to the day it started. Planned times (`Habit.sessions`) add a reminder at each start (`t.` identifiers, rebuilt with the others). Tapping it, or its Start button, starts the timer in the background. While a timer runs inside a planned time, `Reminders.syncTimers` keeps one reminder at that time's end (`x.`), which stops it. Days with no planned time get no notifications. There is no Live Activity for timers by design.

## Widgets, controls and the Live Activity

Widget views are plain SwiftUI in `Shared/UI/WidgetViews.swift`, so the app can render them too (that is how the README images are made: `-demo -gallery`). Buttons in widgets and in the Live Activity use `ToggleHabitIntent`, a `LiveActivityIntent`, so it runs in the app's process and can update the Live Activity and notifications as well as the file.

## Signing without a paid account

`scripts/install.sh` finds your personal team in Xcode's settings, finds a paired iPhone that is reachable over Wi-Fi or cable, and builds with `-allowProvisioningUpdates`. Once a day has passed since the last install it removes the old profile, so Xcode issues a new 7-day one. Any day the Mac and the iPhone meet restarts the 7 days, and the Mac shows a notification when 2 days are left and the iPhone has not been in reach. `scripts/auto-renew.sh on` runs it every 30 minutes through `launchd`, from a copy of the repository outside Desktop (background jobs cannot read Desktop) that pulls from GitHub, so pushed changes reach the phone by themselves.

## Backups

The data file lives in the app group, which a Mac can't read. So the app also writes `Documents/Backups/latest.json` and one file per day for the last week (`Backup.swift`), whenever it opens or saves a change. They show in Files under On My iPhone › Keves. While renewing, `scripts/install.sh` copies `latest.json` to `~/Library/Application Support/Keves/backups` once a day over the local network and keeps 60 days, so deleting the app doesn't lose the history. Restore with Settings › Import Data.
