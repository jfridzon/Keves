import Foundation

/// Every change to the log goes through these, so the app, widgets, controls,
/// notifications and Shortcuts behave the same way.
extension KevesData {
    /// The one-tap action. Tapping again undoes it.
    /// - check: done / not done
    /// - avoid: slipped / kept
    /// - count: +1, and back to 0 after the goal
    /// - time: logs now (or on time for a past day) / clears
    /// - group: marks every habit inside done, or clears them if all were done
    mutating func tap(_ id: UUID, on day: Day, now: Date = .now) {
        guard let habit = habit(id) else { return }
        let today = Day(now, dayStart: settings.dayStart)
        if habit.isGroup {
            let kids = children(of: id).filter { isScheduled($0, on: day) }
            let allDone = isComplete(habit, on: day, today: today)
            // Marking the whole group means each part was done as planned,
            // so a "by a time" habit inside it is logged on time.
            for kid in kids { setDone(kid.id, on: day, done: !allDone, now: now, onTime: true) }
            return
        }
        switch habit.kind {
        case .check, .avoid, .time:
            setDone(id, on: day, done: leafValue(habit, on: day) < 1 && !(habit.kind == .time && entry(id, on: day) != nil), now: now)
        case .count:
            let current = entry(id, on: day)?.value ?? 0
            let next = current >= Double(habit.target) ? 0 : current + 1
            setEntry(next > 0 ? Entry(value: next) : nil, for: id, on: day)
        case .amount:
            // A widget can't ask for a number, so a tap adds one step, and starts over after the goal.
            let current = entry(id, on: day)?.value ?? 0
            let done = habit.goal > 0 ? current >= habit.goal : false
            setAmount(id, on: day, to: done ? 0 : current + max(habit.step, 0.25))
        }
    }

    /// Sets a habit (or every habit in a group) to done or not done.
    mutating func setDone(_ id: UUID, on day: Day, done: Bool, now: Date = .now, onTime: Bool = false) {
        guard let habit = habit(id) else { return }
        if habit.isGroup {
            for kid in children(of: id) where isScheduled(kid, on: day) {
                setDone(kid.id, on: day, done: done, now: now, onTime: true)
            }
            return
        }
        switch habit.kind {
        case .check:
            setEntry(done ? Entry(value: 1) : nil, for: id, on: day)
        case .avoid:
            // Done means kept, which is the absence of a slip.
            setEntry(done ? nil : Entry(value: 1), for: id, on: day)
        case .count:
            setEntry(done ? Entry(value: Double(max(habit.target, 1))) : nil, for: id, on: day)
        case .time:
            if done {
                if entry(id, on: day)?.time != nil { return }
                setEntry(Entry(value: 1, time: loggedTime(for: habit, on: day, now: now, onTime: onTime)), for: id, on: day)
            } else {
                setEntry(nil, for: id, on: day)
            }
        case .amount:
            if done && leafValue(habit, on: day) >= 1 { return }
            setAmount(id, on: day, to: done ? (habit.goal > 0 ? habit.goal : max(habit.step, 0.25)) : 0)
        }
    }

    /// Now for today. For a past day, or when marked through its group after the deadline,
    /// the deadline: you are saying it was done on time.
    private func loggedTime(for habit: Habit, on day: Day, now: Date, onTime: Bool) -> Date {
        let today = Day(now, dayStart: settings.dayStart)
        if day == today && !(onTime && !isOnTime(habit, time: now, day: day)) { return now }
        let offset = Day.offset(ofClock: habit.deadline, dayStart: settings.dayStart)
        return day.start(dayStart: settings.dayStart).addingTimeInterval(TimeInterval(offset * 60))
    }

    /// Marks a "do" habit as partly done, which counts half. Setting it again clears it.
    mutating func setPartial(_ id: UUID, on day: Day, _ partial: Bool) {
        guard let habit = habit(id), habit.kind == .check, !habit.isGroup else { return }
        setEntry(partial ? Entry(value: 0.5) : nil, for: id, on: day)
    }

    func isPartial(_ id: UUID, on day: Day) -> Bool {
        guard let habit = habit(id), habit.kind == .check else { return false }
        return entry(id, on: day).map { $0.value > 0 && $0.value < 1 } ?? false
    }

    mutating func setCount(_ id: UUID, on day: Day, to value: Int) {
        setEntry(value > 0 ? Entry(value: Double(value)) : nil, for: id, on: day)
    }

    mutating func setAmount(_ id: UUID, on day: Day, to value: Double) {
        let rounded = (value * 100).rounded() / 100
        setEntry(rounded > 0 ? Entry(value: rounded) : nil, for: id, on: day)
    }

