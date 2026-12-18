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

    @Test func namesHolidays() {
        let h = { (y: Int, m: Int, d: Int, diaspora: Bool) in JewishCalendar.holiday(Day(year: y, month: m, day: d), diaspora: diaspora) }
        // Hanukkah 5787: December 5 to 12, 2026.
        #expect(h(2026, 12, 4, true) == nil)
        #expect(h(2026, 12, 5, true) == .hanukkah(night: 1))
        #expect(h(2026, 12, 12, true) == .hanukkah(night: 8))
        #expect(h(2026, 12, 13, true) == nil)
        // Pesach 5786 began April 2, 2026; the 8th day is only outside Israel.
        #expect(h(2026, 4, 5, false) == .pesach)
        #expect(h(2026, 4, 9, true) == .pesach)
        #expect(h(2026, 4, 9, false) == nil)
        // Purim 5787 (a leap year, so in Adar II): March 23, 2027.
        #expect(h(2027, 3, 23, true) == .purim)
        #expect(h(2026, 9, 21, true) == .yomKippur)
        // Sukkot 5787 began September 26, 2026. In Israel Shemini Atzeret is Simchat Torah.
        #expect(h(2026, 10, 3, true) == .sheminiAtzeret)
        #expect(h(2026, 10, 3, false) == .simchatTorah)
        #expect(h(2026, 10, 4, true) == .simchatTorah)
        #expect(h(2026, 10, 4, false) == nil)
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

    @Test func timerCanStartEarlierOrMoveItsStart() {
        var data = KevesData()
        var habit = Habit(name: "Work", kind: .amount, created: today)
        habit.timer = true
        habit.unit = "min"
        data.habits = [habit]
        // Forgot to start it: it counts from 13 minutes before now.
        data.startTimer(habit.id, from: at(9, 0), now: at(9, 13))
        #expect(data.timerStart(habit.id) == at(9, 0))
        // Already running: the start moves, and never past now.
        data.startTimer(habit.id, from: at(8, 50), now: at(9, 13))
        #expect(data.timerStart(habit.id) == at(8, 50))
        data.moveTimerStart(habit.id, to: at(9, 30), now: at(9, 13))
        #expect(data.timerStart(habit.id) == at(9, 13))
        data.moveTimerStart(habit.id, to: at(8, 45), now: at(9, 13))
        data.stopTimer(habit.id, at: at(9, 15))
        #expect(data.entry(habit.id, on: today)?.value == 30)
        // The shift is kept from when to when, for the timesheet.
        #expect(data.shifts(habit.id, on: today) == [Shift(start: at(8, 45), end: at(9, 15))])
        // Nothing to move once it has stopped.
        data.moveTimerStart(habit.id, to: at(8, 0))
        #expect(data.timerStart(habit.id) == nil)
    }

    @Test func monthlyHabitsFallOnTheirDays() {
        var data = KevesData()
        let rent = Habit(name: "Rent", kind: .check, schedule: Schedule(mode: .monthly, monthDays: [1]),
                         created: Day(year: 2026, month: 1, day: 1))
        let late = Habit(name: "Card", kind: .check, schedule: Schedule(mode: .monthly, monthDays: [20, 31]),
                         created: Day(year: 2026, month: 1, day: 1))
        data.habits = [rent, late]
        #expect(data.isScheduled(rent, on: Day(year: 2026, month: 12, day: 1)))
        // Other days don't count on their own.
        let today = Day(year: 2026, month: 12, day: 31)
        #expect(data.progress(rent, on: Day(year: 2026, month: 12, day: 2), today: today) == nil)
        #expect(data.isScheduled(late, on: Day(year: 2026, month: 12, day: 20)))
        // The 31st falls on the last day of a shorter month.
        #expect(data.isScheduled(late, on: Day(year: 2026, month: 2, day: 28)))
        #expect(data.progress(late, on: Day(year: 2026, month: 2, day: 27), today: today) == nil)
        #expect(data.isScheduled(late, on: Day(year: 2026, month: 12, day: 31)))
        #expect(data.progress(late, on: Day(year: 2026, month: 12, day: 30), today: today) == nil)
    }

    @Test func monthlyHabitsStayUntilDone() {
        var data = KevesData()
        let rent = Habit(name: "Rent", kind: .check, schedule: Schedule(mode: .monthly, monthDays: [1]),
                         created: Day(year: 2026, month: 1, day: 1))
        data.habits = [rent]
        let first = Day(year: 2026, month: 12, day: 1)
        let today = Day(year: 2026, month: 12, day: 10)
        // Not paid on the 1st: still there on the 3rd, as a day that doesn't count by itself.
        #expect(data.isScheduled(rent, on: first.advanced(by: 2)))
        #expect(data.overdueSince(rent, on: first.advanced(by: 2)) == first)
        #expect(data.progress(rent, on: first.advanced(by: 2), today: today) == nil)
        #expect(data.progress(rent, on: first, today: today) == 0)
        // Paid on the 3rd: the 1st counts as done, and it is gone from the 4th.
        data.setDone(rent.id, on: first.advanced(by: 2), done: true)
        #expect(data.progress(rent, on: first, today: today) == 1)
        #expect(data.isScheduled(rent, on: first.advanced(by: 2)))
        #expect(!data.isScheduled(rent, on: first.advanced(by: 3)))
        #expect(data.overdueSince(rent, on: first.advanced(by: 2)) == nil)
    }

    @Test func eveningHabitsSkipTheDayBeforeShabbat() {
        var data = KevesData()
        data.settings.jewishCalendar = true
        var arvit = Habit(name: "Arvit", created: Day(year: 2026, month: 1, day: 1))
        arvit.pausesOnRestEves = true
        var minja = Habit(name: "Minja", created: Day(year: 2026, month: 1, day: 1))
        minja.pausesOnRestDays = true
        minja.pausesOnRestEves = true
        data.habits = [arvit, minja]
        let friday = Day(year: 2026, month: 12, day: 11), shabbat = friday.advanced(by: 1)
        #expect(!data.isScheduled(arvit, on: friday))
        #expect(data.isScheduled(arvit, on: shabbat))
        #expect(!data.isScheduled(minja, on: friday) && !data.isScheduled(minja, on: shabbat))
        #expect(data.isScheduled(minja, on: friday.advanced(by: -1)))
        // Sending a habit again under its id updates it.
        var changed = arvit
        changed.pausesOnRestEves = false
        var file = KevesData()
        file.habits = [changed]
        #expect(data.addHabits(from: file) == ["Arvit"])
        #expect(data.isScheduled(data.habit(arvit.id)!, on: friday))
    }

    @Test func shiftsCanBeEditedByHand() {
        var data = KevesData()
        var habit = Habit(name: "Library", kind: .amount, created: today)
        habit.timer = true
        habit.unit = "h"
        data.habits = [habit]
        data.startTimer(habit.id, at: at(13, 0))
        data.stopTimer(habit.id, at: at(15, 0))
        data.setAmount(habit.id, on: today, to: 2.5)
        // Half an hour was typed in on top of the timed shift.
        #expect(data.handAmount(habit.id, on: today) == 0.5)
        // Moving the shift, adding one past midnight and dropping one that ends before it starts.
        data.setShifts(habit.id, on: today, to: [
            Shift(start: at(13, 30), end: at(15, 0)),
            Shift(start: at(23, 0), end: at(23, 0).addingTimeInterval(5400)),
            Shift(start: at(16, 0), end: at(15, 0)),
        ], hand: 0.5)
        #expect(data.shifts(habit.id, on: today).count == 2)
        #expect(data.entry(habit.id, on: today)?.value == 3.5)
        #expect(data.handAmount(habit.id, on: today) == 0.5)
        // Deleting everything clears the day.
        data.setShifts(habit.id, on: today, to: [], hand: 0)
        #expect(data.entry(habit.id, on: today) == nil)
        #expect(data.shifts(habit.id, on: today).isEmpty)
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

struct WeightedAndAnalyticsTests {
    let today = Day(year: 2026, month: 12, day: 7)

    @Test func legacyDataDecodesWithNewDefaults() throws {
        let json = """
        {
          "version": 1,
          "habits": [
            {
              "id": "65A35411-B98F-49FA-B307-EFE7BDE89E1B",
              "name": "Morning",
              "symbol": "sunrise",
              "color": "orange",
              "kind": "check",
              "isGroup": true,
              "weight": 1,
              "created": "2026-12-07"
            }
          ],
          "log": {},
          "settings": {
            "dayStart": 180,
            "jewishCalendar": true
          }
        }
        """
        let data = try #require(StoreFile.decode(Data(json.utf8)))
        #expect(data.settings.groupsCollapsedByDefault == true)
        #expect(data.settings.ordersByTime == true)
        #expect(data.habits.first?.weight == 1)
    }

    @Test func topLevelWeightsAffectDayProgress() {
        var data = KevesData()
        let big = Habit(name: "Morning", weight: 9, created: today)
        let small = Habit(name: "Water", weight: 1, created: today)
        data.upsert(big)
        data.upsert(small)
        data.setDone(big.id, on: today, done: true)
        #expect(abs((data.dayProgress(today, today: today) ?? 0) - 0.9) < 0.0001)
        #expect(abs(data.share(of: big) - 0.9) < 0.0001)
        #expect(abs(data.share(of: small) - 0.1) < 0.0001)
    }

    @Test func todayDisplayOrderPutsAvoidInMiddleAndCompletedLast() {
        var data = KevesData()
        let morning = Habit(name: "Morning", kind: .check, order: 0, created: today)
        let avoid = Habit(name: "Avoid 1", kind: .avoid, order: 1, created: today)
        let night = Habit(name: "Night", kind: .check, order: 2, created: today)
        data.habits = [morning, avoid, night]
        data.settings.ordersByTime = false

        #expect(data.todayDisplayOrder(on: today, today: today).map(\.name) == ["Morning", "Night", "Avoid 1"])

        data.setDone(morning.id, on: today, done: true)
        #expect(data.todayDisplayOrder(on: today, today: today).map(\.name) == ["Night", "Avoid 1", "Morning"])

        data.setDone(night.id, on: today, done: true)
        #expect(data.todayDisplayOrder(on: today, today: today).map(\.name) == ["Avoid 1", "Morning", "Night"])
    }

    @Test func visualIntensityKeepsWeakDaysGrayAndSpreadsTheTop() {
        let f = KevesData.visualIntensity(for:)
        #expect(f(0) == 0)
        #expect(f(1) == 1)
        let steps = stride(from: 0.01, through: 0.999, by: 0.01).map(f)
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 < $1 })
        // Weak days stay gray; the usual band is spread out.
        #expect(f(0.60) < 0.05)
        #expect(f(0.90) - f(0.80) >= 0.25)
        // 99% is close to full color: the glow, not the color, marks 100%.
        #expect(f(0.99) > 0.9)
    }

    @Test func streaksSkipPausedDays() {
        var data = KevesData()
        let start = today.advanced(by: -5)
        var habit = Habit(name: "Read", created: start)
        habit.pauses = [Pause(start: today.advanced(by: -2), end: today.advanced(by: -2))]
        data.habits = [habit]
        for offset in [-5, -4, -3, -1, 0] {
            data.setDone(habit.id, on: today.advanced(by: offset), done: true)
        }
        #expect(data.currentStreak(for: habit, today: today) == 5)
        #expect(data.bestStreak(for: habit, today: today) == 5)
    }

    @Test func analyticsSeriesAndBreakdownWork() {
        var data = KevesData()
        let start = today.advanced(by: -6)
        let habit = Habit(name: "Study", kind: .amount, created: start)
        data.habits = [habit]
        data.setAmount(habit.id, on: today.advanced(by: -1), to: 2)
        data.setAmount(habit.id, on: today, to: 1.5)
        let series = data.dailySeries(for: habit, days: 7, today: today)
        #expect(series.count == 7)
        #expect(series.last?.score == 1)
        let weekly = data.weeklyAmounts(for: habit, weeks: 2, today: today, firstWeekday: 1)
        #expect(weekly.count == 2)
        #expect(weekly.last?.total == 3.5)
    }

    @Test func addingHabitsFromAnotherFile() {
        let day = Day(year: 2026, month: 12, day: 15)
        var data = KevesData(habits: [Habit(name: "Read", created: day)])
        var other = KevesData()
        let group = Habit(name: "Evening", isGroup: true, created: day)
        other.habits = [Habit(name: "read", created: day), group,
                        Habit(name: "Journal", parentID: group.id, created: day), Habit(name: "Walk", created: day)]
        #expect(data.addHabits(from: other) == ["Evening", "Walk", "Journal"])
        #expect(data.topLevel.map(\.name) == ["Read", "Evening", "Walk"])
        #expect(data.children(of: group.id).map(\.name) == ["Journal"])
        #expect(data.addHabits(from: other).isEmpty)
    }

    @Test func biweeklyAndChildRestDayAndWeekTotal() {
        var data = KevesData()
        data.settings.jewishCalendar = true
        let friday = Day(year: 2026, month: 12, day: 11) // Friday
        let biweekly = Habit(name: "Payday", schedule: Schedule(mode: .biweekly, weekdays: [6], anchor: friday), created: friday)
        let group = Habit(name: "Morning", isGroup: true, created: friday.advanced(by: -7))
        var child = Habit(name: "Tzedaka", parentID: group.id, created: friday.advanced(by: -7))
        child.pausesOnRestDays = true
        var lib = Habit(name: "Library", kind: .amount, created: friday.advanced(by: -7))
        lib.weeklyGoal = 15
        data.habits = [biweekly, group, child, lib]

        #expect(data.isScheduled(biweekly, on: friday))
        #expect(!data.isScheduled(biweekly, on: friday.advanced(by: 7)))
        #expect(data.isScheduled(biweekly, on: friday.advanced(by: 14)))

        let shabbat = friday.advanced(by: 1)
        #expect(data.isScheduled(group, on: shabbat))
        #expect(!data.isScheduled(child, on: shabbat))

        data.setAmount(lib.id, on: friday, to: 4.5)
        data.setAmount(lib.id, on: friday.advanced(by: -1), to: 3.0)
        #expect(data.weekTotal(lib, containing: friday, today: friday, firstWeekday: 1) == 7.5)
    }
}

