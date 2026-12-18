import AppIntents
import SwiftUI
import UserNotifications

@main
struct KevesApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = HabitStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { store.becameActive() }
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Reminders.registerCategory()
        PlaceWatcher.shared.start()
        return true
    }

    // Notification callbacks arrive off the main actor; they only touch the file and reminders.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// "Done" on a reminder marks the habit without opening the app.
    /// A timer reminder starts or stops the timer, from its button or by tapping it.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        let action = response.actionIdentifier
        if await PlaceWatcher.handle(response) { return }
        let tapped = action == UNNotificationDefaultActionIdentifier
        if let id = Reminders.timerHabit(request.identifier) {
            let now = Date.now
            let data: KevesData
            switch request.content.categoryIdentifier {
            case Reminders.startCategory where tapped || action == Reminders.startAction:
                data = StoreFile.update { $0.startTimer(id, at: now) }
            case Reminders.stopCategory where tapped || action == Reminders.stopAction:
                data = StoreFile.update { $0.stopTimer(id, at: now) }
            default: return
            }
            await Sync.afterChange(data, day: Day(now, dayStart: data.settings.dayStart))
            await Reminders.reschedule(data)
            return
        }
        guard action == Reminders.doneAction,
              let (id, day) = Reminders.parse(request.identifier) else { return }
        let data = StoreFile.update { $0.setDone(id, on: day, done: true) }
        await Sync.afterChange(data, day: day)
        await Reminders.reschedule(data)
    }
}

/// The app's view of the data. Reads the shared file, and reloads when a widget,
/// control or notification changed it.
@MainActor
@Observable
final class HabitStore {
    private(set) var data: KevesData
    private(set) var now = Date.now
    private var rescheduleTask: Task<Void, Never>?

    var today: Day { Day(now, dayStart: data.settings.dayStart) }

    init() {
        data = StoreFile.read()
        NotificationCenter.default.addObserver(forName: .kevesDataDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadFromDisk() }
        }
    }

    func becameActive() {
        now = .now
        reloadFromDisk()
        for file in HabitInbox.take() { change(undo: nil) { $0.addHabits(from: file) } }
        scheduleReminders()
        Backup.save(data, today: today)
        Task {
            // Sample data never touches the real Live Activities.
            if !StoreFile.isDemo {
                await RoutineActivity.refresh(data)
                await TimerActivity.sync(data)
            }
        }
    }

    private func reloadFromDisk() {
        guard !StoreFile.isDemo else { return }
        let fresh = StoreFile.read()
        if fresh != data { data = fresh }
    }

    /// The last change, for the Undo toast: what it was and the data before it.
    struct UndoStep: Identifiable, Equatable {
        let id = UUID()
        let label: String
        let before: KevesData
    }
    private(set) var undoStep: UndoStep?

    /// Every edit from the UI goes through here. `undo` names it in the Undo toast; nil shows none.
    func change(on day: Day? = nil, undo label: String? = String(localized: "Saved"), _ body: (inout KevesData) -> Void) {
        let before = data
        if StoreFile.isDemo {
            body(&data)
        } else {
            data = StoreFile.update(body)
        }
        let data = data
        let day = day ?? today
        // Sample data never touches the real Live Activities or reminders.
        if !StoreFile.isDemo { Task { await Sync.afterChange(data, day: day) } }
        scheduleReminders()
        KevesShortcuts.updateAppShortcutParameters()
        PlaceWatcher.shared.sync(data)
        if let label, data != before { undoStep = UndoStep(label: label, before: before) }
    }

    /// Puts back what the last change replaced. Leaves the money tab's entries as they are now.
    func undo() {
        guard let step = undoStep else { return }
        undoStep = nil
        change(undo: nil) { current in
            current = step.before
        }
    }

    func dismissUndo(_ id: UUID) {
        if undoStep?.id == id { undoStep = nil }
    }

    func tap(_ habit: Habit, on day: Day) {
        change(on: day, undo: habit.name) { $0.tap(habit.id, on: day) }
    }

    private func scheduleReminders() {
        guard !StoreFile.isDemo else { return }
        rescheduleTask?.cancel()
        let data = data
        rescheduleTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await Reminders.reschedule(data)
            Backup.save(data, today: Day(.now, dayStart: data.settings.dayStart))
        }
    }

    func importData(_ imported: KevesData) {
        change(undo: nil) { $0 = imported }
    }
}
