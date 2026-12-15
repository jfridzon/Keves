import AppIntents

/// Siri phrases, in English here and in Spanish in `AppShortcuts.xcstrings`.
/// Each needs the app's name.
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
            intent: StartTimerIntent(),
            phrases: [
                "Start the \(\.$habit) timer in \(.applicationName)",
                "Start a timer in \(.applicationName)",
            ],
            shortTitle: "Start Timer",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: StartTimerEarlierIntent(),
            phrases: [
                "I already started \(\.$habit) in \(.applicationName)",
                "I started earlier in \(.applicationName)",
            ],
            shortTitle: "Started Earlier",
            systemImageName: "clock.arrow.circlepath"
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
