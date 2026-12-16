import AppIntents

/// Siri phrases, in English here and in Spanish in `AppShortcuts.xcstrings`.
/// Each needs the app's name. A phrase with a value counts once per value, and Siri takes at
/// most 1,000 in all: keep the lists behind `minutes` and `time` short.
struct KevesShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogHabitIntent(),
            phrases: [
                "Mark \(\.$habit) done in \(.applicationName)",
                "Log a habit in \(.applicationName)",
            ],
            shortTitle: "Mark Habit Done",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: StartRoutineIntent(),
            phrases: [
                "Start \(\.$group) in \(.applicationName)",
                "Start my routine in \(.applicationName)",
            ],
            shortTitle: "Start Routine",
            systemImageName: "list.bullet.circle"
        )
        AppShortcut(
            intent: ClockInIntent(),
            phrases: [
                "I'm at the \(.applicationName)",
                "Clock in at the \(.applicationName)",
                "Clock in to \(.applicationName)",
                "I got to the \(.applicationName)",
                "I'm in the \(.applicationName)",
                "I've been at the \(.applicationName)",
                "I've been in the \(.applicationName)",
                "I arrived at the \(.applicationName)",
                "Check in at the \(.applicationName)",
                "Start the \(.applicationName)",
                "Start \(.applicationName)",
            ],
            shortTitle: "Clock In",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: StartTimerIntent(),
            phrases: [
                "Start \(\.$habit) in \(.applicationName)",
                "Begin \(\.$habit) in \(.applicationName)",
            ],
            shortTitle: "Start Timer",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: StartTimerAtIntent(),
            phrases: [
                "I arrived for \(\.$habit) in \(.applicationName)",
                "I arrived in \(.applicationName)",
            ],
            shortTitle: "Started At",
            systemImageName: "clock"
        )
    }

    static var shortcutTileColor: ShortcutTileColor { .lime }
}