    mutating func setTime(_ id: UUID, on day: Day, to time: Date?) {
        setEntry(time.map { Entry(value: 1, time: $0) }, for: id, on: day)
    }

    // MARK: Timers

    func timerStart(_ id: UUID) -> Date? { timers[id.uuidString] }

    mutating func startTimer(_ id: UUID, at now: Date = .now) {
        guard let habit = habit(id), habit.isTimed, timers[id.uuidString] == nil else { return }
        timers[id.uuidString] = now
    }

    /// Stops the timer and adds the time to the day it started on. Returns what was added.
    @discardableResult
    mutating func stopTimer(_ id: UUID, at now: Date = .now) -> Double? {
        guard let habit = habit(id), let start = timers.removeValue(forKey: id.uuidString) else { return nil }
        let seconds = max(now.timeIntervalSince(start), 0)
        if seconds >= 30 {
            var list = shifts[id.uuidString] ?? []
            list.append(Shift(start: start, end: now))
            shifts[id.uuidString] = Array(list.suffix(600))
        }
        let added = habit.timerCountsMinutes ? seconds / 60 : seconds / 3600
        let day = Day(start, dayStart: settings.dayStart)
        setAmount(id, on: day, to: (entry(id, on: day)?.value ?? 0) + added)
        return added
    }

    /// Moves a running timer's start, for time spent before it was started. Never later than now.
    mutating func moveTimerStart(_ id: UUID, to start: Date, now: Date = .now) {
        guard timers[id.uuidString] != nil else { return }
        timers[id.uuidString] = min(start, now)
    }

    /// Starts a timer at `start`, or moves it there if it is already running.
    mutating func startTimer(_ id: UUID, from start: Date, now: Date = .now) {
        if timerStart(id) != nil { moveTimerStart(id, to: start, now: now) } else { startTimer(id, at: min(start, now)) }
    }

    /// The shifts that started on a day.
    func shifts(_ id: UUID, on day: Day) -> [Shift] {
        (shifts[id.uuidString] ?? []).filter { Day($0.start, dayStart: settings.dayStart) == day }
    }

    /// What a day's amount holds beyond its shifts: time typed in by hand, in the habit's unit.
    func handAmount(_ id: UUID, on day: Day) -> Double {
        guard let habit = habit(id) else { return 0 }
        let total = entry(id, on: day)?.value ?? 0
        let extra = total - shifts(id, on: day).reduce(0) { $0 + habit.amount(of: $1) }
        return extra >= (habit.timerCountsMinutes ? 1 : 1.0 / 60) ? extra : 0
    }

    /// Replaces a day's shifts and its time by hand, and makes the day's amount their sum.
    mutating func setShifts(_ id: UUID, on day: Day, to new: [Shift], hand: Double) {
        guard let habit = habit(id) else { return }
        let others = (shifts[id.uuidString] ?? []).filter { Day($0.start, dayStart: settings.dayStart) != day }
        let valid = new.filter { $0.end > $0.start }
        let all = (others + valid).sorted { $0.start < $1.start }
        shifts[id.uuidString] = all.isEmpty ? nil : all
        setAmount(id, on: day, to: max(hand, 0) + valid.reduce(0) { $0 + habit.amount(of: $1) })
    }

    mutating func cancelTimer(_ id: UUID) {
        timers[id.uuidString] = nil
    }

