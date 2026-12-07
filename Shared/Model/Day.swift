import Foundation

/// A calendar day, independent of time zone. Stored as a day count since 1970-01-01
/// so that comparing, stepping and hashing are plain integer operations.
struct Day: Hashable, Comparable, Strideable, Sendable {
    let ordinal: Int

    init(ordinal: Int) { self.ordinal = ordinal }

    init(year: Int, month: Int, day: Int) {
        // Days from civil, after Howard Hinnant's algorithm.
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        ordinal = era * 146_097 + doe - 719_468
    }

    var components: (year: Int, month: Int, day: Int) {
        let z = ordinal + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    /// 1 = Sunday … 7 = Saturday, matching `Calendar.component(.weekday)`.
    var weekday: Int { ((ordinal + 4) % 7 + 7) % 7 + 1 }

    var isShabbat: Bool { weekday == 7 }

    /// "2026-12-07". Used as the storage key.
    var key: String {
        let c = components
        return String(format: "%04d-%02d-%02d", c.year, c.month, c.day)
    }

    init?(key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    static func < (a: Day, b: Day) -> Bool { a.ordinal < b.ordinal }
    func distance(to other: Day) -> Int { other.ordinal - ordinal }
    func advanced(by n: Int) -> Day { Day(ordinal: ordinal + n) }

    // MARK: Dates

    /// The day a moment belongs to, when days end at `dayStart` minutes after midnight.
    /// With the default of 3:00, studying at 1:00 counts for the evening before.
    init(_ date: Date, dayStart: Int, calendar: Calendar = .current) {
        let shifted = date.addingTimeInterval(TimeInterval(-dayStart * 60))
        let c = calendar.dateComponents([.year, .month, .day], from: shifted)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Midnight of this day in `calendar`'s time zone.
    func midnight(calendar: Calendar = .current) -> Date {
        let c = components
        return calendar.date(from: DateComponents(year: c.year, month: c.month, day: c.day)) ?? .distantPast
    }

    /// When this day begins, given the day-start setting.
    func start(dayStart: Int, calendar: Calendar = .current) -> Date {
        midnight(calendar: calendar).addingTimeInterval(TimeInterval(dayStart * 60))
    }

    /// Noon is safe from daylight-saving edges, so formatters use it.
    func noon(calendar: Calendar = .current) -> Date {
        midnight(calendar: calendar).addingTimeInterval(12 * 3600)
    }

    /// Minutes from this day's start to `date`. Used to judge "before 6:30" style habits,
    /// including deadlines after midnight such as "lights out by 12:15".
    func minutes(from date: Date, dayStart: Int, calendar: Calendar = .current) -> Int {
        Int(date.timeIntervalSince(start(dayStart: dayStart, calendar: calendar)) / 60)
    }

    /// Converts a clock time (minutes after midnight) to minutes after the day start.
    static func offset(ofClock minutes: Int, dayStart: Int) -> Int {
        ((minutes - dayStart) % 1440 + 1440) % 1440
    }

    /// The first day of the week containing this day.
    func startOfWeek(firstWeekday: Int) -> Day {
        advanced(by: -((weekday - firstWeekday + 7) % 7))
    }
}

extension Day: Codable {
    init(from decoder: Decoder) throws {
        let key = try decoder.singleValueContainer().decode(String.self)
        guard let day = Day(key: key) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad day \(key)"))
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(key)
    }
}
