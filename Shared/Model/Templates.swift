import Foundation

/// Ready-made habits offered on first launch and from the add menu.
struct HabitTemplate: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let color: HabitColor
    var kind: HabitKind = .check
    var target: Int = 1
    var deadline: Int = 390
    var unit: String = ""
    var goal: Double = 0
    var step: Double = 1
    var weight: Int = 1
    var schedule = Schedule()
    var reminder: Int?
    var children: [HabitTemplate] = []

    var isGroup: Bool { !children.isEmpty }

    /// Makes real habits from the template, children included, each paired with its template id.
    func make(created: Day, order: Int) -> [(id: String, habit: Habit)] {
        var parent = Habit(name: name, symbol: symbol, color: color, kind: kind, target: target,
                           deadline: deadline, isGroup: isGroup, weight: weight, schedule: schedule,
                           reminder: reminder, order: order, created: created)
        parent.unit = unit
        parent.goal = goal
        parent.step = step
        var result = [(id, parent)]
        for (i, child) in children.enumerated() {
            var habit = child.make(created: created, order: i)[0].habit
            habit.parentID = parent.id
            habit.color = color
            result.append((child.id, habit))
        }
        return result
    }

    func habits(created: Day, order: Int) -> [Habit] {
        make(created: created, order: order).map(\.habit)
    }
}

enum Templates {
    static let routines: [HabitTemplate] = [
        HabitTemplate(
            id: "morning", name: String(localized: "Morning"), symbol: "sunrise", color: .orange,
            reminder: 8 * 60,
            children: [
                HabitTemplate(id: "wake", name: String(localized: "Wake up by 7"), symbol: "alarm", color: .orange,
                              kind: .time, deadline: 7 * 60, weight: 2),
                HabitTemplate(id: "bed", name: String(localized: "Make the bed"), symbol: "bed.double", color: .orange),
                HabitTemplate(id: "stretch", name: String(localized: "Stretch"), symbol: "figure.flexibility", color: .orange),
                HabitTemplate(id: "plan", name: String(localized: "Plan the day"), symbol: "list.bullet", color: .orange),
            ]),
        HabitTemplate(
            id: "evening", name: String(localized: "Evening"), symbol: "moon.stars", color: .indigo,
            children: [
                HabitTemplate(id: "floss", name: String(localized: "Floss"), symbol: "sparkles", color: .indigo),
                HabitTemplate(id: "read", name: String(localized: "Read 20 minutes"), symbol: "book", color: .indigo),
                HabitTemplate(id: "phone-away", name: String(localized: "Phone away by 11"), symbol: "iphone.slash", color: .indigo,
                              kind: .time, deadline: 23 * 60),
            ]),
    ]

    static let habits: [HabitTemplate] = [
        HabitTemplate(id: "water", name: String(localized: "Water"), symbol: "drop", color: .cyan, kind: .count, target: 8),
        HabitTemplate(id: "exercise", name: String(localized: "Exercise"), symbol: "figure.run", color: .green,
                      schedule: Schedule(mode: .perWeek, perWeek: 3)),
        HabitTemplate(id: "study", name: String(localized: "Study"), symbol: "graduationcap", color: .blue,
                      kind: .amount, unit: String(localized: "h"), goal: 2, step: 0.5),
        HabitTemplate(id: "no-social", name: String(localized: "No social media"), symbol: "hand.raised", color: .pink, kind: .avoid),
        HabitTemplate(id: "journal", name: String(localized: "Journal"), symbol: "pencil.line", color: .brown),
        HabitTemplate(id: "meditate", name: String(localized: "Meditate"), symbol: "leaf", color: .mint),
        HabitTemplate(id: "sleep", name: String(localized: "Asleep by 11:30"), symbol: "moon.zzz", color: .purple,
                      kind: .time, deadline: 23 * 60 + 30),
    ]

    static var all: [HabitTemplate] { routines + habits }
}

