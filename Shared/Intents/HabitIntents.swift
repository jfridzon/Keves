import AppIntents
import Foundation
import WidgetKit

// MARK: Entity

struct HabitEntity: AppEntity, Identifiable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Habit" }
    static var defaultQuery: HabitQuery { HabitQuery() }

    var id: UUID
    var name: String
    var symbol: String
    var isGroup: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: symbol))
    }

    init(_ habit: Habit) {
        id = habit.id
        name = habit.name
        symbol = CustomSymbol.sfSymbolName(for: habit.symbol)
        isGroup = habit.isGroup
    }
}

struct HabitQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [HabitEntity] {
        let data = StoreFile.read()
        return identifiers.compactMap { data.habit($0) }.map(HabitEntity.init)
    }

    func entities(matching string: String) async throws -> [HabitEntity] {
        try await suggestedEntities().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    /// Top-level habits first, each group followed by the habits inside it.
    func suggestedEntities() async throws -> [HabitEntity] {
        let data = StoreFile.read()
        return data.topLevel.flatMap { [$0] + data.children(of: $0.id) }.map(HabitEntity.init)
    }
}

struct GroupQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [HabitEntity] {
        try await HabitQuery().entities(for: identifiers)
    }

    func suggestedEntities() async throws -> [HabitEntity] {
        StoreFile.read().groups.map(HabitEntity.init)
    }
}

/// Habits with a timer, for Siri.
struct TimedHabitQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [HabitEntity] {
        try await HabitQuery().entities(for: identifiers)
    }

    func entities(matching string: String) async throws -> [HabitEntity] {
        try await suggestedEntities().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [HabitEntity] {
        StoreFile.read().active.filter(\.isTimed).map(HabitEntity.init)
    }
}

// MARK: After a change

enum Sync {
    /// Work shared by every place that logs a habit.
    static func afterChange(_ data: KevesData, day: Day) async {
        Reminders.clearIfDone(data, day: day)
        await Reminders.syncTimers(data)
        await RoutineActivity.refresh(data)
        await TimerActivity.sync(data)
        ControlCenter.shared.reloadControls(ofKind: "timer-toggle")
    }
}

// MARK: Intents

/// The one-tap action behind widget buttons and Live Activity steps.
/// It is a Live Activity intent so it runs in the app's process and can update
/// the Lock Screen routine and remove the day's reminder.
struct ToggleHabitIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Log Habit" }
    static var description: IntentDescription { "Marks a habit done, or undoes it." }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitID: String
    @Parameter(title: "Day") var dayKey: String?

    init() {}

    init(habitID: UUID, day: Day? = nil) {
        self.habitID = habitID.uuidString
        self.dayKey = day?.key
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: habitID) else { return .result() }
        var day: Day?
        let data = StoreFile.update { data in
            let target = dayKey.flatMap(Day.init(key:)) ?? Day(.now, dayStart: data.settings.dayStart)
            day = target
            data.tap(id, on: target)
        }
        if let day { await Sync.afterChange(data, day: day) }
        return .result()
    }
}

struct StopTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Stop Timer" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitID: String

    init() {}
    init(habitID: UUID) { self.habitID = habitID.uuidString }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: habitID) else { return .result() }
        var day: Day?
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            _ = data.stopTimer(id)
        }
        if let day { await Sync.afterChange(data, day: day) }
        return .result()
    }
}

/// Starts a habit's timer now.
struct StartTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Start Timer" }
    static var description: IntentDescription { "Starts a habit's timer in Keves." }

    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity

    static var parameterSummary: some ParameterSummary { Summary("Start the \(\.$habit) timer") }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            data.startTimer(habit.id)
        }
        await Sync.afterChange(data, day: day)
        return .result(dialog: "\(habit.name) timer started.")
    }
}

/// For when the timer was forgotten: starts it (or moves it) to a few minutes ago.
struct StartTimerEarlierIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Started Earlier" }
    static var description: IntentDescription { "Starts a habit's timer from some minutes ago, for time already spent." }

    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity
    @Parameter(title: "Minutes Ago", inclusiveRange: (0, 720), requestValueDialog: "How many minutes ago did you start?")
    var minutes: Int

    static var parameterSummary: some ParameterSummary { Summary("Start \(\.$habit) \(\.$minutes) minutes ago") }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var day = Day(ordinal: 0)
        let start = Date.now.addingTimeInterval(-Double(minutes) * 60)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            data.startTimer(habit.id, from: start)
        }
        await Sync.afterChange(data, day: day)
        return .result(dialog: "\(habit.name) counts from \(minutes) minutes ago.")
    }
}

/// "Log a habit" for Shortcuts and Siri: marks it done for today.
struct LogHabitIntent: AppIntent {
    static var title: LocalizedStringResource { "Mark Habit Done" }
    static var description: IntentDescription { "Marks a habit done for today in Keves." }

    @Parameter(title: "Habit") var habit: HabitEntity

    static var parameterSummary: some ParameterSummary { Summary("Mark \(\.$habit) done") }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            data.setDone(habit.id, on: day, done: true)
        }
        await Sync.afterChange(data, day: day)
        return .result(dialog: "\(habit.name) done.")
    }
}

/// Backs the Control Center and Lock Screen control.
struct SetHabitDoneIntent: SetValueIntent, LiveActivityIntent {
    static var title: LocalizedStringResource { "Set Habit Done" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habit: HabitEntity?
    @Parameter(title: "Done") var value: Bool

    init() {}

    init(habit: HabitEntity?) { self.habit = habit }

    func perform() async throws -> some IntentResult {
        guard let habit else { return .result() }
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            data.setDone(habit.id, on: day, done: value)
        }
        await Sync.afterChange(data, day: day)
        return .result()
    }
}

/// Puts a group on the Lock Screen. Pair it with an "Alarm is stopped"
/// automation in Shortcuts to start the morning when you wake up.
struct StartRoutineIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Start Routine" }
    static var description: IntentDescription { "Shows a group's habits on the Lock Screen so you can mark each one as you go." }

    @Parameter(title: "Group", query: GroupQuery()) var group: HabitEntity

    static var parameterSummary: some ParameterSummary { Summary("Start \(\.$group)") }

    init() {}

    init(group: HabitEntity) { self.group = group }

    func perform() async throws -> some IntentResult {
        try RoutineActivity.start(groupID: group.id, data: StoreFile.read())
        return .result()
    }
}

// MARK: Widget configuration

struct HabitWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Habit" }
    static var description: IntentDescription { "Choose a habit or group, or leave empty for all of them." }

    @Parameter(title: "Habit") var habit: HabitEntity?

    init() {}
}

struct HabitControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource { "Habit" }

    @Parameter(title: "Habit") var habit: HabitEntity?

    init() {}
}
