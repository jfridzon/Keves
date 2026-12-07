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

    // MARK: Pausing

    /// Pauses a habit (or a group) from `day`, until `end` or until resumed. History is kept.
    mutating func pause(_ id: UUID, from day: Day, until end: Day?) {
        guard let i = habits.firstIndex(where: { $0.id == id }) else { return }
        habits[i].pauses.pause(from: day, until: end)
    }

    mutating func resume(_ id: UUID, on day: Day) {
        guard let i = habits.firstIndex(where: { $0.id == id }) else { return }
        habits[i].pauses.resume(on: day)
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
        habit.weight = min(max(habit.weight, 1), 5)
        habit.target = max(habit.target, 1)
        habit.goal = max(habit.goal, 0)
        habit.step = max(habit.step, 0.25)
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