/// Sample data for screenshots and previews. Never written to disk.
enum DemoData {
    static func make(now: Date = .now) -> KevesData {
        var data = KevesData()
        let today = Day(now, dayStart: data.settings.dayStart)
        let start = today.advanced(by: -180)
        let chosen = Templates.routines + Templates.habits.filter { ["water", "exercise", "study", "no-social", "journal"].contains($0.id) }
        var byID: [String: Habit] = [:]
        for (order, template) in chosen.enumerated() {
            for (id, habit) in template.make(created: start, order: order) {
                data.habits.append(habit)
                byID[id] = habit
            }
        }

        // A steady but human history: better in recent weeks, with some gaps.
        var rng = SeededRandom(seed: 7)
        for offset in stride(from: -180, through: -1, by: 1) {
            let day = today.advanced(by: offset)
            let momentum = 0.48 + 0.4 * Double(offset + 180) / 180
            for habit in data.habits where !habit.isGroup && data.isScheduled(habit, on: day) {
                let roll = rng.next()
                switch habit.kind {
                case .check:
                    let chance = data.governing(habit).schedule.mode == .perWeek ? 0.5 : momentum
                    if roll < chance { data.setDone(habit.id, on: day, done: true, now: now) }
                case .avoid:
                    if roll > momentum + 0.05 { data.setDone(habit.id, on: day, done: false, now: now) }
                case .count:
                    let n = roll < momentum ? habit.target : Int(Double(habit.target) * roll)
                    data.setCount(habit.id, on: day, to: n)
                case .amount:
                    let value = roll < momentum ? habit.goal + (roll < 0.2 ? 0.5 : 0) : (habit.goal * roll * 2).rounded() / 2
                    data.setAmount(habit.id, on: day, to: value)
                case .time:
                    let offsetMinutes = Day.offset(ofClock: habit.deadline, dayStart: data.settings.dayStart)
                    let late = roll > momentum ? 25 : -20
                    let time = day.start(dayStart: data.settings.dayStart).addingTimeInterval(TimeInterval((offsetMinutes + late) * 60))
                    if roll < momentum + 0.25 { data.setTime(habit.id, on: day, to: time) }
                }
            }
        }

        // Today: most of the morning is done, the evening is still ahead.
        for id in ["floss", "read", "phone-away", "journal", "plan"] {
            if let h = byID[id] { data.setDone(h.id, on: today, done: false, now: now) }
        }
        if let wake = byID["wake"] {
            let minutes = Day.offset(ofClock: 6 * 60 + 42, dayStart: data.settings.dayStart)
            data.setTime(wake.id, on: today, to: today.start(dayStart: data.settings.dayStart).addingTimeInterval(TimeInterval(minutes * 60)))
        }
        for id in ["bed", "stretch", "exercise"] {
            if let h = byID[id] { data.setDone(h.id, on: today, done: true, now: now) }
        }
        if let h = byID["water"] { data.setCount(h.id, on: today, to: 5) }
        if var h = byID["study"], let i = data.habits.firstIndex(where: { $0.id == h.id }) {
            // Study runs on a timer, with planned times on weekday evenings; one is under way.
            h.timer = true
            h.sessions = [Session(weekdays: [2, 3, 4, 5, 6], start: 19 * 60, end: 21 * 60)]
            data.habits[i] = h
            data.setAmount(h.id, on: today, to: 1.5)
            // Two weeks of timed shifts in the afternoons and evenings, for the shifts chart.
            for offset in -13 ... -1 where rng.next() < 0.75 {
                let day = today.advanced(by: offset)
                let midnight = day.midnight()
                let from = 13 * 60 + Int(rng.next() * 8) * 15
                let to = from + 120 + Int(rng.next() * 8) * 15
                var shifts = [Shift(start: midnight.addingTimeInterval(TimeInterval(from * 60)),
                                    end: midnight.addingTimeInterval(TimeInterval(to * 60)))]
                if rng.next() < 0.5 {
                    let late = to + 60 + Int(rng.next() * 4) * 15
                    shifts.append(Shift(start: midnight.addingTimeInterval(TimeInterval(late * 60)),
                                        end: midnight.addingTimeInterval(TimeInterval((late + 90 + Int(rng.next() * 6) * 15) * 60))))
                }
                data.setShifts(h.id, on: day, to: shifts, hand: offset == -3 ? 0.5 : 0)
            }
            data.startTimer(h.id, at: now.addingTimeInterval(-25 * 60))
        }
        return data
    }
}

/// Deterministic random numbers, so demo screenshots look the same every time.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 11) / Double(1 << 53)
    }
}
