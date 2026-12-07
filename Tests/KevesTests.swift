import Testing
import Foundation
@testable import Keves

struct DayTests {
    @Test func roundTripsThroughKey() {
        let day = Day(year: 2026, month: 12, day: 7)
        #expect(day.key == "2026-12-07")
        #expect(Day(key: "2026-12-07") == day)
        #expect(day.advanced(by: 25).key == "2027-01-01")
        #expect(Day(year: 2028, month: 2, day: 28).advanced(by: 1).key == "2028-02-29")
    }

    @Test func knowsTheWeekday() {
        #expect(Day(year: 2026, month: 12, day: 5).isShabbat)
        #expect(Day(year: 2026, month: 12, day: 6).weekday == 1)
        #expect(Day(year: 1970, month: 1, day: 1).weekday == 5)
    }

    @Test func lateNightCountsForTheDayBefore() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let oneAM = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 1))!
        #expect(Day(oneAM, dayStart: 180, calendar: calendar) == Day(year: 2026, month: 12, day: 7))
        let fourAM = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 4))!
        #expect(Day(fourAM, dayStart: 180, calendar: calendar) == Day(year: 2026, month: 12, day: 8))
    }

    @Test func clockOffsetsWrapPastMidnight() {
        #expect(Day.offset(ofClock: 6 * 60 + 30, dayStart: 180) == 210)
        #expect(Day.offset(ofClock: 30, dayStart: 180) == 21 * 60 + 30)
    }
}

struct CalendarTests {
    @Test func findsYomTov() {
        // Pesach 5786 began on April 2, 2026.
        let pesach = Day(year: 2026, month: 4, day: 2)
        #expect(JewishCalendar.isYomTov(pesach, diaspora: true))
        #expect(JewishCalendar.isYomTov(pesach.advanced(by: 1), diaspora: true))
        #expect(!JewishCalendar.isYomTov(pesach.advanced(by: 1), diaspora: false))
        // Rosh Hashana 5787: September 12 and 13, 2026.
        #expect(JewishCalendar.isYomTov(Day(year: 2026, month: 9, day: 13), diaspora: false))
        #expect(!JewishCalendar.isYomTov(Day(year: 2026, month: 12, day: 7), diaspora: true))
    }
}

struct ScoringTests {
    let today = Day(year: 2026, month: 12, day: 7)

    func morning() -> (KevesData, Habit, [Habit]) {
        var data = KevesData()
        let start = today.advanced(by: -10)
        data.habits = Templates.routines[0].habits(created: start, order: 0)
        let group = data.habits[0]
        return (data, group, data.children(of: group.id))
    }

    @Test func groupProgressIsWeighted() {
        var (data, group, kids) = morning()
        // Waking up has weight 2 out of a total of 5.
        let wake = kids.first { $0.kind == .time }!
        data.setDone(wake.id, on: today, done: true, now: today.start(dayStart: 180).addingTimeInterval(3600))
        #expect(abs((data.progress(group, on: today, today: today) ?? 0) - 0.4) < 0.0001)
        data.tap(group.id, on: today, now: today.noon())
        #expect(data.progress(group, on: today, today: today) == 1)
        data.tap(group.id, on: today, now: today.noon())
        #expect(data.progress(group, on: today, today: today) == 0)
    }

    @Test func avoidHabitsAreKeptUntilASlip() {
        var data = KevesData()
        let habit = Habit(name: "No social media", kind: .avoid, created: today.advanced(by: -3))
        data.habits = [habit]
        #expect(data.progress(habit, on: today, today: today) == 1)
        data.tap(habit.id, on: today)
        #expect(data.progress(habit, on: today, today: today) == 0)
        data.tap(habit.id, on: today)
        #expect(data.progress(habit, on: today, today: today) == 1)
    }

    @Test func countsCycleBackAfterTheGoal() {
        var data = KevesData()
        let habit = Habit(name: "Glasses of water", kind: .count, target: 2, created: today)
        data.habits = [habit]
        data.tap(habit.id, on: today)
        #expect(data.progress(habit, on: today, today: today) == 0.5)
        data.tap(habit.id, on: today)
        #expect(data.progress(habit, on: today, today: today) == 1)
        data.tap(habit.id, on: today)
        #expect(data.progress(habit, on: today, today: today) == 0)
    }

    @Test func lateCountsAsHalf() {
        var data = KevesData()
        let habit = Habit(name: "Wake up", kind: .time, deadline: 390, created: today)
        data.habits = [habit]
        let early = today.start(dayStart: 180).addingTimeInterval(3 * 3600)   // 6:00
        let late = today.start(dayStart: 180).addingTimeInterval(4 * 3600)    // 7:00
        data.setTime(habit.id, on: today, to: early)
        #expect(data.progress(habit, on: today, today: today) == 1)
        data.setTime(habit.id, on: today, to: late)
        #expect(data.progress(habit, on: today, today: today) == 0.5)
    }

