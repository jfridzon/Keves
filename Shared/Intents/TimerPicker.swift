import ActivityKit
import AppIntents
import Foundation
import WidgetKit

/// Choosing when a timer started, in its Live Activity, like the system Timer from Control
/// Center: the control brings it up, −/+ move the start back, Start runs it from there.
enum TimerPicker {
    /// Habits being set right now, so the control shows it, with when the choosing began.
    private static let key = "timer.picking"

    private static var defaults: UserDefaults {
        StoreFile.appGroup.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    /// Whether a habit's start is being chosen; read by the control.
    static func isPicking(_ id: UUID) -> Bool {
        guard let at = (defaults.dictionary(forKey: key) as? [String: Double])?[id.uuidString] else { return false }
        return Date.now.timeIntervalSince1970 - at < 3600
    }

    private static func remember(_ id: UUID) {
        var all = defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
        all[id.uuidString] = Date.now.timeIntervalSince1970
        defaults.set(all, forKey: key)
    }

    static func forget(_ id: UUID) {
        var all = defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
        all[id.uuidString] = nil
        defaults.set(all, forKey: key)
    }

    static func activity(_ id: UUID) -> Activity<TimerAttributes>? {
        Activity<TimerAttributes>.activities.first {
            $0.attributes.habitID == id && $0.activityState == .active && $0.content.state.isPicking
        }
    }

    private static func reloadControl() {
        ControlCenter.shared.reloadControls(ofKind: "timer-toggle")
    }

    /// Brings up the chooser at "now", or at the running timer's start to change it.
    static func open(_ habit: Habit, running start: Date? = nil) async {
        let now = Date.now
        let minutes = start.map { max(0, Int(now.timeIntervalSince($0) / 60)) } ?? 0
        let state = TimerAttributes.ContentState(running: start != nil, start: start, minutesAgo: minutes, pickedAt: now)
        if let running = Activity<TimerAttributes>.activities.first(where: {
            $0.attributes.habitID == habit.id && $0.activityState == .active
        }) {
            await running.update(.init(state: state, staleDate: nil))
        } else {
            let attributes = TimerAttributes(habitID: habit.id, name: habit.name, symbol: habit.symbol,
                                             color: habit.color, start: now)
            _ = try? Activity.request(attributes: attributes, content: .init(state: state, staleDate: nil))
        }
        remember(habit.id)
        reloadControl()
    }

    /// Moves the start being chosen by some minutes: positive is earlier.
    static func nudge(_ id: UUID, by minutes: Int) async {
        guard let activity = activity(id) else { return }
        var state = activity.content.state
        state.minutesAgo = min(max((state.minutesAgo ?? 0) + minutes, 0), 720)
        await activity.update(.init(state: state, staleDate: nil))
    }

    /// Sets the start being chosen to some minutes ago, from a tap on the ruler.
    static func set(_ id: UUID, to minutes: Int) async {
        guard let activity = activity(id) else { return }
        var state = activity.content.state
        state.minutesAgo = min(max(minutes, 0), 720)
        await activity.update(.init(state: state, staleDate: nil))
    }

    /// Runs the timer from the chosen start.
    static func confirm(_ id: UUID) async {
        guard let activity = activity(id) else { return }
        let state = activity.content.state
        let now = Date.now
        let start = state.minutesAgo == 0 && state.start == nil ? now : min(state.pickedStart ?? now, now)
        await activity.update(.init(state: .init(running: true, start: start), staleDate: nil))
        forget(id)
        var day = Day(ordinal: 0)
        let data = StoreFile.update { data in
            day = Day(.now, dayStart: data.settings.dayStart)
            data.startTimer(id, from: start)
        }
        await Sync.afterChange(data, day: day)
    }

    /// Puts the chooser away: a running timer goes on as it was.
    static func cancel(_ id: UUID) async {
        guard let activity = activity(id) else { return }
        forget(id)
        if let start = StoreFile.read().timerStart(id) {
            await activity.update(.init(state: .init(running: true, start: start), staleDate: nil))
        } else {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        reloadControl()
    }
}

// MARK: Live Activity buttons

/// ‹ › and « » in the chooser: one or five minutes.
struct NudgeTimerStartIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Move a Timer's Start" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitID: String
    @Parameter(title: "Minutes") var minutes: Int

    init() {}
    init(habitID: UUID, minutes: Int) {
        self.habitID = habitID.uuidString
        self.minutes = minutes
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: habitID) { await TimerPicker.nudge(id, by: minutes) }
        return .result()
    }
}

/// A tap on a minute of the ruler.
struct PickTimerMinutesIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Pick a Timer's Start" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitID: String
    @Parameter(title: "Minutes") var minutes: Int

    init() {}
    init(habitID: UUID, minutes: Int) {
        self.habitID = habitID.uuidString
        self.minutes = minutes
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: habitID) { await TimerPicker.set(id, to: minutes) }
        return .result()
    }
}

/// Start in the chooser.
struct ConfirmTimerStartIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Start From the Chosen Time" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitID: String

    init() {}
    init(habitID: UUID) { self.habitID = habitID.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: habitID) { await TimerPicker.confirm(id) }
        return .result()
    }
}

/// The × in the chooser.
struct CancelTimerStartIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Cancel Choosing a Start" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitID: String

    init() {}
    init(habitID: UUID) { self.habitID = habitID.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: habitID) { await TimerPicker.cancel(id) }
        return .result()
    }
}

/// On a running timer: change when it started.
struct ChangeTimerStartIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Change a Timer's Start" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Habit") var habitID: String

    init() {}
    init(habitID: UUID) { self.habitID = habitID.uuidString }

    func perform() async throws -> some IntentResult {
        let data = StoreFile.read()
        guard let id = UUID(uuidString: habitID), let habit = data.habit(id), let start = data.timerStart(id) else {
            return .result()
        }
        await TimerPicker.open(habit, running: start)
        return .result()
    }
}
