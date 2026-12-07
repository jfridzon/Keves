import Foundation

/// Shabbat, Yom Tov and the Hebrew date. Works offline from Foundation's Hebrew calendar.
enum JewishCalendar {
    private static let hebrew = Calendar(identifier: .hebrew)

    // Foundation numbers Hebrew months from Tishrei = 1. Nisan is always 8 and Sivan 10,
    // because Adar I keeps slot 6 even in years that do not have it.
    private static let tishrei = 1, nisan = 8, sivan = 10

    static func isYomTov(_ day: Day, diaspora: Bool) -> Bool {
        let c = hebrew.dateComponents([.month, .day], from: day.noon())
        guard let month = c.month, let d = c.day else { return false }
        switch month {
        case tishrei:
            // Rosh Hashana, Yom Kippur, Sukkot, Shemini Atzeret and Simchat Torah.
            return [1, 2, 10, 15, 22].contains(d) || (diaspora && [16, 23].contains(d))
        case nisan:
            return [15, 21].contains(d) || (diaspora && [16, 22].contains(d))
        case sivan:
            return d == 6 || (diaspora && d == 7)
        default:
            return false
        }
    }

    /// Days when the phone stays off, so nothing is sent and paused habits are left out.
    static func isRestDay(_ day: Day, diaspora: Bool) -> Bool {
        day.isShabbat || isYomTov(day, diaspora: diaspora)
    }

    /// "27 Kislev". Hebrew month names in the user's language.
    static func hebrewDate(_ day: Day, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.calendar = hebrew
        f.locale = locale
        f.dateFormat = "d MMMM"
        return f.string(from: day.noon())
    }
}
