import Foundation

/// How a habit did on a day. All scoring lives here, with no UI, so it is unit tested.
extension KevesData {
    /// The schedule that applies to a habit. Habits in a group follow the group.
    func governing(_ habit: Habit) -> Habit {
        if let parentID = habit.parentID, let parent = self.habit(parentID) { return parent }
        return habit
    }

    func isRestDay(_ day: Day) -> Bool {
        settings.jewishCalendar && JewishCalendar.isRestDay(day, diaspora: settings.diaspora)
    }

    /// Paused by itself, through its group, or by "pause everything".
    func isPaused(_ habit: Habit, on day: Day) -> Bool {
        if settings.pauses.contains(day) { return true }
        // Read the stored copy, so a stale value passed in still sees its pauses.
        let current = self.habit(habit.id) ?? habit
        return current.pauses.contains(day) || governing(current).pauses.contains(day)
    }

    /// Whether the habit is expected on that day. `perWeek` habits are always possible,
    /// so they are "due" every day but only count when done.
    func isScheduled(_ habit: Habit, on day: Day) -> Bool {
        let rule = governing(habit)
        if day < habit.created || day < rule.created { return false }
        if isPaused(habit, on: day) { return false }
        if rule.pausesOnRestDays && isRestDay(day) { return false }
        switch rule.schedule.mode {
        case .daily, .perWeek: return true
        case .weekdays: return rule.schedule.weekdays.contains(day.weekday)
        }
    }

    /// 0…1, or nil when the day does not count (not scheduled, in the future,
    /// or an optional `perWeek` day that was skipped).
    func progress(_ habit: Habit, on day: Day, today: Day) -> Double? {
        guard day <= today, isScheduled(habit, on: day) else { return nil }

        if habit.isGroup {
            var sum = 0.0, weights = 0.0
            for child in children(of: habit.id) {
                guard let p = progress(child, on: day, today: today) else { continue }
                let w = Double(max(child.weight, 1))
                sum += p * w
                weights += w
            }
            return weights > 0 ? sum / weights : nil
        }

        let value = leafValue(habit, on: day)
        if governing(habit).schedule.mode == .perWeek && value == 0 { return nil }
        return value
    }

    /// The raw score of a single habit, ignoring schedules.
    func leafValue(_ habit: Habit, on day: Day) -> Double {
        let e = entry(habit.id, on: day)
        switch habit.kind {
        case .check:
            return (e?.value ?? 0) >= 1 ? 1 : 0
        case .avoid:
            return (e?.value ?? 0) >= 1 ? 0 : 1
        case .count:
            return min((e?.value ?? 0) / Double(max(habit.target, 1)), 1)
        case .time:
            guard let time = e?.time else { return 0 }
            return isOnTime(habit, time: time, day: day) ? 1 : 0.5
        case .amount:
            let value = e?.value ?? 0
            if habit.goal <= 0 { return value > 0 ? 1 : 0 }
            return min(value / habit.goal, 1)
        }
    }

    func isOnTime(_ habit: Habit, time: Date, day: Day) -> Bool {
        let done = day.minutes(from: time, dayStart: settings.dayStart)
        return done <= Day.offset(ofClock: habit.deadline, dayStart: settings.dayStart)
    }

    func isComplete(_ habit: Habit, on day: Day, today: Day) -> Bool {
        if habit.isGroup {
            let kids = children(of: habit.id).filter { isScheduled($0, on: day) }
            return !kids.isEmpty && kids.allSatisfy { isComplete($0, on: day, today: today) }
        }
        return leafValue(habit, on: day) >= 1
    }

    /// The average of all top-level habits that count that day.
    func dayProgress(_ day: Day, today: Day) -> Double? {
        let values = topLevel.compactMap { progress($0, on: day, today: today) }
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// Done and expected counts of top-level habits, for "5 of 7".
    func dayTally(_ day: Day, today: Day) -> (done: Int, total: Int) {
        var done = 0, total = 0
        for habit in topLevel where isScheduled(habit, on: day) {
            let isOptional = governing(habit).schedule.mode == .perWeek
            let complete = isComplete(habit, on: day, today: today)
            if isOptional && !complete { continue }
            total += 1
            if complete { done += 1 }
        }
        return (done, total)
    }

    /// Average over a range of days, counting only days that count.
    func average(_ habit: Habit?, days: ClosedRange<Day>, today: Day) -> Double? {
        let values: [Double] = days.compactMap { day in
            if let habit { return progress(habit, on: day, today: today) }
            return dayProgress(day, today: today)
        }
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// For `perWeek` habits: days done in the week containing `day`.
    func weekCount(_ habit: Habit, containing day: Day, firstWeekday: Int) -> Int {
        let start = day.startOfWeek(firstWeekday: firstWeekday)
        return (0..<7).filter { leafValue(habit, on: start.advanced(by: $0)) >= 1 }.count
    }

    /// Share of a habit inside its group, for "counts for 40%".
    func share(of habit: Habit) -> Double {
        guard let parentID = habit.parentID else { return 1 }
        let total = children(of: parentID).reduce(0) { $0 + max($1.weight, 1) }
        return total > 0 ? Double(max(habit.weight, 1)) / Double(total) : 0
    }
}
