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

    /// What tapping a timer's Live Activity opens.
    static func url(_ id: UUID) -> URL? { URL(string: "keves://timer/\(id.uuidString)") }

    /// The habit in a URL from `url(_:)`.
    static func habit(in url: URL) -> UUID? {
        guard url.scheme == "keves", url.host() == "timer" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    private static let endKey = "route.timerEnd"

    /// Asks the app to show when a running timer should stop, starting at `at`.
    static func requestEnd(_ id: UUID, at: Date) {
        defaults.set("\(id.uuidString)|\(at.timeIntervalSince1970)", forKey: endKey)
        NotificationCenter.default.post(name: notification, object: nil)
    }

    static func takeEnd() -> (id: UUID, at: Date)? {
        guard let value = defaults.string(forKey: endKey) else { return nil }
        defaults.removeObject(forKey: endKey)
        let parts = value.split(separator: "|")
        guard parts.count == 2, let id = UUID(uuidString: String(parts[0])), let t = Double(parts[1]) else { return nil }
        return (id, Date(timeIntervalSince1970: t))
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

/// The Control Center toggle: opens Keves on when the timer started (minutes ago and the
/// clock time side by side), or stops it without opening anything.
struct ToggleTimerIntent: SetValueIntent, LiveActivityIntent {
    static var title: LocalizedStringResource { "Start or Stop a Timer" }
    static var isDiscoverable: Bool { false }
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity?
    @Parameter(title: "Running") var value: Bool

    init() {}
    init(habit: HabitEntity?) { self.habit = habit }

    func perform() async throws -> some IntentResult {
        let current = StoreFile.read()
        guard let target = current.timedHabit(habit) else { return .result() }
        if value {
            guard current.timerStart(target.id) == nil else { return .result() }
            // The app shows the sheet from this, so tell it on the main thread.
            await MainActor.run { TimerRoute.request(target.id) }
            try await continueInForeground(nil, alwaysConfirm: false)
            return .result()
        }
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            data.stopTimer(target.id)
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

// MARK: Siri: "I've been here 14 minutes", "since 4:25"

/// Minutes, as a value Siri can hear inside a phrase: "Llevo 14 minutos en Keves".
/// A phrase can't hold a plain number, so each minute is a named option.
struct MinutesAgoEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Minutes" }
    static var defaultQuery: MinutesAgoQuery { MinutesAgoQuery() }

    /// What Siri listens for: every minute to half an hour, every five to an hour, then the
    /// usual quarters to three hours. Kept short: Siri takes at most 1,000 phrases from an app,
    /// counting each value of each phrase, and drops the rest.
    static let spoken = Array(1...30) + Array(stride(from: 35, through: 60, by: 5)) + [75, 90, 105, 120, 150, 180]

    var id: Int

    var displayRepresentation: DisplayRepresentation {
        let words: [LocalizedStringResource] = switch id {
        case 60: ["\(id) min", "an hour", "one hour"]
        case 90: ["\(id) min", "an hour and a half"]
        case 120: ["\(id) min", "two hours"]
        case 180: ["\(id) min", "three hours"]
        default: ["\(id) min"]
        }
        return DisplayRepresentation(title: "\(id) minutes", synonyms: words)
    }
}

struct MinutesAgoQuery: EntityStringQuery {
    func entities(for identifiers: [Int]) async throws -> [MinutesAgoEntity] {
        identifiers.filter { (0...720).contains($0) }.map(MinutesAgoEntity.init)
    }

    /// An answer to "how many minutes?": its first number.
    func entities(matching string: String) async throws -> [MinutesAgoEntity] {
        let digits = string.split(whereSeparator: { !$0.isNumber }).first.flatMap { Int($0) }
        return digits.map { [MinutesAgoEntity(id: min($0, 720))] } ?? []
    }

    func suggestedEntities() async throws -> [MinutesAgoEntity] {
        MinutesAgoEntity.spoken.map(MinutesAgoEntity.init)
    }
}

/// A time on the clock without a.m. or p.m., as Siri hears it in a phrase: "desde las 4:25".
/// It means the last time the clock read that, within twelve hours.
struct ClockTimeEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Time" }
    static var defaultQuery: ClockTimeQuery { ClockTimeQuery() }

    /// Minutes after 12:00 on a twelve-hour clock: 0 is 12:00, 265 is 4:25.
    var id: Int

    var hour: Int { id / 60 == 0 ? 12 : id / 60 }
    var minute: Int { id % 60 }
    var label: String { String(format: "%d:%02d", hour, minute) }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(label)", synonyms: minute == 0 ? ["\(hour)"] : ["\(hour) \(minute)"])
    }

    /// The last moment the clock read this, at most twelve hours ago.
    func lastTime(before now: Date = .now) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let candidates = [-24, -12, 0, 12].compactMap { offset in
            calendar.date(byAdding: .minute, value: (offset * 60) + (hour % 12) * 60 + minute, to: today)
        }
        return candidates.filter { $0 <= now }.max() ?? now
    }
}

