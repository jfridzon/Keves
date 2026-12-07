import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Reads and writes the one JSON file. The app, the widget extension and intents
/// may run at the same time, so every write is a coordinated read-modify-write.
enum StoreFile {
    static let appGroup = Bundle.main.object(forInfoDictionaryKey: "KevesAppGroup") as? String

    /// Launch arguments: `-demo` shows sample data and never touches the real file.
    static let isDemo = ProcessInfo.processInfo.arguments.contains("-demo")

    static var url: URL {
        if let appGroup, !appGroup.isEmpty,
           let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            return container.appending(path: "keves.json")
        }
        return URL.documentsDirectory.appending(path: "keves.json")
    }

    static func read() -> KevesData {
        if isDemo { return DemoData.make() }
        var result = KevesData()
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { url in
            result = load(url) ?? KevesData()
        }
        return result
    }

    /// Applies `change` to the latest data on disk and saves it. Returns the saved data.
    @discardableResult
    static func update(_ change: (inout KevesData) -> Void) -> KevesData {
        if isDemo {
            var data = DemoData.make()
            change(&data)
            return data
        }
        var result = KevesData()
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &error) { url in
            var data = load(url) ?? KevesData()
            change(&data)
            save(data, to: url)
            result = data
        }
        didChange()
        return result
    }

    /// Replaces everything, for importing a backup.
    static func replace(with data: KevesData) {
        update { $0 = data }
    }

    static func encode(_ data: KevesData) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(data)
    }

    static func decode(_ data: Data) -> KevesData? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(KevesData.self, from: data)
    }

    private static func load(_ url: URL) -> KevesData? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return decode(data)
    }

    private static func save(_ data: KevesData, to url: URL) {
        guard let bytes = encode(data) else { return }
        try? bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Tells widgets, and the app if it is running in this process, that the data changed.
    static func didChange() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        #endif
        NotificationCenter.default.post(name: .kevesDataDidChange, object: nil)
    }
}

extension Notification.Name {
    static let kevesDataDidChange = Notification.Name("KevesDataDidChange")
}