    /// The session a timer started at `start` belongs to: one that is planned that day
    /// and that it started within, or up to an hour before.
    func session(of habit: Habit, startedAt start: Date) -> (session: Session, end: Date)? {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: start)
        let minutes = calendar.dateComponents([.hour, .minute], from: start)
        let now = (minutes.hour ?? 0) * 60 + (minutes.minute ?? 0)
        let weekday = calendar.component(.weekday, from: start)
        let candidates = habit.sessions.filter { $0.weekdays.contains(weekday) && now >= $0.start - 60 && now < $0.end }
        guard let session = candidates.min(by: { abs($0.start - now) < abs($1.start - now) }) else { return nil }
        return (session, midnight.addingTimeInterval(TimeInterval(session.end * 60)))
    }

    // MARK: Pausing

    enum PauseLength: Hashable, Sendable {
        case hours(Int), days(Int), weeks(Int), months(Int), until(Day), untilResumed
    }

    /// Pauses several habits at once. A few hours only mutes reminders; days or more
    /// leave those days out of the score too.
    mutating func pause(_ ids: [UUID], for length: PauseLength, now: Date = .now, calendar: Calendar = .current) {
        let today = Day(now, dayStart: settings.dayStart)
        let end: Day?
        switch length {
        case .hours(let n):
            for id in ids {
                if let i = habits.firstIndex(where: { $0.id == id }) {
                    habits[i].quietUntil = now.addingTimeInterval(TimeInterval(max(n, 1) * 3600))
                }
            }
            return
        case .days(let n): end = today.advanced(by: max(n, 1) - 1)
        case .weeks(let n): end = today.advanced(by: max(n, 1) * 7 - 1)
        case .months(let n):
            let date = calendar.date(byAdding: .month, value: max(n, 1), to: today.noon(calendar: calendar)) ?? .now
            end = Day(date, dayStart: 0, calendar: calendar).advanced(by: -1)
        case .until(let day): end = max(day, today)
        case .untilResumed: end = nil
        }
        for id in ids { pause(id, from: today, until: end) }
    }

    /// Ends a pause or a mute today.
    mutating func resumeNow(_ id: UUID, now: Date = .now) {
        resume(id, on: Day(now, dayStart: settings.dayStart))
        if let i = habits.firstIndex(where: { $0.id == id }) { habits[i].quietUntil = nil }
    }

    /// Pauses a habit (or a group) from `day`, until `end` or until resumed. History is kept.
    mutating func pause(_ id: UUID, from day: Day, until end: Day?) {
        guard let i = habits.firstIndex(where: { $0.id == id }) else { return }
        habits[i].pauses.pause(from: day, until: end)
    }

    mutating func resume(_ id: UUID, on day: Day) {
        guard let i = habits.firstIndex(where: { $0.id == id }) else { return }
        habits[i].pauses.resume(on: day)
        habits[i].quietUntil = nil
    }

    mutating func pauseAll(from day: Day, until end: Day?) {
        settings.pauses.pause(from: day, until: end)
    }

    mutating func resumeAll(on day: Day) {
        settings.pauses.resume(on: day)
    }

    // MARK: Editing habits

    mutating func upsert(_ habit: Habit) {
        var habit = habit
        habit.weight = min(max(habit.weight, 1), 10)
        habit.target = max(habit.target, 1)
        habit.goal = max(habit.goal, 0)
        habit.step = max(habit.step, 0.25)
        if !habit.isTimed { timers[habit.id.uuidString] = nil }
        if let i = habits.firstIndex(where: { $0.id == habit.id }) {
            habits[i] = habit
        } else {
            let siblings = habits.filter { $0.parentID == habit.parentID }
            habit.order = (siblings.map(\.order).max() ?? -1) + 1
            habits.append(habit)
        }
    }

    /// Deletes a habit, its children and their history.
    mutating func delete(_ id: UUID) {
        let ids = Set([id] + habits.filter { $0.parentID == id }.map(\.id))
        habits.removeAll { ids.contains($0.id) }
        for id in ids { timers[id.uuidString] = nil }
        let keys = Set(ids.map(\.uuidString))
        for (day, entries) in log {
            let kept = entries.filter { !keys.contains($0.key) }
            log[day] = kept.isEmpty ? nil : kept
        }
    }

    mutating func reorder(parent: UUID?, ids: [UUID]) {
        for (index, id) in ids.enumerated() {
            if let i = habits.firstIndex(where: { $0.id == id && $0.parentID == parent }) {
                habits[i].order = index
            }
        }
    }
}

extension KevesData {
    /// Adds the habits of another Keves file after the ones already here. A habit whose name
    /// is in use is left out, with the habits inside it. Returns the names added.
    @discardableResult
    mutating func addHabits(from other: KevesData) -> [String] {
        func key(_ name: String) -> String {
            name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        let taken = Set(active.map { key($0.name) })
        let ids = Set(habits.map(\.id))
        var order = (topLevel.map(\.order).max() ?? -1) + 1
        var added: [String] = []
        var groups: [UUID] = []
        for var habit in other.topLevel where !taken.contains(key(habit.name)) && !ids.contains(habit.id) {
            habit.order = order
            order += 1
            habits.append(habit)
            added.append(habit.name)
            groups.append(habit.id)
        }
        for group in groups {
            for child in other.children(of: group) where !ids.contains(child.id) {
                habits.append(child)
                added.append(child.name)
            }
        }
        // A habit you already have, sent again under the same id: the new copy replaces it,
        // keeping its place in the list.
        for incoming in other.habits where ids.contains(incoming.id) {
            guard let i = habits.firstIndex(where: { $0.id == incoming.id }) else { continue }
            var updated = incoming
            updated.order = habits[i].order
            if habits[i] != updated {
                habits[i] = updated
                added.append(updated.name)
            }
        }
        // A habit you already have, sent again with a place: it gets the place.
        for incoming in other.habits where incoming.place != nil {
            if let i = habits.firstIndex(where: { !$0.archived && key($0.name) == key(incoming.name) && $0.place == nil }) {
                habits[i].place = incoming.place
                added.append(habits[i].name)
            }
        }
        return added
    }
}
