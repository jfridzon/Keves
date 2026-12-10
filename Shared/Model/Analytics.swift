import Foundation

/// Pure data series for the interactive Charts tab. No SwiftUI dependency so it is unit tested.
extension KevesData {
    struct DailyPoint: Identifiable, Hashable, Sendable {
        let day: Day
        let date: Date
        /// Weighted score 0...1, or nil if no counted habits that day.
        let score: Double?
        /// Rolling 7-day average up to `day`, or nil if no counted days in the window.
        let rolling7: Double?

        var id: Day { day }
    }

    struct WeekdayAverage: Identifiable, Hashable, Sendable {
        /// Calendar weekday: 1 = Sunday ... 7 = Saturday.
        let weekday: Int
        let average: Double?
        let sampleCount: Int

        var id: Int { weekday }
    }

    struct HabitRank: Identifiable, Hashable, Sendable {
        let habit: Habit
        let average: Double?
        let share: Double
        let streak: Int
        let perfectDays: Int
        let countedDays: Int

        var id: UUID { habit.id }
    }

    struct TimeLogPoint: Identifiable, Hashable, Sendable {
        let day: Day
        let date: Date
        /// Minutes after `dayStart` when logged.
        let loggedMinutes: Int
        /// Minutes after `dayStart` of the habit's deadline.
        let deadlineMinutes: Int
        let onTime: Bool

        var id: Day { day }
    }

    struct WeeklyAmountPoint: Identifiable, Hashable, Sendable {
        let weekStart: Day
        let date: Date
        let total: Double

        var id: Day { weekStart }
    }

    /// Daily score and 7-day rolling average across `days` days ending on `today`.
    func dailySeries(for habit: Habit?, days: Int, today: Day) -> [DailyPoint] {
        let count = max(days, 1)
        let start = today.advanced(by: -(count - 1))
        var raw: [(day: Day, score: Double?)] = []
        raw.reserveCapacity(count)
        for offset in 0..<count {
            let day = start.advanced(by: offset)
            let value = habit.map { progress($0, on: day, today: today) } ?? dayProgress(day, today: today)
            raw.append((day, value))
        }
        return raw.enumerated().map { idx, item in
            let lo = max(0, idx - 6)
            let window = raw[lo...idx].compactMap(\.score)
            let rolling = window.isEmpty ? nil : window.reduce(0, +) / Double(window.count)
            return DailyPoint(day: item.day, date: item.day.noon(), score: item.score, rolling7: rolling)
        }
    }

    /// Average score grouped by calendar weekday over the last `days` days, ordered from `firstWeekday`.
    func weekdayBreakdown(for habit: Habit?, days: Int, today: Day, firstWeekday: Int = Calendar.current.firstWeekday) -> [WeekdayAverage] {
        let count = max(days, 1)
        let start = today.advanced(by: -(count - 1))
        var buckets: [Int: [Double]] = [:]
        for offset in 0..<count {
            let day = start.advanced(by: offset)
            let value = habit.map { progress($0, on: day, today: today) } ?? dayProgress(day, today: today)
            if let value { buckets[day.weekday, default: []].append(value) }
        }
        return (0..<7).map { i in
            let weekday = (firstWeekday - 1 + i) % 7 + 1
            let vals = buckets[weekday] ?? []
            let avg = vals.isEmpty ? nil : vals.reduce(0, +) / Double(vals.count)
            return WeekdayAverage(weekday: weekday, average: avg, sampleCount: vals.count)
        }
    }

    /// Per-habit (or per-child when `group` is provided) stats over `days` days.
    func habitRanks(in group: Habit? = nil, days: Int, today: Day) -> [HabitRank] {
        let count = max(days, 1)
        let start = today.advanced(by: -(count - 1))
        let list = group.map { children(of: $0.id) } ?? topLevel
        return list.map { habit in
            var scores: [Double] = []
            for offset in 0..<count {
                let day = start.advanced(by: offset)
                if let s = progress(habit, on: day, today: today) { scores.append(s) }
            }
            let avg = scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count)
            let perfect = scores.filter { $0 >= 1 - 1e-9 }.count
            return HabitRank(
                habit: habit,
                average: avg,
                share: share(of: habit),
                streak: currentStreak(for: habit, today: today),
                perfectDays: perfect,
                countedDays: scores.count
            )
        }
    }

    /// Logged times vs deadline for `.time` habits over `days` days.
    func timeSeries(for habit: Habit, days: Int, today: Day) -> [TimeLogPoint] {
        guard habit.kind == .time, !habit.isGroup else { return [] }
        let count = max(days, 1)
        let start = today.advanced(by: -(count - 1))
        let deadlineOffset = Day.offset(ofClock: habit.deadline, dayStart: settings.dayStart)
        var points: [TimeLogPoint] = []
        for offset in 0..<count {
            let day = start.advanced(by: offset)
            guard let time = entry(habit.id, on: day)?.time else { continue }
            let logged = day.minutes(from: time, dayStart: settings.dayStart)
            points.append(TimeLogPoint(
                day: day,
                date: day.noon(),
                loggedMinutes: logged,
                deadlineMinutes: deadlineOffset,
                onTime: logged <= deadlineOffset
            ))
        }
        return points
    }

    /// Weekly logged amount totals for `.amount` habits over `weeks` weeks ending this week.
    func weeklyAmounts(for habit: Habit, weeks: Int, today: Day, firstWeekday: Int = Calendar.current.firstWeekday) -> [WeeklyAmountPoint] {
        guard habit.kind == .amount, !habit.isGroup else { return [] }
        let count = max(weeks, 1)
        let thisWeek = today.startOfWeek(firstWeekday: firstWeekday)
        return (0..<count).map { idx in
            let weekStart = thisWeek.advanced(by: -7 * (count - 1 - idx))
            var sum = 0.0
            for d in 0..<7 {
                let day = weekStart.advanced(by: d)
                if day <= today { sum += entry(habit.id, on: day)?.value ?? 0 }
            }
            return WeeklyAmountPoint(weekStart: weekStart, date: weekStart.noon(), total: sum)
        }
    }
}
