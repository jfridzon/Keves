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
        if (habit.pausesOnRestDays || rule.pausesOnRestDays) && isRestDay(day) { return false }
        let scheduleRule = habit.overridesSchedule ? habit : rule
        switch scheduleRule.schedule.mode {
        case .daily, .perWeek: return true
        case .weekdays: return scheduleRule.schedule.weekdays.contains(day.weekday)
        case .biweekly:
            guard scheduleRule.schedule.weekdays.contains(day.weekday) else { return false }
            let anchor = scheduleRule.schedule.anchor ?? scheduleRule.created
            let weeksApart = (day.startOfWeek(firstWeekday: 1).ordinal - anchor.startOfWeek(firstWeekday: 1).ordinal) / 7
            return weeksApart >= 0 && weeksApart % 2 == 0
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
            // Partly done counts half: something instead of nothing.
            let v = e?.value ?? 0
            return v >= 1 ? 1 : v > 0 ? 0.5 : 0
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

    /// When a habit happens on a day, in minutes after the day start: its reminder,
    /// its first planned time, or its deadline. A group takes its earliest habit.
    func timeOfDay(_ habit: Habit, on day: Day) -> Int? {
        let start = settings.dayStart
        var times: [Int] = []
        if let r = habit.reminder { times.append(Day.offset(ofClock: r, dayStart: start)) }
        if habit.isTimed, let s = habit.sessions.filter({ $0.weekdays.contains(day.weekday) }).map(\.start).min() {
            times.append(Day.offset(ofClock: s, dayStart: start))
        }
        if habit.kind == .time && !habit.isGroup { times.append(Day.offset(ofClock: habit.deadline, dayStart: start)) }
        if habit.isGroup { times += children(of: habit.id).compactMap { timeOfDay($0, on: day) } }
        return times.min()
    }

    /// Top-level habits in base order: by time of day when that is on,
    /// with habits that have no time after, in your order.
    func todayOrder(on day: Day) -> [Habit] {
        let list = topLevel
        guard settings.ordersByTime else { return list }
        return list.enumerated().sorted { a, b in
            let ta = timeOfDay(a.element, on: day) ?? .max, tb = timeOfDay(b.element, on: day) ?? .max
            return ta != tb ? ta < tb : a.offset < b.offset
        }.map(\.element)
    }

    /// Sorting tier in Today:
    /// 0 = pending (incomplete non-avoid habits & groups)
    /// 1 = avoid habits (kept by default; stay below pending items and above completed items)
    /// 2 = completed non-avoid habits & groups
    func todayTier(_ habit: Habit, on day: Day, today: Day) -> Int {
        if !habit.isGroup && habit.kind == .avoid { return 1 }
        return isComplete(habit, on: day, today: today) ? 2 : 0
    }

    /// Top-level habits scheduled for `day`, keeping pending items on top,
    /// avoid habits in the middle, and completed habits/groups at the bottom.
    func todayDisplayOrder(on day: Day, today: Day) -> [Habit] {
        let base = todayOrder(on: day).filter { isScheduled($0, on: day) }
        return base.enumerated().sorted { a, b in
            let ta = todayTier(a.element, on: day, today: today)
            let tb = todayTier(b.element, on: day, today: today)
            return ta != tb ? ta < tb : a.offset < b.offset
        }.map(\.element)
    }

    /// Children of a group scheduled for `day`, sorted with pending first, avoid middle, completed last.
    func todayChildren(of groupID: UUID, on day: Day, today: Day) -> [Habit] {
        let kids = children(of: groupID).filter { isScheduled($0, on: day) }
        return kids.enumerated().sorted { a, b in
            let ta = todayTier(a.element, on: day, today: today)
            let tb = todayTier(b.element, on: day, today: today)
            return ta != tb ? ta < tb : a.offset < b.offset
        }.map(\.element)
    }

    /// No reminders right now: muted for a few hours, directly or through its group.
    func isQuiet(_ habit: Habit, at date: Date) -> Bool {
        let current = self.habit(habit.id) ?? habit
        return [current.quietUntil, governing(current).quietUntil].contains { ($0 ?? .distantPast) > date }
    }

    func isComplete(_ habit: Habit, on day: Day, today: Day) -> Bool {
        if habit.isGroup {
            let kids = children(of: habit.id).filter { isScheduled($0, on: day) }
            return !kids.isEmpty && kids.allSatisfy { isComplete($0, on: day, today: today) }
        }
        return leafValue(habit, on: day) >= 1
    }

    /// Weighted average of all top-level habits and groups that count that day.
    func dayProgress(_ day: Day, today: Day) -> Double? {
        var sum = 0.0, weights = 0.0
        for habit in topLevel {
            guard let p = progress(habit, on: day, today: today) else { continue }
            let w = Double(max(habit.weight, 1))
            sum += p * w
            weights += w
        }
        return weights > 0 ? sum / weights : nil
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

    /// Total logged amount for `habit` in the week containing `day` (up to `today`).
    func weekTotal(_ habit: Habit, containing day: Day, today: Day, firstWeekday: Int = Calendar.current.firstWeekday) -> Double {
        let start = day.startOfWeek(firstWeekday: firstWeekday)
        return (0..<7).reduce(0) { sum, offset in
            let d = start.advanced(by: offset)
            guard d <= today else { return sum }
            return sum + (entry(habit.id, on: d)?.value ?? 0)
        }
    }

    /// Share of a habit inside its group, or of a top-level habit/group in the whole day.
    func share(of habit: Habit) -> Double {
        let siblings = habit.parentID.map { children(of: $0) } ?? topLevel
        let total = siblings.reduce(0) { $0 + max($1.weight, 1) }
        return total > 0 ? Double(max(habit.weight, 1)) / Double(total) : 0
    }

    /// How strongly a day is drawn, from its score.
    ///
    /// Most real days land between 65% and 95%, so that band gets most of the range:
    /// 80% and 90% look clearly different, while 1% and 30% look almost the same
    /// (both are weak days). 100% jumps to full color and also gets a ring in `DayCell`.
    static func visualIntensity(for progress: Double) -> Double {
        let p = min(max(progress, 0), 1)
        if p <= 0 { return 0 }
        if p >= 1 { return 1 }
        let stops = intensityStops
        for (a, b) in zip(stops, stops.dropFirst()) where p <= b.score {
            let t = (p - a.score) / (b.score - a.score)
            return a.opacity + (b.opacity - a.opacity) * t
        }
        return stops.last!.opacity
    }

    /// Score → opacity, linear between stops. Ends at 0.88 so 100% always stands apart.
    static let intensityStops: [(score: Double, opacity: Double)] = [
        (0, 0.10), (0.30, 0.13), (0.50, 0.18), (0.65, 0.27),
        (0.75, 0.42), (0.85, 0.60), (0.95, 0.80), (1, 0.88),
    ]

    /// Earliest creation day across active habits (or `today` if none).
    func earliestDay(default today: Day) -> Day {
        active.map(\.created).min() ?? today
    }

    /// Current streak of counted days meeting `threshold` (default 1.0 = perfect/done).
    /// Skips days that don't count (paused, unscheduled, rest days). If today is not yet
    /// meeting the threshold, checks streak ending yesterday.
    func currentStreak(for habit: Habit?, today: Day, threshold: Double = 1.0) -> Int {
        let floorDay = habit?.created ?? earliestDay(default: today)
        guard floorDay <= today else { return 0 }
        var day = today
        if let todayScore = score(habit, on: day, today: today), todayScore < threshold {
            day = day.advanced(by: -1)
        }
        var streak = 0
        while day >= floorDay {
            if let s = score(habit, on: day, today: today) {
                if s + 1e-9 >= threshold {
                    streak += 1
                } else {
                    break
                }
            }
            day = day.advanced(by: -1)
        }
        return streak
    }

    /// Longest streak of counted days meeting `threshold`.
    func bestStreak(for habit: Habit?, today: Day, threshold: Double = 1.0) -> Int {
        let floorDay = habit?.created ?? earliestDay(default: today)
        guard floorDay <= today else { return 0 }
        var best = 0, current = 0
        var day = floorDay
        while day <= today {
            if let s = score(habit, on: day, today: today) {
                if s + 1e-9 >= threshold {
                    current += 1
                    best = max(best, current)
                } else {
                    current = 0
                }
            }
            day = day.advanced(by: 1)
        }
        return best
    }

    private func score(_ habit: Habit?, on day: Day, today: Day) -> Double? {
        if let habit { return progress(habit, on: day, today: today) }
        return dayProgress(day, today: today)
    }

    struct WeekDayStatus: Hashable, Sendable {
        let day: Day
        let score: Double?
    }

    struct StreakSummary: Hashable, Sendable {
        let current: Int
        let best: Int
        /// True when `today` already meets the threshold.
        let extendedToday: Bool
        /// True when `current > 0` and `today` is not yet complete (at risk).
        let atRisk: Bool
        /// 7 days of the current week (from `firstWeekday`), each with its score or nil.
        let weekDays: [WeekDayStatus]
    }

    func streakSummary(for habit: Habit?, today: Day, threshold: Double? = nil, firstWeekday: Int = Calendar.current.firstWeekday) -> StreakSummary {
        // Overall daily streak rewards hitting >= 70% weighted score; individual habits require 100%.
        let effectiveThreshold = threshold ?? (habit == nil ? 0.70 : 1.0)
        let current = currentStreak(for: habit, today: today, threshold: effectiveThreshold)
        let best = bestStreak(for: habit, today: today, threshold: effectiveThreshold)
        let todayScore = score(habit, on: today, today: today)
        let extendedToday = (todayScore ?? 0) + 1e-9 >= effectiveThreshold
        let atRisk = current > 0 && !extendedToday && todayScore != nil
        let start = today.startOfWeek(firstWeekday: firstWeekday)
        let week = (0..<7).map { i in
            let d = start.advanced(by: i)
            return WeekDayStatus(day: d, score: d <= today ? score(habit, on: d, today: today) : nil)
        }
        return StreakSummary(current: current, best: best, extendedToday: extendedToday, atRisk: atRisk, weekDays: week)
    }
}
