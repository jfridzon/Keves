import Foundation

enum HabitKind: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Done or not.
    case check
    /// Kept unless you log a slip. Nothing to tap on a good day.
    case avoid
    /// Reach a number, like eight glasses of water.
    case count
    /// Done before a time, like waking by 6:30.
    case time
    /// A number you type, like hours studied.
    case amount

    var id: String { rawValue }
}

enum HabitColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case blue, indigo, purple, pink, red, orange, yellow, green, mint, teal, cyan, brown, gray
    case coral, amber, emerald, sage, navy, lavender, crimson, slate
    var id: String { rawValue }
}

struct Schedule: Codable, Hashable, Sendable {
    enum Mode: String, Codable, CaseIterable, Identifiable, Sendable {
        case daily, weekdays, perWeek, biweekly, monthly
        var id: String { rawValue }
    }

    var mode: Mode = .daily
    /// Calendar weekdays, 1 = Sunday.
    var weekdays: Set<Int> = Set(1...7)
    var perWeek: Int = 3
    /// Anchor day for `.biweekly` schedules (every 14 days from this week).
    var anchor: Day?
    /// Days of the month for `.monthly`, like the 1st for rent. 31 also means the last day
    /// of a shorter month, so "the 31st" happens every month.
    var monthDays: Set<Int> = [1]

    init(mode: Mode = .daily, weekdays: Set<Int> = Set(1...7), perWeek: Int = 3, anchor: Day? = nil, monthDays: Set<Int> = [1]) {
        self.mode = mode
        self.weekdays = weekdays
        self.perWeek = perWeek
        self.anchor = anchor
        self.monthDays = monthDays
    }

    /// Whether a monthly schedule falls on a day.
    func isMonthDay(_ day: Day) -> Bool {
        let c = day.components
        if monthDays.contains(c.day) { return true }
        // The last day of a short month stands in for the days it doesn't have.
        let isLast = day.advanced(by: 1).components.month != c.month
        return isLast && monthDays.contains { $0 > c.day }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decodeIfPresent(Mode.self, forKey: .mode) ?? .daily
        weekdays = try c.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? Set(1...7)
        perWeek = try c.decodeIfPresent(Int.self, forKey: .perWeek) ?? 3
        anchor = try c.decodeIfPresent(Day.self, forKey: .anchor)
        monthDays = try c.decodeIfPresent(Set<Int>.self, forKey: .monthDays) ?? [1]
    }
}

/// Where a timed habit happens, like a library: arriving offers to start its timer, leaving to stop it.
struct Place: Codable, Hashable, Sendable {
    var latitude: Double
    var longitude: Double
    /// Meters. iOS notices crossings reliably from about 100.
    var radius: Double = 100
}

/// A planned stretch of time for a timed habit, like work from 5:45 to 6:45 PM on Mondays.
/// A reminder to start the timer comes at `start`, and one to stop it at `end`.
struct Session: Codable, Hashable, Sendable, Identifiable {
    var id = UUID()
    /// Calendar weekdays, 1 = Sunday.
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    /// Minutes after midnight.
    var start: Int = 9 * 60
    var end: Int = 10 * 60

    init(weekdays: Set<Int> = [2, 3, 4, 5, 6], start: Int = 9 * 60, end: Int = 10 * 60) {
        self.weekdays = weekdays
        self.start = start
        self.end = end
    }
}

/// A stretch of days when a habit, or everything, is paused, like a trip.
/// Paused days are left out instead of counting as missed. `end` nil means until resumed.
struct Pause: Codable, Hashable, Sendable {
    var start: Day
    var end: Day?

    func contains(_ day: Day) -> Bool {
        day >= start && (end.map { day <= $0 } ?? true)
    }
}

extension Array where Element == Pause {
    func contains(_ day: Day) -> Bool { contains { $0.contains(day) } }

    /// The pause covering `day`, if any.
    func active(on day: Day) -> Pause? { first { $0.contains(day) } }

    /// Starts a pause, or extends the one already running.
    mutating func pause(from day: Day, until end: Day?) {
        resume(on: day)
        append(Pause(start: day, end: end))
    }

    /// Ends any pause covering `day`, so `day` counts again.
    mutating func resume(on day: Day) {
        self = compactMap { pause in
            guard pause.contains(day) else { return pause }
            if pause.start >= day { return nil }
            return Pause(start: pause.start, end: day.advanced(by: -1))
        }
    }
}