struct SpokenStartTests {
    let now = Day(year: 2026, month: 12, day: 15).midnight().addingTimeInterval(18.5 * 3600) // 6:30 PM

    func minutesAgo(_ said: String) -> Int? {
        SpokenStart.start(said, now: now).map { Int((now.timeIntervalSince($0) / 60).rounded()) }
    }

    @Test func understandsNowAndMinutes() {
        #expect(minutesAgo("now") == 0)
        #expect(minutesAgo("Ahora") == 0)
        #expect(minutesAgo("14 minutes") == 14)
        #expect(minutesAgo("14 minutos") == 14)
        #expect(minutesAgo("hace 20 minutos") == 20)
        #expect(minutesAgo("twenty five minutes ago") == 25)
        #expect(minutesAgo("quince minutos") == 15)
        #expect(minutesAgo("14") == 14)
        #expect(minutesAgo("half an hour") == 30)
        #expect(minutesAgo("media hora") == 30)
        #expect(minutesAgo("an hour and a half") == 90)
        #expect(minutesAgo("una hora y media") == 90)
        #expect(minutesAgo("2 hours") == 120)
        #expect(minutesAgo("1 hour 10 minutes") == 70)
    }

    @Test func understandsTimesOnTheClock() {
        #expect(minutesAgo("since 4:25") == 125)
        #expect(minutesAgo("desde las 4:25") == 125)
        #expect(minutesAgo("4 25") == 125)
        #expect(minutesAgo("6:15 pm") == 15)
        #expect(minutesAgo("desde las 4 y media") == 120)
        #expect(minutesAgo("16:25") == 125)
        #expect(minutesAgo("at 12:30") == 360)
        #expect(minutesAgo("banana") == nil)
    }
}
