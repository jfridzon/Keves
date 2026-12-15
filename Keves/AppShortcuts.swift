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
                "Start \(\.$habit) in \(.applicationName)",
                "Begin \(\.$habit) in \(.applicationName)",
                "Clock in to \(.applicationName)",
                "Clock in at the \(.applicationName)",
                "I'm at the \(.applicationName)",
                "Check in at the \(.applicationName)",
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
            intent: StartTimerMinutesAgoIntent(),
            phrases: [
                "I've been at \(.applicationName) for \(\.$minutes)",
                "I've been at the \(.applicationName) for \(\.$minutes)",
                "I started \(\.$minutes) ago in \(.applicationName)",
                "I've been in the \(.applicationName) for \(\.$minutes)",
            ],
            shortTitle: "Been Here for Minutes",
            systemImageName: "clock.arrow.circlepath"
        )
        AppShortcut(
            intent: StartTimerSinceIntent(),
            phrases: [
                "I've been at \(.applicationName) since \(\.$time)",
                "I've been at the \(.applicationName) since \(\.$time)",
                "I started at \(\.$time) in \(.applicationName)",
                "I got to the \(.applicationName) at \(\.$time)",
            ],
            shortTitle: "Been Here Since",
            systemImageName: "clock"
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