struct ClockTimeQuery: EntityStringQuery {
    func entities(for identifiers: [Int]) async throws -> [ClockTimeEntity] {
        identifiers.filter { (0..<720).contains($0) }.map(ClockTimeEntity.init)
    }

    /// An answer to "what time?": "4:25", "4 25", "16:25".
    func entities(matching string: String) async throws -> [ClockTimeEntity] {
        let numbers = string.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard let hour = numbers.first, (0...23).contains(hour) else { return [] }
        let minute = numbers.count > 1 ? min(numbers[1], 59) : 0
        return [ClockTimeEntity(id: (hour % 12) * 60 + minute)]
    }

    /// Every five minutes, which is what phrases can hold.
    func suggestedEntities() async throws -> [ClockTimeEntity] {
        stride(from: 0, to: 720, by: 5).map(ClockTimeEntity.init)
    }
}

/// "Llevo 14 minutos en Keves": the timer counts from that long ago.
struct StartTimerMinutesAgoIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Been Here for Minutes" }
    static var description: IntentDescription { "Starts a habit's timer from some minutes ago, said in one phrase." }

    @Parameter(title: "Minutes", requestValueDialog: "How many minutes ago did you start?") var minutes: MinutesAgoEntity
    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity?

    static var parameterSummary: some ParameterSummary { Summary("Started \(\.$minutes) ago") { \.$habit } }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await TimerStart.begin(habit, at: .now.addingTimeInterval(-Double(minutes.id) * 60))
    }
}

/// "Llevo desde las 4:25 en Keves": the timer counts from then.
struct StartTimerSinceIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Been Here Since" }
    static var description: IntentDescription { "Starts a habit's timer from a time on the clock, said in one phrase." }

    @Parameter(title: "Time", requestValueDialog: "What time did you start?") var time: ClockTimeEntity
    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity?

    static var parameterSummary: some ParameterSummary { Summary("Started at \(\.$time)") { \.$habit } }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await TimerStart.begin(habit, at: time.lastTime())
    }
}

/// "I'm at the library" → "Since when?" → "now", "14 minutes", "since 4:25", "hace media hora".
/// One short phrase to start, then an answer in any words: Siri matches phrases strictly,
/// but takes an answer as it's said.
struct ClockInIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Clock In" }
    static var description: IntentDescription { "Starts a habit's timer from when you got there: now, some minutes ago or a time on the clock." }

    @Parameter(title: "Since", requestValueDialog: "Since when? Say now, how many minutes ago, or the time you got there.")
    var since: String
    @Parameter(title: "Habit", query: TimedHabitQuery()) var habit: HabitEntity?

    static var parameterSummary: some ParameterSummary { Summary("Clock in since \(\.$since)") { \.$habit } }

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let start = SpokenStart.start(since, now: .now) else {
            throw $since.needsValueError("I didn't get that. Say now, a number of minutes, or a time like 4:25.")
        }
        return try await TimerStart.begin(habit, at: start)
    }
}

/// Starts the asked-for habit's timer (or the first with a timer) from a moment, and says so.
enum TimerStart {
    static func begin(_ entity: HabitEntity?, at start: Date) async throws -> some IntentResult & ProvidesDialog {
        var name: String?
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            guard let habit = data.timedHabit(entity) else { return }
            name = habit.name
            data.startTimer(habit.id, from: min(start, .now))
        }
        guard let name else { return .result(dialog: "No habit has a timer yet.") }
        await Sync.afterChange(data, day: day)
        let clock = min(start, .now).formatted(date: .omitted, time: .shortened)
        return .result(dialog: "\(name) counts from \(clock).")
    }
}
