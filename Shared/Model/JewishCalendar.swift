import Foundation

/// Shabbat, Yom Tov and the Hebrew date. Works offline from Foundation's Hebrew calendar.
enum JewishCalendar {
    private static let hebrew = Calendar(identifier: .hebrew)

    // Foundation numbers Hebrew months from Tishrei = 1. Nisan is always 8 and Sivan 10,
    // because Adar I keeps slot 6 even in years that do not have it.
    // Adar (Adar II in a leap year) is therefore always 7, and Av 12.
    private static let tishrei = 1, kislev = 3, adar = 7, nisan = 8, sivan = 10, av = 12

    enum Holiday: Equatable {
        case roshHashana, yomKippur, sukkot, sheminiAtzeret, simchatTorah
        case hanukkah(night: Int)
        case purim, pesach, shavuot, tishaBav
    }

    /// The holiday a day belongs to, including the middle days of Sukkot and Pesach.
    /// Tisha B'Av moves to Sunday when the 9th of Av is Shabbat.
    static func holiday(_ day: Day, diaspora: Bool) -> Holiday? {
        let date = day.noon()
        let c = hebrew.dateComponents([.year, .month, .day], from: date)
        guard let year = c.year, let month = c.month, let d = c.day else { return nil }
        switch (month, d) {
        case (tishrei, 1...2): return .roshHashana
        case (tishrei, 10): return .yomKippur
        case (tishrei, 15...21): return .sukkot
        case (tishrei, 22): return diaspora ? .sheminiAtzeret : .simchatTorah
        case (tishrei, 23) where diaspora: return .simchatTorah
        case (adar, 14): return .purim
        case (nisan, 15...21): return .pesach
        case (nisan, 22) where diaspora: return .pesach
        case (sivan, 6): return .shavuot
        case (sivan, 7) where diaspora: return .shavuot
        case (av, 9) where !day.isShabbat: return .tishaBav
        case (av, 10) where day.advanced(by: -1).isShabbat: return .tishaBav
        default: break
        }
        // Hanukkah starts on 25 Kislev and runs eight days into Tevet.
        if let start = hebrew.date(from: DateComponents(year: year, month: kislev, day: 25)),
           let offset = hebrew.dateComponents([.day], from: hebrew.startOfDay(for: start), to: hebrew.startOfDay(for: date)).day,
           (0..<8).contains(offset) {
            return .hanukkah(night: offset + 1)
        }
        return nil
    }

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