struct Habit: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var symbol: String = "checkmark"
    var color: HabitColor = .blue
    var kind: HabitKind = .check
    /// Goal for `.count`.
    var target: Int = 1
    /// Clock time in minutes after midnight for `.time`.
    var deadline: Int = 6 * 60 + 30
    /// For `.amount`: the unit shown after the number, like "h".
    var unit: String = ""
    /// For `.amount`: done at this number. 0 means any amount counts as done.
    var goal: Double = 0
    /// For `.amount`: how much one tap on a widget adds.
    var step: Double = 1
    /// For `.amount`: optional weekly target (e.g. 15 hours/week). 0 means none.
    var weeklyGoal: Double = 0
    /// A group holds other habits and has no value of its own.
    var isGroup = false
    var parentID: UUID?
    /// Importance weight, 1 to 10. A habit or group with weight 2 counts twice as much as one with weight 1.
    var weight: Int = 1
    /// Ignored for habits inside a group unless `overridesSchedule` is true.
    var schedule = Schedule()
    var overridesSchedule = false
    /// On Shabbat and Yom Tov the day is left out instead of counting as missed.
    var pausesOnRestDays = false
    /// Left out on the day before Shabbat or Yom Tov, for what happens in its evening,
    /// like Minja and Arvit on Friday.
    var pausesOnRestEves = false
    /// Minutes after midnight, or nil for no reminder.
    var reminder: Int?
    var pauses: [Pause] = []
    /// No reminders before this moment. Set by a pause of a few hours.
    var quietUntil: Date?
    /// For `.amount`: log the amount with a start/stop timer.
    var timer = false
    /// For timed habits: when it usually happens. Reminders to start and stop the timer.
    var sessions: [Session] = []
    /// For a timed habit: the place that starts and stops it.
    var place: Place?
    var order: Int = 0
    var archived = false
    var created: Day

    init(name: String, symbol: String = "checkmark", color: HabitColor = .blue, kind: HabitKind = .check,
         target: Int = 1, deadline: Int = 390, isGroup: Bool = false, parentID: UUID? = nil, weight: Int = 1,
         schedule: Schedule = Schedule(), pausesOnRestDays: Bool = false, reminder: Int? = nil,
         order: Int = 0, created: Day) {
        self.name = name
        self.symbol = symbol
        self.color = color
        self.kind = kind
        self.target = target
        self.deadline = deadline
        self.isGroup = isGroup
        self.parentID = parentID
        self.weight = weight
        self.schedule = schedule
        self.pausesOnRestDays = pausesOnRestDays
        self.reminder = reminder
        self.order = order
        self.created = created
    }

    // Tolerant decoding: files from older versions keep working when fields are added.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? "checkmark"
        color = (try? c.decodeIfPresent(HabitColor.self, forKey: .color)) ?? .blue
        kind = (try? c.decodeIfPresent(HabitKind.self, forKey: .kind)) ?? .check
        target = try c.decodeIfPresent(Int.self, forKey: .target) ?? 1
        deadline = try c.decodeIfPresent(Int.self, forKey: .deadline) ?? 390
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
        goal = try c.decodeIfPresent(Double.self, forKey: .goal) ?? 0
        step = try c.decodeIfPresent(Double.self, forKey: .step) ?? 1
        weeklyGoal = try c.decodeIfPresent(Double.self, forKey: .weeklyGoal) ?? 0
        isGroup = try c.decodeIfPresent(Bool.self, forKey: .isGroup) ?? false
        parentID = try c.decodeIfPresent(UUID.self, forKey: .parentID)
        weight = try c.decodeIfPresent(Int.self, forKey: .weight) ?? 1
        schedule = try c.decodeIfPresent(Schedule.self, forKey: .schedule) ?? Schedule()
        overridesSchedule = try c.decodeIfPresent(Bool.self, forKey: .overridesSchedule) ?? false
        pausesOnRestDays = try c.decodeIfPresent(Bool.self, forKey: .pausesOnRestDays) ?? false
        pausesOnRestEves = try c.decodeIfPresent(Bool.self, forKey: .pausesOnRestEves) ?? false
        reminder = try c.decodeIfPresent(Int.self, forKey: .reminder)
        pauses = try c.decodeIfPresent([Pause].self, forKey: .pauses) ?? []
        quietUntil = try c.decodeIfPresent(Date.self, forKey: .quietUntil)
        timer = try c.decodeIfPresent(Bool.self, forKey: .timer) ?? false
        sessions = try c.decodeIfPresent([Session].self, forKey: .sessions) ?? []
        place = try c.decodeIfPresent(Place.self, forKey: .place)
        order = try c.decodeIfPresent(Int.self, forKey: .order) ?? 0
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        created = try c.decodeIfPresent(Day.self, forKey: .created) ?? Day(ordinal: 0)
    }
}

