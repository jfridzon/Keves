import ActivityKit
import Foundation

/// A group shown on the Lock Screen and in the Dynamic Island while you go through it,
/// such as a morning routine: wake up, make the bed, stretch. Each step is a button.
struct RoutineAttributes: ActivityAttributes {
    struct Step: Codable, Hashable, Identifiable {
        var id: UUID
        var name: String
        var symbol: String
        var done: Bool
    }

    struct ContentState: Codable, Hashable {
        var steps: [Step]
        var progress: Double

        var doneCount: Int { steps.filter(\.done).count }
    }

    var groupID: UUID
    var name: String
    var symbol: String
    var color: HabitColor
    var day: String
}

enum RoutineActivity {
    static func state(for group: Habit, data: KevesData, day: Day, today: Day) -> RoutineAttributes.ContentState {
        let steps = data.children(of: group.id)
            .filter { data.isScheduled($0, on: day) }
            .map { RoutineAttributes.Step(id: $0.id, name: $0.name, symbol: $0.symbol,
                                           done: data.isComplete($0, on: day, today: today)) }
        return .init(steps: steps, progress: data.progress(group, on: day, today: today) ?? 0)
    }

    static func start(groupID: UUID, data: KevesData, now: Date = .now) throws {
        guard let group = data.habit(groupID), group.isGroup else { return }
        let today = Day(now, dayStart: data.settings.dayStart)
        // One routine at a time per group.
        // Only the ID crosses into the task, so this is safe under Swift 6.
        Task {
            for activity in Activity<RoutineAttributes>.activities where activity.attributes.groupID == groupID {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        let attributes = RoutineAttributes(groupID: groupID, name: group.name, symbol: group.symbol,
                                           color: group.color, day: today.key)
        let state = state(for: group, data: data, day: today, today: today)
        let end = today.advanced(by: 1).start(dayStart: data.settings.dayStart)
        _ = try Activity.request(attributes: attributes, content: .init(state: state, staleDate: end))
    }

    /// Brings running routines up to date, and ends a routine a minute after it is finished.
    static func refresh(_ data: KevesData, now: Date = .now) async {
        let today = Day(now, dayStart: data.settings.dayStart)
        for activity in Activity<RoutineAttributes>.activities {
            guard let group = data.habit(activity.attributes.groupID),
                  let day = Day(key: activity.attributes.day) else {
                await activity.end(nil, dismissalPolicy: .immediate)
                continue
            }
            if day != today {
                await activity.end(nil, dismissalPolicy: .immediate)
                continue
            }
            let state = state(for: group, data: data, day: day, today: today)
            let content = ActivityContent(state: state, staleDate: today.advanced(by: 1).start(dayStart: data.settings.dayStart))
            if !state.steps.isEmpty && state.steps.allSatisfy(\.done) {
                await activity.end(content, dismissalPolicy: .after(now.addingTimeInterval(60)))
            } else {
                await activity.update(content)
            }
        }
    }

    static var isRunning: Bool { !Activity<RoutineAttributes>.activities.isEmpty }

    static func isRunning(_ groupID: UUID) -> Bool {
        Activity<RoutineAttributes>.activities.contains { $0.attributes.groupID == groupID && $0.activityState == .active }
    }
}

/// Ultra-thin Lock Screen / Dynamic Island Live Activity for a running amount timer.
struct TimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var running: Bool = true
        /// Where the timer counts from once it has been moved back; nil keeps `start`.
        /// While choosing, set only when the timer was already running.
        var start: Date?
        /// While choosing when it started: how many minutes before `pickedAt`. nil once it runs.
        var minutesAgo: Int?
        var pickedAt: Date?

        var isPicking: Bool { minutesAgo != nil }

        /// The start being chosen.
        var pickedStart: Date? {
            guard let minutesAgo, let pickedAt else { return nil }
            return pickedAt.addingTimeInterval(-Double(minutesAgo) * 60)
        }
    }

    var habitID: UUID
    var name: String
    var symbol: String
    var color: HabitColor
    var start: Date

    /// Where the timer counts from right now.
    func start(in state: ContentState) -> Date { state.start ?? start }
}

enum TimerActivity {
    static func sync(_ data: KevesData) async {
        // End activities whose timer stopped; move the ones whose start moved.
        for activity in Activity<TimerAttributes>.activities {
            let state = activity.content.state
            if state.isPicking, state.start == nil, let start = data.timerStart(activity.attributes.habitID) {
                // Started somewhere else (in Keves, Siri) while choosing: show it running.
                await activity.update(.init(state: .init(running: true, start: start), staleDate: nil))
                TimerPicker.forget(activity.attributes.habitID)
                continue
            }
            if state.isPicking {
                // Left alone while choosing, unless forgotten or its running timer stopped.
                let forgotten = state.pickedAt.map { Date.now.timeIntervalSince($0) > 3600 } ?? true
                let stopped = state.start != nil && data.timerStart(activity.attributes.habitID) == nil
                if forgotten || stopped {
                    await activity.end(nil, dismissalPolicy: .immediate)
                    TimerPicker.forget(activity.attributes.habitID)
                }
                continue
            }
            guard let start = data.timerStart(activity.attributes.habitID) else {
                await activity.end(nil, dismissalPolicy: .immediate)
                continue
            }
            let shown = activity.attributes.start(in: activity.content.state)
            if abs(start.timeIntervalSince(shown)) > 1 {
                await activity.update(.init(state: .init(running: true, start: start), staleDate: nil))
            }
        }
        // Start an activity for any running timer that doesn't have one yet.
        for (idString, start) in data.timers {
            guard let id = UUID(uuidString: idString),
                  let habit = data.habit(id),
                  !Activity<TimerAttributes>.activities.contains(where: {
                      $0.attributes.habitID == id && $0.activityState == .active
                  }) else { continue }
            let attributes = TimerAttributes(habitID: id, name: habit.name, symbol: habit.symbol, color: habit.color, start: start)
            _ = try? Activity.request(attributes: attributes, content: .init(state: .init(running: true, start: start), staleDate: nil))
        }
    }
}
