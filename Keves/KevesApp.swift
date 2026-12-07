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
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// "Done" on a reminder marks the habit without opening the app.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == Reminders.doneAction,
              let (id, day) = Reminders.parse(response.notification.request.identifier) else { return }
        let data = StoreFile.update { $0.setDone(id, on: day, done: true) }
        await Sync.afterChange(data, day: day)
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
        scheduleReminders()
        Task { await RoutineActivity.refresh(data) }
    }

    private func reloadFromDisk() {
        guard !StoreFile.isDemo else { return }
        let fresh = StoreFile.read()
        if fresh != data { data = fresh }
    }

    /// Every edit from the UI goes through here.
    func change(on day: Day? = nil, _ body: (inout KevesData) -> Void) {
        if StoreFile.isDemo {
            body(&data)
        } else {
            data = StoreFile.update(body)
        }
        let data = data
        let day = day ?? today
        Task { await Sync.afterChange(data, day: day) }
        scheduleReminders()
        KevesShortcuts.updateAppShortcutParameters()
    }

    func tap(_ habit: Habit, on day: Day) {
        change(on: day) { $0.tap(habit.id, on: day) }
    }

    private func scheduleReminders() {
        guard !StoreFile.isDemo else { return }
        rescheduleTask?.cancel()
        let data = data
        rescheduleTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await Reminders.reschedule(data)
        }
    }

    func importData(_ imported: KevesData) {
        change { $0 = imported }
    }
}
