import Foundation

/// Copies of the data in the app's own Documents folder: `latest.json` and one file
/// per day for the last week. They show in Files under On My iPhone › Keves, and
/// `scripts/install.sh` pulls `latest.json` to the Mac once a day while renewing,
/// over the local network. Nothing goes over the internet.
///
/// The shared file itself lives in the app group, which the Mac can't read.
enum Backup {
    static var folder: URL { URL.documentsDirectory.appending(path: "Backups") }
    static let daysKept = 7

    static func save(_ data: KevesData, today: Day) {
        guard !StoreFile.isDemo, let bytes = StoreFile.encode(data) else { return }
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        try? bytes.write(to: folder.appending(path: "latest.json"), options: .atomic)
        try? bytes.write(to: folder.appending(path: "keves-\(today.key).json"), options: .atomic)
        // Keys sort by date, so the oldest come first.
        let daily = ((try? files.contentsOfDirectory(atPath: folder.path())) ?? [])
            .filter { $0.hasPrefix("keves-") }
            .sorted()
        for name in daily.dropLast(daysKept) {
            try? files.removeItem(at: folder.appending(path: name))
        }
    }
}

/// Keves files put in Documents/Add (Files › On My iPhone › Keves › Add, or from a Mac with
/// `devicectl`) add their habits when the app opens, leaving out names already in use.
/// Each file is removed once it is read.
enum HabitInbox {
    static var folder: URL { URL.documentsDirectory.appending(path: "Add") }

    static func take() -> [KevesData] {
        guard !StoreFile.isDemo,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return [] }
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            guard let bytes = try? Data(contentsOf: file), let data = StoreFile.decode(bytes) else { return nil }
            try? FileManager.default.removeItem(at: file)
            return data
        }
    }
}
