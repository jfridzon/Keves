import AppIntents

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
    }

    static var shortcutTileColor: ShortcutTileColor { .navy }
}