extension Habit {
    /// A timer adds minutes when the unit is minutes, hours otherwise.
    var timerCountsMinutes: Bool { unit.lowercased().hasPrefix("m") }
    var isTimed: Bool { kind == .amount && timer && !isGroup }
    /// A shift in the habit's unit: minutes, or hours.
    func amount(of shift: Shift) -> Double { timerCountsMinutes ? shift.minutes : shift.minutes / 60 }
}

/// What was logged for one habit on one day.
struct Entry: Codable, Hashable, Sendable {
    /// check: 1 when done, 0.5 when partly done. avoid: 1 when slipped. count: how many. time: 1 when logged.
    var value: Double = 0
    /// For `.time`: when it was done.
    var time: Date?
}

/// One stretch of a timed habit, like a shift at work: from when to when.
struct Shift: Codable, Hashable, Sendable, Identifiable {
    var start: Date
    var end: Date

    var id: Date { start }
    var minutes: Double { max(end.timeIntervalSince(start), 0) / 60 }
}

struct Settings: Codable, Hashable, Sendable {
    /// Minutes after midnight when a new day starts. Default 3:00.
    var dayStart = 180
    /// Shabbat and Yom Tov awareness. Off by default.
    var jewishCalendar = false
    var showsHebrewDate = true
    /// Two days of Yom Tov outside Israel.
    var diaspora = true
    /// "Pause everything", for a trip or a sick week.
    var pauses: [Pause] = []
    /// Today lists habits by the time they happen.
    var ordersByTime = true
    /// Groups in Today start collapsed unless expanded by the user.
    var groupsCollapsedByDefault = true
    /// How much of a day must be done for it to count toward a streak.
    var streakThreshold = 0.85

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dayStart = try c.decodeIfPresent(Int.self, forKey: .dayStart) ?? 180
        jewishCalendar = try c.decodeIfPresent(Bool.self, forKey: .jewishCalendar) ?? false
        pauses = try c.decodeIfPresent([Pause].self, forKey: .pauses) ?? []
        showsHebrewDate = try c.decodeIfPresent(Bool.self, forKey: .showsHebrewDate) ?? true
        diaspora = try c.decodeIfPresent(Bool.self, forKey: .diaspora) ?? true
        ordersByTime = try c.decodeIfPresent(Bool.self, forKey: .ordersByTime) ?? true
        groupsCollapsedByDefault = try c.decodeIfPresent(Bool.self, forKey: .groupsCollapsedByDefault) ?? true
        streakThreshold = try c.decodeIfPresent(Double.self, forKey: .streakThreshold) ?? 0.85
    }
}

/// Everything Keves stores. Saved as one JSON file in the app group container,
/// shared by the app, the widgets and the controls.
struct KevesData: Codable, Hashable, Sendable {
    var version = 1
    var habits: [Habit] = []
    /// Day key → habit id → entry.
    var log: [String: [String: Entry]] = [:]
    var settings = Settings()
    /// Running timers: habit id → when it started.
    var timers: [String: Date] = [:]
    /// Each stretch a timer ran, from when to when: habit id → shifts, oldest first.
    var shifts: [String: [Shift]] = [:]

    init(habits: [Habit] = [], log: [String: [String: Entry]] = [:], settings: Settings = Settings()) {
        self.habits = habits
        self.log = log
        self.settings = settings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        habits = try c.decodeIfPresent([Habit].self, forKey: .habits) ?? []
        log = try c.decodeIfPresent([String: [String: Entry]].self, forKey: .log) ?? [:]
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
        timers = try c.decodeIfPresent([String: Date].self, forKey: .timers) ?? [:]
        shifts = try c.decodeIfPresent([String: [Shift]].self, forKey: .shifts) ?? [:]
    }

    func entry(_ id: UUID, on day: Day) -> Entry? {
        log[day.key]?[id.uuidString]
    }

    mutating func setEntry(_ entry: Entry?, for id: UUID, on day: Day) {
        var dayLog = log[day.key] ?? [:]
        dayLog[id.uuidString] = entry
        log[day.key] = dayLog.isEmpty ? nil : dayLog
    }

    func habit(_ id: UUID) -> Habit? { habits.first { $0.id == id } }

    var active: [Habit] { habits.filter { !$0.archived } }

    /// Top-level habits and groups, in display order.
    var topLevel: [Habit] {
        active.filter { $0.parentID == nil }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    func children(of id: UUID) -> [Habit] {
        active.filter { $0.parentID == id }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    var groups: [Habit] { topLevel.filter(\.isGroup) }
}
