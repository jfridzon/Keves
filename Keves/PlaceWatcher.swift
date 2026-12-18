import CoreLocation
import UserNotifications

/// Watches the places of timed habits, like a library. iOS wakes Keves when you cross the
/// edge of one, even when Keves is closed: arriving offers to start the timer from that
/// moment, leaving to stop it at the moment you left. Only those places are watched; where
/// you go is never stored.
@MainActor
final class PlaceWatcher: NSObject, CLLocationManagerDelegate {
    static let shared = PlaceWatcher()
    private let manager = CLLocationManager()
    private static let prefix = "place."

    override init() {
        super.init()
        manager.delegate = self
    }

    /// Called at launch, so a crossing that woke Keves is delivered.
    func start() { sync(StoreFile.read()) }

    var authorization: CLAuthorizationStatus { manager.authorizationStatus }
    var isPrecise: Bool { manager.accuracyAuthorization == .fullAccuracy }

    /// Asks for "Always", needed to notice crossings while Keves is closed.
    func requestAccess() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        default: break
        }
    }

    /// Watches exactly the places of active timed habits.
    func sync(_ data: KevesData) {
        guard !StoreFile.isDemo else { return }
        let wanted = Dictionary(uniqueKeysWithValues: data.active.compactMap { habit in
            habit.isTimed && habit.place.map({ $0.latitude != 0 || $0.longitude != 0 }) == true ? habit.place.map { (Self.prefix + habit.id.uuidString, $0) } : nil
        })
        for region in manager.monitoredRegions where region.identifier.hasPrefix(Self.prefix) {
            guard let circle = region as? CLCircularRegion, let place = wanted[region.identifier],
                  circle.center.latitude == place.latitude, circle.center.longitude == place.longitude,
                  circle.radius == place.radius else {
                manager.stopMonitoring(for: region)
                continue
            }
        }
        guard !wanted.isEmpty else { return }
        if manager.authorizationStatus == .notDetermined || manager.authorizationStatus == .authorizedWhenInUse {
            requestAccess()
        }
        let watched = Set(manager.monitoredRegions.map(\.identifier))
        for (id, place) in wanted where !watched.contains(id) {
            let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude),
                                          radius: min(max(place.radius, 50), manager.maximumRegionMonitoringDistance),
                                          identifier: id)
            region.notifyOnEntry = true
            region.notifyOnExit = true
            manager.startMonitoring(for: region)
        }
    }

    // MARK: Crossings

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let id = region.identifier, now = Date.now
        Task { @MainActor in await self.crossed(id, entering: true, at: now) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        let id = region.identifier, now = Date.now
        Task { @MainActor in await self.crossed(id, entering: false, at: now) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            // After "While Using", ask once more for "Always".
            if self.manager.authorizationStatus == .authorizedWhenInUse { self.manager.requestAlwaysAuthorization() }
            self.sync(StoreFile.read())
        }
    }

    private func crossed(_ identifier: String, entering: Bool, at time: Date) async {
        guard identifier.hasPrefix(Self.prefix),
              let id = UUID(uuidString: String(identifier.dropFirst(Self.prefix.count))) else { return }
        let data = StoreFile.read()
        guard let habit = data.habit(id), habit.isTimed, !habit.archived else { return }
        let running = data.timerStart(id)
        // Arriving with the timer already on, or leaving with it off: nothing to ask.
        if entering == (running != nil) { return }
        let clock = time.formatted(date: .omitted, time: .shortened)
        let content = UNMutableNotificationContent()
        content.sound = .default
        content.userInfo = ["at": time.timeIntervalSince1970, "habit": id.uuidString]
        if entering {
            content.title = String(localized: "Arrived · \(habit.name)")
            content.body = String(localized: "Start the timer from \(clock)?")
            content.categoryIdentifier = Reminders.arriveCategory
        } else if let running {
            let minutes = Int(time.timeIntervalSince(running) / 60)
            content.title = String(localized: "Left · \(habit.name)")
            content.body = String(localized: "Stop at \(clock)? \(Format.minutes(max(minutes, 0))) in all.")
            content.categoryIdentifier = Reminders.leaveCategory
        }
        let request = UNNotificationRequest(identifier: identifier + (entering ? ".in" : ".out"), content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    // MARK: Answers

    /// What the notification's buttons do. Returns false when it isn't one of ours.
    nonisolated static func handle(_ response: UNNotificationResponse) async -> Bool {
        let content = response.notification.request.content
        guard content.categoryIdentifier == Reminders.arriveCategory || content.categoryIdentifier == Reminders.leaveCategory,
              let raw = content.userInfo["habit"] as? String, let id = UUID(uuidString: raw),
              let at = content.userInfo["at"] as? Double else { return content.categoryIdentifier.hasPrefix("place-") }
        let time = Date(timeIntervalSince1970: at)
        let action = response.actionIdentifier
        let arriving = content.categoryIdentifier == Reminders.arriveCategory
        let data: KevesData
        if arriving {
            // Start from the moment you arrived; Change Start… and a tap open the ruler to fix it.
            data = StoreFile.update { $0.startTimer(id, from: time) }
            if action != Reminders.startAction { await MainActor.run { TimerRoute.request(id) } }
        } else if action == Reminders.stopAction {
            data = StoreFile.update { $0.stopTimer(id, at: time) }
        } else if action == Reminders.adjustAction || action == UNNotificationDefaultActionIdentifier {
            await MainActor.run { TimerRoute.requestEnd(id, at: time) }
            return true
        } else {
            return true
        }
        await Sync.afterChange(data, day: Day(time, dayStart: data.settings.dayStart))
        await Reminders.reschedule(data)
        return true
    }
}