    @Test func sleepDeadlineAfterMidnight() {
        var data = KevesData()
        let habit = Habit(name: "Lights out", kind: .time, deadline: 15, created: today)
        data.habits = [habit]
        let midnight = today.advanced(by: 1).midnight()
        data.setTime(habit.id, on: today, to: midnight.addingTimeInterval(10 * 60))
        #expect(data.progress(habit, on: today, today: today) == 1)
        data.setTime(habit.id, on: today, to: midnight.addingTimeInterval(40 * 60))
        #expect(data.progress(habit, on: today, today: today) == 0.5)
    }

    @Test func pausedHabitsSkipShabbat() {
        var data = KevesData()
        data.settings.jewishCalendar = true
        var habit = Habit(name: "Gym", created: today.advanced(by: -14))
        habit.pausesOnRestDays = true
        data.habits = [habit]
        let shabbat = Day(year: 2026, month: 12, day: 5)
        #expect(data.progress(habit, on: shabbat, today: today) == nil)
        #expect(data.progress(habit, on: shabbat.advanced(by: -1), today: today) == 0)
    }

    @Test func certainDaysOnly() {
        var data = KevesData()
        let habit = Habit(name: "Class", schedule: Schedule(mode: .weekdays, weekdays: [2, 4]), created: today.advanced(by: -14))
        data.habits = [habit]
        #expect(data.progress(habit, on: today, today: today) == 0)          // Monday
        #expect(data.progress(habit, on: today.advanced(by: -1), today: today) == nil)  // Sunday
    }

    @Test func deleteRemovesChildrenAndHistory() {
        var (data, group, kids) = morning()
        data.tap(group.id, on: today, now: today.noon())
        data.delete(group.id)
        #expect(data.habits.isEmpty)
        #expect(data.log.isEmpty)
        #expect(kids.count == 4)
    }

    @Test func encodesAndDecodes() throws {
        var (data, group, _) = morning()
        data.tap(group.id, on: today, now: today.noon())
        let bytes = try #require(StoreFile.encode(data))
        #expect(StoreFile.decode(bytes) == data)
    }
}

struct AmountAndPauseTests {
    let today = Day(year: 2026, month: 12, day: 7)

    @Test func amountsScoreAgainstTheGoal() {
        var data = KevesData()
        var habit = Habit(name: "Study", kind: .amount, created: today)
        habit.goal = 4
        habit.step = 0.5
        data.habits = [habit]
        data.setAmount(habit.id, on: today, to: 3)
        #expect(data.progress(habit, on: today, today: today) == 0.75)
        data.tap(habit.id, on: today)
        #expect(data.entry(habit.id, on: today)?.value == 3.5)
        data.setAmount(habit.id, on: today, to: 5)
        #expect(data.progress(habit, on: today, today: today) == 1)
    }

    @Test func amountWithoutGoalIsDoneWhenAnything() {
        var data = KevesData()
        let habit = Habit(name: "Hours", kind: .amount, created: today)
        data.habits = [habit]
        #expect(data.progress(habit, on: today, today: today) == 0)
        data.setAmount(habit.id, on: today, to: 0.5)
        #expect(data.progress(habit, on: today, today: today) == 1)
    }

    @Test func pausedDaysDontCount() {
        var data = KevesData()
        let habit = Habit(name: "Run", created: today.advanced(by: -30))
        data.habits = [habit]
        let trip = today.advanced(by: -10)
        data.pause(habit.id, from: trip, until: trip.advanced(by: 4))
        #expect(data.progress(habit, on: trip.advanced(by: 2), today: today) == nil)
        #expect(data.progress(habit, on: trip.advanced(by: 5), today: today) == 0)
        #expect(data.progress(habit, on: trip.advanced(by: -1), today: today) == 0)
    }

    @Test func resumingKeepsThePastPaused() {
        var data = KevesData()
        let habit = Habit(name: "Run", created: today.advanced(by: -30))
        data.habits = [habit]
        data.pause(habit.id, from: today.advanced(by: -5), until: nil)
        data.resume(habit.id, on: today)
        #expect(data.progress(habit, on: today.advanced(by: -3), today: today) == nil)
        #expect(data.progress(habit, on: today, today: today) == 0)
    }

    @Test func pauseEverything() {
        var data = KevesData()
        let habit = Habit(name: "Run", created: today.advanced(by: -30))
        data.habits = [habit]
        data.pauseAll(from: today, until: today.advanced(by: 6))
        #expect(data.progress(habit, on: today, today: today) == nil)
        #expect(data.dayProgress(today, today: today) == nil)
        data.resumeAll(on: today)
        #expect(data.progress(habit, on: today, today: today) == 0)
    }

    @Test func restDaysOnlyWithTheJewishCalendarOn() {
        var data = KevesData()
        var habit = Habit(name: "Gym", created: today.advanced(by: -14))
        habit.pausesOnRestDays = true
        data.habits = [habit]
        let shabbat = Day(year: 2026, month: 12, day: 5)
        #expect(data.progress(habit, on: shabbat, today: today) == 0)
        data.settings.jewishCalendar = true
        #expect(data.progress(habit, on: shabbat, today: today) == nil)
    }
}

