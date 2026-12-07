import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var notifications: UNAuthorizationStatus = .notDetermined
    @State private var importing = false
    @State private var pendingImport: KevesData?
    @State private var importFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("New day starts at", selection: dayStartBinding, displayedComponents: .hourAndMinute)
                } footer: {
                    Text("Anything you mark before this time counts for the day before.")
                }

                Section {
                    if let pause = store.data.settings.pauses.active(on: store.today) {
                        LabeledContent("All habits paused", value: pause.untilText)
                        Button("Resume") { store.change { $0.resumeAll(on: store.today) } }
                    } else {
                        Menu {
                            Button("For a Week") { pauseAll(days: 7) }
                            Button("For Two Weeks") { pauseAll(days: 14) }
                            Button("Until I Resume") { pauseAll(days: nil) }
                        } label: {
                            Label("Pause All Habits", systemImage: "pause.circle")
                        }
                    }
                } header: {
                    Text("Away")
                } footer: {
                    Text("For a trip or a sick week. Nothing is deleted, no reminders are sent, and those days don’t count as missed.")
                }

                Section {
                    Toggle("Shabbat and Yom Tov", isOn: setting(\.jewishCalendar))
                    if store.data.settings.jewishCalendar {
                        Toggle("Show Hebrew date", isOn: setting(\.showsHebrewDate))
                        Toggle("Two days of Yom Tov", isOn: setting(\.diaspora))
                    }
                } header: {
                    Text("Calendar")
                } footer: {
                    Text(store.data.settings.jewishCalendar
                         ? "No reminders on Shabbat and Yom Tov, and habits can pause on those days. Outside Israel, Yom Tov is two days."
                         : "Turn on for the Hebrew date, and to pause habits and reminders on Shabbat and Yom Tov.")
                }

                Section("Notifications") {
                    switch notifications {
                    case .authorized, .provisional, .ephemeral:
                        Label("On", systemImage: "bell.badge")
                    case .denied:
                        Button("Turn On in Settings", systemImage: "bell.slash") { openSettings() }
                    default:
                        Button("Allow Notifications", systemImage: "bell") {
                            Task {
                                _ = await Reminders.requestPermission()
                                await refreshStatus()
                                await Reminders.reschedule(store.data)
                            }
                        }
                    }
                }

                Section {
                    ShareLink(item: ExportFile(data: store.data), preview: SharePreview("Keves backup", image: Image(systemName: "doc")))
                    {
                        Label("Export Data", systemImage: "square.and.arrow.up")
                    }
                    Button("Import Data", systemImage: "square.and.arrow.down") { importing = true }
                } header: {
                    Text("Data")
                } footer: {
                    Text("Your data stays on this iPhone and is included in its iCloud backup. Export saves a copy you can keep in Files.")
                }

                Section {
                    Button("Language", systemImage: "globe") { openSettings() }
                    Link(destination: URL(string: "https://github.com/jfridzon/keves")!) {
                        Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                } footer: {
                    Text("Keves \(version)")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(role: .close) { dismiss() } }
            }
            .task { await refreshStatus() }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let bytes = try? Data(contentsOf: url), let data = StoreFile.decode(bytes) {
                    pendingImport = data
                } else {
                    importFailed = true
                }
            }
            .confirmationDialog("Replace all data?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                                titleVisibility: .visible) {
                Button("Replace", role: .destructive) {
                    if let pendingImport { store.importData(pendingImport) }
                    pendingImport = nil
                }
            } message: {
                Text("Your current habits and history are replaced by the backup.")
            }
            .alert("This file isn’t a Keves backup.", isPresented: $importFailed) {}
        }
    }

    private func pauseAll(days: Int?) {
        let today = store.today
        store.change { $0.pauseAll(from: today, until: days.map { today.advanced(by: $0 - 1) }) }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private var dayStartBinding: Binding<Date> {
        Binding {
            let m = store.data.settings.dayStart
            return Calendar.current.date(from: DateComponents(hour: m / 60, minute: m % 60)) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            // Keep it in the early morning: a "day" that starts at noon would be confusing.
            let minutes = min((c.hour ?? 0) * 60 + (c.minute ?? 0), 6 * 60)
            store.change { $0.settings.dayStart = minutes }
        }
    }

    private func setting(_ keyPath: WritableKeyPath<Settings, Bool>) -> Binding<Bool> {
        Binding {
            store.data.settings[keyPath: keyPath]
        } set: { value in
            store.change { $0.settings[keyPath: keyPath] = value }
        }
    }

    private func refreshStatus() async {
        notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}

/// The backup as a JSON file for the share sheet.
struct ExportFile: Transferable {
    let data: KevesData

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let day = Day(.now, dayStart: file.data.settings.dayStart)
            let url = URL.temporaryDirectory.appending(path: "Keves \(day.key).json")
            try (StoreFile.encode(file.data) ?? Data()).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}
