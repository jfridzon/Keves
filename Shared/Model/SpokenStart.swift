import Foundation

/// When a timer should count from, read from a spoken answer in English or Spanish:
/// "now", "14 minutes", "an hour and a half", "since 4:25", "6:15 pm", "ahora",
/// "hace 20 minutos", "media hora", "desde las 4 y media".
enum SpokenStart {
    /// The moment the answer means, never later than `now` and at most twelve hours back.
    /// Nil when it can't tell.
    static func start(_ spoken: String, now: Date, calendar: Calendar = .current) -> Date? {
        var text = " " + spoken.lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: " ")
            .replacingOccurrences(of: "-", with: " ") + " "
        // "ahora" holds "hora": read it as "now" before looking for hours.
        for word in ["ahorita", "ahora"] { text = text.replacingOccurrences(of: " \(word) ", with: " now ") }
        for (word, number) in words { text = text.replacingOccurrences(of: " \(word) ", with: " \(number) ") }
        text = text.replacingOccurrences(of: "  ", with: " ")

        let numbers = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        let has = { (list: [String]) in list.contains { text.contains($0) } }

        if numbers.isEmpty && !has(["hour", "hora", "half", "media"]) {
            return has(["now", "ahora", "ya", "recien", "just", "right"]) || text.trimmingCharacters(in: .whitespaces).isEmpty ? now : nil
        }

        let isDuration = has([" min", "hour", "hora", "half an", "media hora", " hace ", " ago", " for "])
            && !has([":", " since ", " desde ", " a las ", " at ", " pm ", " am "])
        if isDuration {
            var minutes = 0
            if let hours = number(before: ["hour", "hora", " h "], in: text) { minutes += hours * 60 }
            else if has(["hour", "hora"]) && !has(["half an hour", "half hour", "media hora"]) { minutes += 60 }
            if let mins = number(before: [" min"], in: text) { minutes += mins }
            if has(["half", "media"]) { minutes += 30 }
            if minutes == 0, numbers.count == 1 { minutes = numbers[0] }
            guard minutes > 0, minutes <= 720 else { return nil }
            return now.addingTimeInterval(-Double(minutes) * 60)
        }

        // A number alone is minutes: "14".
        if numbers.count == 1, !has([":", " since ", " desde ", " a las ", " las ", " at ", " pm ", " am ", " y media", " y cuarto"]),
           (1...720).contains(numbers[0]) {
            return now.addingTimeInterval(-Double(numbers[0]) * 60)
        }

        // A time on the clock.
        var hour: Int, minute: Int
        if numbers.count >= 2 {
            hour = numbers[0]; minute = numbers[1]
        } else if numbers[0] >= 100 {
            hour = numbers[0] / 100; minute = numbers[0] % 100
        } else {
            hour = numbers[0]
            minute = has(["y media", "thirty"]) ? 30 : has(["y cuarto", "quarter past"]) ? 15 : 0
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        let pm = has([" pm ", " de la tarde", " de la noche", " in the evening", " at night", " in the afternoon"])
        let am = has([" am ", " de la manana", " in the morning"])
        let today = calendar.startOfDay(for: now)
        func moment(_ h: Int, dayOffset: Int) -> Date? {
            calendar.date(byAdding: .minute, value: dayOffset * 1440 + h * 60 + minute, to: today)
        }
        var candidates: [Date] = []
        if hour > 12 || pm || am {
            let h = pm && hour < 12 ? hour + 12 : am && hour == 12 ? 0 : hour
            candidates = [-1, 0].compactMap { moment(h, dayOffset: $0) }
        } else {
            let h = hour % 12
            candidates = [-1, 0].flatMap { day in [h, h + 12].compactMap { moment($0, dayOffset: day) } }
        }
        guard let start = candidates.filter({ $0 <= now }).max(), now.timeIntervalSince(start) <= 12 * 3600 else { return nil }
        return start
    }

    /// The number just before one of `units`: "2 hours" → 2.
    private static func number(before units: [String], in text: String) -> Int? {
        for unit in units {
            guard let range = text.range(of: unit) else { continue }
            let before = text[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            if let last = before.split(separator: " ").last, let n = Int(last) { return n }
        }
        return nil
    }

    /// Numbers Siri may write out as words. Longer ones first, so "twenty five" wins over "five".
    private static let words: [(String, Int)] = {
        let english = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
                       "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]
        let spanish = ["uno", "dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho", "nueve", "diez", "once", "doce",
                       "trece", "catorce", "quince", "dieciseis", "diecisiete", "dieciocho", "diecinueve", "veinte"]
        var list: [(String, Int)] = []
        for (i, w) in english.enumerated() { list.append((w, i + 1)) }
        for (i, w) in spanish.enumerated() { list.append((w, i + 1)) }
        list += [("thirty", 30), ("forty", 40), ("fifty", 50), ("treinta", 30), ("cuarenta", 40), ("cincuenta", 50),
                 ("veinticinco", 25), ("una", 1), ("un", 1), ("a couple", 2)]
        for (tens, value) in [("twenty", 20), ("thirty", 30), ("forty", 40), ("fifty", 50)] {
            for (i, w) in english.prefix(9).enumerated() { list.append(("\(tens) \(w)", value + i + 1)) }
        }
        for (tens, value) in [("treinta", 30), ("cuarenta", 40), ("cincuenta", 50)] {
            for (i, w) in spanish.prefix(9).enumerated() { list.append(("\(tens) y \(w)", value + i + 1)) }
        }
        for (i, w) in ["veintiuno", "veintidos", "veintitres", "veinticuatro", "veinticinco", "veintiseis", "veintisiete", "veintiocho", "veintinueve"].enumerated() {
            list.append((w, 21 + i))
        }
        return list.sorted { $0.0.count > $1.0.count }
    }()
}