struct TimerPartialOrderTests {
    let today = Day(year: 2026, month: 12, day: 7)   // a Monday

    func at(_ hour: Int, _ minute: Int, _ day: Day? = nil) -> Date {
        (day ?? today).midnight().addingTimeInterval(TimeInterval(hour * 3600 + minute * 60))
    }

    @Test func partlyDoneCountsHalf() {
        var data = KevesData()
        let habit = Habit(name: "Read", created: today)
        data.habits = [habit]
        data.setPartial(habit.id, on: today, true)
        #expect(data.progress(habit, on: today, today: today) == 0.5)
        #expect(!data.isComplete(habit, on: today, today: today))
        data.tap(habit.id, on: today)
        #expect(data.progress(habit, on: today, today: today) == 1)
    }

    @Test func timerAddsHoursToTheDayItStarted() {
        var data = KevesData()
        var habit = Habit(name: "Work", kind: .amount, created: today)
        habit.timer = true
        habit.unit = "h"
        data.habits = [habit]
        data.setAmount(habit.id, on: today, to: 1)
        data.startTimer(habit.id, at: at(10, 0))
        #expect(data.timerStart(habit.id) != nil)
        let added = data.stopTimer(habit.id, at: at(11, 15))
        #expect(added == 1.25)
        #expect(data.entry(habit.id, on: today)?.value == 2.25)
        #expect(data.timerStart(habit.id) == nil)
    }

    @Test func timerInMinutes() {
        var data = KevesData()
        var habit = Habit(name: "Practice", kind: .amount, created: today)
        habit.timer = true
        habit.unit = "min"
        data.habits = [habit]
        data.startTimer(habit.id, at: at(9, 0))
        data.stopTimer(habit.id, at: at(9, 40))
        #expect(data.entry(habit.id, on: today)?.value == 40)
    }

    @Test func timerFindsItsPlannedTime() {
        var data = KevesData()
        var habit = Habit(name: "Work", kind: .amount, created: today)
        habit.timer = true
        habit.sessions = [Session(weekdays: [2, 3, 4, 5, 6], start: 9 * 60, end: 12 * 60),
                          Session(weekdays: [2], start: 14 * 60, end: 16 * 60)]
        data.habits = [habit]
        // Started a little early for the afternoon session.
        let match = data.session(of: habit, startedAt: at(13, 50))
        #expect(match?.session.start == 14 * 60)
        #expect(match?.end == at(16, 0))
        // A Saturday has no planned time, so no reminder to stop.
        #expect(data.session(of: habit, startedAt: at(14, 0, Day(year: 2026, month: 12, day: 12))) == nil)
    }

    @Test func pauseForAFewHoursOnlyMutes() {
        var data = KevesData()
        let habit = Habit(name: "Run", created: today.advanced(by: -5))
        data.habits = [habit]
        let now = at(10, 0)
        data.pause([habit.id], for: .hours(3), now: now)
        #expect(data.isQuiet(habit, at: at(12, 0)))
        #expect(!data.isQuiet(habit, at: at(13, 30)))
        #expect(data.progress(habit, on: today, today: today) == 0)
    }

    @Test func pauseForWeeksAndMonths() {
        var data = KevesData()
        let a = Habit(name: "A", created: today.advanced(by: -5))
        let b = Habit(name: "B", created: today.advanced(by: -5))
        data.habits = [a, b]
        data.pause([a.id], for: .weeks(2), now: at(10, 0))
        data.pause([b.id], for: .months(1), now: at(10, 0))
        #expect(data.habits[0].pauses.last?.end == today.advanced(by: 13))
        #expect(data.habits[1].pauses.last?.end == Day(year: 2027, month: 1, day: 6))
        data.resumeNow(a.id, now: at(11, 0))
        #expect(data.progress(a, on: today, today: today) == 0)
    }

    @Test func todayIsOrderedByTime() {
        var data = KevesData()
        var evening = Habit(name: "Evening", order: 0, created: today)
        evening.reminder = 21 * 60
        let anytime = Habit(name: "Water", order: 1, created: today)
        let morning = Habit(name: "Wake", kind: .time, deadline: 7 * 60, order: 2, created: today)
        data.habits = [evening, anytime, morning]
        #expect(data.todayOrder(on: today).map(\.name) == ["Wake", "Evening", "Water"])
        data.settings.ordersByTime = false
        #expect(data.todayOrder(on: today).map(\.name) == ["Evening", "Water", "Wake"])
    }
}

struct ReminderTests {
    @Test func identifiersRoundTrip() {
        let id = UUID()
        let day = Day(year: 2026, month: 12, day: 7)
        let parsed = Reminders.parse(Reminders.identifier(id, day))
        #expect(parsed?.0 == id)
        #expect(parsed?.1 == day)
    }
}
