import Foundation
import UserNotifications

/// Local reminders, scheduled a week ahead. A reminder is only sent if the habit
/// is not done yet: marking it done removes that day's reminder, and the week
/// is rebuilt whenever the app opens. Nothing is sent on Shabbat or Yom Tov.
enum Reminders {
    static let category = "habit"
    static let doneAction = "done"
    static let startCategory = "timer-start"
    static let startAction = "start"
    static let stopCategory = "timer-stop"
    static let stopAction = "stop"
    static let arriveCategory = "place-arrive"
    static let leaveCategory = "place-leave"
    static let adjustAction = "adjust"
    private static let prefix = "r."
    private static let startPrefix = "t."
    private static let stopPrefix = "x."
    static let daysAhead = 7

    static func registerCategory() {
        let done = UNNotificationAction(identifier: doneAction, title: String(localized: "Done"), options: [])
        let start = UNNotificationAction(identifier: startAction, title: String(localized: "Start Timer"), options: [])
        let stop = UNNotificationAction(identifier: stopAction, title: String(localized: "Stop Timer"), options: [])
        // Starting opens Keves so its Live Activity can begin; stopping works from the lock screen.
        let arriveStart = UNNotificationAction(identifier: startAction, title: String(localized: "Start Timer"), options: [.foreground])
        let arriveAdjust = UNNotificationAction(identifier: adjustAction, title: String(localized: "Change Start…"), options: [.foreground])
        let leaveStop = UNNotificationAction(identifier: stopAction, title: String(localized: "Stop Timer"), options: [])
        let leaveAdjust = UNNotificationAction(identifier: adjustAction, title: String(localized: "Change End…"), options: [.foreground])
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: arriveCategory, actions: [arriveStart, arriveAdjust], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: leaveCategory, actions: [leaveStop, leaveAdjust], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: category, actions: [done], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: startCategory, actions: [start], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: stopCategory, actions: [stop], intentIdentifiers: [], options: []),
        ])
    }

    /// The habit a timer notification is about.
    static func timerHabit(_ identifier: String) -> UUID? {
        for p in [startPrefix, stopPrefix] where identifier.hasPrefix(p) {
            return UUID(uuidString: String(identifier.dropFirst(p.count).prefix(36)))
        }
        return nil
    }

    /// Keeps the "stop the timer" reminder in step with running timers: one at the end of
    /// the planned session a timer started in, none for a timer started at another time.
    static func syncTimers(_ data: KevesData, now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        for habit in data.active where habit.isTimed || data.timerStart(habit.id) != nil {
            let id = stopPrefix + habit.id.uuidString
            guard let start = data.timerStart(habit.id), let (_, end) = data.session(of: habit, startedAt: start), end > now else {
                center.removePendingNotificationRequests(withIdentifiers: [id])
                if data.timerStart(habit.id) == nil { center.removeDeliveredNotifications(withIdentifiers: [id]) }
                continue
            }
            if await center.pendingNotificationRequests().contains(where: { $0.identifier == id }) { continue }
            let content = UNMutableNotificationContent()
            content.title = habit.name
            content.body = String(localized: "Done? Tap to stop the timer.")
            content.sound = .default
            content.categoryIdentifier = stopCategory
            content.threadIdentifier = habit.id.uuidString
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(end.timeIntervalSince(now), 1), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func identifier(_ id: UUID, _ day: Day) -> String { "\(prefix)\(id.uuidString).\(day.key)" }

    /// Parses an identifier back into the habit and day.
    static func parse(_ identifier: String) -> (UUID, Day)? {
        guard identifier.hasPrefix(prefix) else { return nil }
        let rest = identifier.dropFirst(prefix.count)
        guard let dot = rest.firstIndex(of: "."),
              let id = UUID(uuidString: String(rest[..<dot])),
              let day = Day(key: String(rest[rest.index(after: dot)...])) else { return nil }
        return (id, day)
    }

    /// Removes the reminder for a habit (and its group) once it is done.
    static func clearIfDone(_ data: KevesData, day: Day, now: Date = .now) {
        let today = Day(now, dayStart: data.settings.dayStart)
        let ids = data.active.filter { $0.reminder != nil && data.isComplete($0, on: day, today: today) }
            .map { identifier($0.id, day) }
        guard !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// Rebuilds the next week of reminders from scratch.
    static func reschedule(_ data: KevesData, now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
            .filter { id in
                id.hasPrefix(prefix) || id.hasPrefix(startPrefix)
            }
        center.removePendingNotificationRequests(withIdentifiers: pending)

        guard await center.notificationSettings().authorizationStatus == .authorized else { return }

        let today = Day(now, dayStart: data.settings.dayStart)
        var requests: [UNNotificationRequest] = []
        for habit in data.active where habit.reminder != nil {
            guard let minutes = habit.reminder else { continue }
            for offset in 0..<daysAhead {
                let day = today.advanced(by: offset)
                guard data.isScheduled(habit, on: day), !data.isRestDay(day),
                      !data.isComplete(habit, on: day, today: today) else { continue }
                // A clock time before the day start belongs to the next calendar date.
                let offsetMinutes = Day.offset(ofClock: minutes, dayStart: data.settings.dayStart)
                let fire = day.start(dayStart: data.settings.dayStart).addingTimeInterval(TimeInterval(offsetMinutes * 60))
                guard fire > now, !data.isQuiet(habit, at: fire) else { continue }
                requests.append(request(for: habit, day: day, fire: fire, data: data, today: today))
            }
        }
        // Timed habits: a reminder to start the timer when each planned session begins.
        for habit in data.active where habit.isTimed {
            for offset in 0..<daysAhead {
                let day = today.advanced(by: offset)
                guard data.isScheduled(habit, on: day), !data.isRestDay(day) else { continue }
                let midnight = day.midnight()
                for session in habit.sessions where session.weekdays.contains(day.weekday) {
                    let fire = midnight.addingTimeInterval(TimeInterval(session.start * 60))
                    guard fire > now, !data.isQuiet(habit, at: fire), data.timerStart(habit.id) == nil || offset > 0 else { continue }
                    requests.append(startRequest(for: habit, session: session, fire: fire))
                }
            }
        }
        // iOS keeps at most 64 pending notifications per app.
        for request in requests.sorted(by: { fireDate($0) < fireDate($1) }).prefix(60) {
            try? await center.add(request)
        }
    }

    private static func request(for habit: Habit, day: Day, fire: Date, data: KevesData, today: Day) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = habit.name
        if habit.isGroup {
            let names = data.children(of: habit.id).map(\.name)
            content.body = names.formatted(.list(type: .and))
        } else {
            content.body = String(localized: "Not done yet")
        }
        content.sound = .default
        content.categoryIdentifier = category
        content.threadIdentifier = habit.id.uuidString
        content.interruptionLevel = .active
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: identifier(habit.id, day), content: content, trigger: trigger)
    }

    private static func startRequest(for habit: Habit, session: Session, fire: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = habit.name
        content.body = String(localized: "Tap to start the timer.")
        content.sound = .default
        content.categoryIdentifier = startCategory
        content.threadIdentifier = habit.id.uuidString
        content.interruptionLevel = .active
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let id = "\(startPrefix)\(habit.id.uuidString).\(Int(fire.timeIntervalSince1970))"
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    private static func fireDate(_ request: UNNotificationRequest) -> Date {
        (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture
    }
}
