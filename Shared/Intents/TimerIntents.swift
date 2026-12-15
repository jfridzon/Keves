import AppIntents
import Foundation

// Timers from Siri, Shortcuts and Control Center. Built into both the app and the widget
// extension, so the system can run them in the app (Live Activities need it).

/// Hands the app a habit whose start time to set, from a control or Siri.
enum TimerRoute {
    private static let key = "route.timer"
    static let notification = Notification.Name("KevesTimerRoute")

    private static var defaults: UserDefaults {
        StoreFile.appGroup.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    static func request(_ id: UUID) {
        defaults.set(id.uuidString, forKey: key)
        NotificationCenter.default.post(name: notification, object: nil)
    }

    static func take() -> UUID? {
        guard let value = defaults.string(forKey: key) else { return nil }
        defaults.removeObject(forKey: key)
        return UUID(uuidString: value)
    }
}

extension HabitEntity {
    init(id: UUID, name: String, symbol: String) {
        self.id = id
        self.name = name
        self.symbol = symbol
        isGroup = false
    }
}

extension KevesData {
    /// The habit a timer control or phrase means: the one asked for, or the first with a timer.
    func timedHabit(_ entity: HabitEntity?) -> Habit? {
        entity.flatMap { habit($0.id) }.flatMap { $0.isTimed ? $0 : nil } ?? active.first(where: \.isTimed)
    }
}

/// Opens Keves on the timer's start time: slide back the minutes, or pick when you started.
struct OpenTimerIntent: OpenIntent {
    static var title: LocalizedStringResource { "Set When a Timer Started" }
    static var description: IntentDescription { "Opens Keves to start a habit's timer from when you began." }

    @Parameter(title: "Habit", query: TimedHabitQuery()) var target: HabitEntity

    init() {}
    init(_ habit: HabitEntity) { target = habit }

    @MainActor
    func perform() async throws -> some IntentResult {
        TimerRoute.request(target.id)
        return .result()
    }
}

/// The Control Center toggle: starts or stops a habit's timer.
struct ToggleTimerIntent: SetValueIntent, LiveActivityIntent {
    static var title: LocalizedStringResource { "Start or Stop a Timer" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity?
    @Parameter(title: "Running") var value: Bool

    init() {}
    init(habit: HabitEntity?) { self.habit = habit }

    func perform() async throws -> some IntentResult {
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            guard let id = data.timedHabit(habit)?.id else { return }
            if value { data.startTimer(id) } else { data.stopTimer(id) }
        }
        await Sync.afterChange(data, day: day)
        return .result()
    }
}

/// "I arrived at 4:40": the timer counts from then.
struct StartTimerAtIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Started At" }
    static var description: IntentDescription { "Starts a habit's timer from the time you began, for time already spent." }

    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity
    @Parameter(title: "Start Time", kind: .time, requestValueDialog: "What time did you start?") var time: Date

    static var parameterSummary: some ParameterSummary { Summary("Start \(\.$habit) at \(\.$time)") }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date.now
        var start = Self.today(at: time, now: now)
        if start > now { start = Calendar.current.date(byAdding: .day, value: -1, to: start) ?? start }
        guard now.timeIntervalSince(start) <= 12 * 3600 else {
            return .result(dialog: "That's more than 12 hours ago. Set it in Keves.")
        }
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            data.startTimer(habit.id, from: start)
        }
        await Sync.afterChange(data, day: day)
        let clock = start.formatted(date: .omitted, time: .shortened)
        return .result(dialog: "\(habit.name) counts from \(clock).")
    }

    /// Siri may hand over a time on another day; only its hour and minute count.
    static func today(at time: Date, now: Date) -> Date {
        let calendar = Calendar.current
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: now) ?? time
    }
}

/// "+5 min" on the Live Activity: the timer counts from that much earlier.
struct AddTimerMinutesIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Add Minutes to a Timer" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitID: String
    @Parameter(title: "Minutes") var minutes: Int

    init() {}
    init(habitID: UUID, minutes: Int) {
        self.habitID = habitID.uuidString
        self.minutes = minutes
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: habitID) else { return .result() }
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            guard let start = data.timerStart(id) else { return }
            data.moveTimerStart(id, to: start.addingTimeInterval(-Double(minutes) * 60))
        }
        await Sync.afterChange(data, day: day)
        return .result()
    }
}

/// Stops a timer and adds the time, for Shortcuts automations ("When I leave…").
struct StopHabitTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Stop a Timer" }
    static var description: IntentDescription { "Stops a habit's timer and adds the time." }

    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity

    static var parameterSummary: some ParameterSummary { Summary("Stop the \(\.$habit) timer") }

    init() {}

    func perform() async throws -> some IntentResult {
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            data.stopTimer(habit.id)
        }
        await Sync.afterChange(data, day: day)
        return .result()
    }
}

/// Which habit a timer control runs.
struct TimerControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource { "Timer" }

    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity?

    init() {}
}
