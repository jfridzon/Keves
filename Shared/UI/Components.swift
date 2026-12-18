import SwiftUI
import WidgetKit

// MARK: Color

extension HabitColor {
    var color: Color {
        switch self {
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .cyan: .cyan
        case .brown: .brown
        case .gray: .gray
        case .coral: Color(red: 0.96, green: 0.43, blue: 0.36)
        case .amber: Color(red: 0.92, green: 0.64, blue: 0.14)
        case .emerald: Color(red: 0.11, green: 0.67, blue: 0.45)
        case .sage: Color(red: 0.44, green: 0.64, blue: 0.50)
        case .navy: Color(red: 0.16, green: 0.32, blue: 0.66)
        case .lavender: Color(red: 0.62, green: 0.49, blue: 0.92)
        case .crimson: Color(red: 0.78, green: 0.16, blue: 0.28)
        case .slate: Color(red: 0.38, green: 0.47, blue: 0.56)
        }
    }

    var label: LocalizedStringResource {
        switch self {
        case .blue: "Blue"
        case .indigo: "Indigo"
        case .purple: "Purple"
        case .pink: "Pink"
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .mint: "Mint"
        case .teal: "Teal"
        case .cyan: "Cyan"
        case .brown: "Brown"
        case .gray: "Graphite"
        case .coral: "Coral"
        case .amber: "Amber"
        case .emerald: "Emerald"
        case .sage: "Sage"
        case .navy: "Navy"
        case .lavender: "Lavender"
        case .crimson: "Crimson"
        case .slate: "Slate"
        }
    }
}

extension Habit {
    var tint: Color { color.color }
}

/// Smooth, damped motion used everywhere. No bounce.
extension Animation {
    static let keves = Animation.smooth(duration: 0.32)
}

extension Color {
    /// The Keves green, from the AccentColor in each asset catalog. Widgets and Siri views
    /// draw `Color.accentColor` in the system blue, so shared views use this instead.
    static let keves = Color("AccentColor")
}

// MARK: Grid cells

/// A square with continuous corners that scale with its size, like the app icon.
struct CellShape: InsettableShape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        return RoundedRectangle(cornerRadius: min(r.width, r.height) * 0.28, style: .continuous).path(in: r)
    }

    func inset(by amount: CGFloat) -> CellShape {
        CellShape(inset: inset + amount)
    }
}

enum CellValue: Hashable {
    /// After today, or before the habit existed.
    case empty
    /// A day that does not count: not scheduled, or a paused Shabbat.
    case off
    case progress(Double)
}

/// One day: gray mixed toward the habit's color by its score (see `visualIntensity`),
/// so weak days stay gray and 80% and 90% look clearly different. A complete day glows.
struct DayCell: View {
    var value: CellValue
    var color: Color
    var isToday = false
    var isSelected = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                CellShape()
                    .fill(fill)
                    .shadow(color: isComplete ? color.opacity(colorScheme == .dark ? 0.9 : 0.75) : .clear,
                            radius: isComplete ? max(1.5, side * 0.22) : 0)
                    .widgetAccentable(isAccent)
                if isSelected {
                    CellShape().strokeBorder(Color.primary, lineWidth: 1.75)
                } else if isToday {
                    CellShape().strokeBorder(Color.primary.opacity(0.35), lineWidth: 1)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    /// The gray a day with almost no progress starts from.
    static let base = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 0.19, alpha: 1) : UIColor(white: 0.9, alpha: 1) })

    /// The color for a score: gray mixed toward `color`.
    static func shade(_ color: Color, progress: Double) -> Color {
        base.mix(with: color, by: KevesData.visualIntensity(for: progress))
    }

    private var isComplete: Bool {
        if case .progress(let p) = value, p >= 1 { return true }
        return false
    }

    private var isAccent: Bool {
        if case .progress(let p) = value, p > 0 { return true }
        return false
    }

    private var fill: AnyShapeStyle {
        switch value {
        case .empty: AnyShapeStyle(Color.primary.opacity(0.025))
        case .off: AnyShapeStyle(Color.primary.opacity(0.045))
        case .progress(let p) where p <= 0: AnyShapeStyle(Color.primary.opacity(0.08))
        case .progress(let p) where renderingMode != .fullColor:
            // A tinted Home Screen keeps only how see-through a view is, so the score goes there.
            AnyShapeStyle(color.opacity(0.12 + 0.88 * KevesData.visualIntensity(for: p)))
        case .progress(let p): AnyShapeStyle(Self.shade(color, progress: p))
        }
    }
}

extension KevesData {
    func cell(_ habit: Habit?, on day: Day, today: Day) -> CellValue {
        if day > today { return .empty }
        if let habit {
            if day < habit.created { return .empty }
            return progress(habit, on: day, today: today).map(CellValue.progress) ?? .off
        }
        return dayProgress(day, today: today).map(CellValue.progress) ?? .off
    }
}

/// Weeks as columns and weekdays as rows, newest week on the right.
struct WeeksGrid: View {
    let data: KevesData
    let habit: Habit?
    let today: Day
    let weeks: Int
    var spacing: CGFloat = 3
    var firstWeekday = Calendar.current.firstWeekday
    var selectedDay: Day? = nil
    var onSelectDay: ((Day) -> Void)? = nil

    var body: some View {
        let lastWeek = today.startOfWeek(firstWeekday: firstWeekday)
        let color = habit?.tint ?? .keves
        HStack(spacing: spacing) {
            ForEach(0..<weeks, id: \.self) { w in
                let start = lastWeek.advanced(by: -7 * (weeks - 1 - w))
                VStack(spacing: spacing) {
                    ForEach(0..<7, id: \.self) { d in
                        let day = start.advanced(by: d)
                        let cell = DayCell(value: data.cell(habit, on: day, today: today),
                                           color: color,
                                           isToday: day == today,
                                           isSelected: selectedDay == day)
                            .aspectRatio(1, contentMode: .fit)
                        if let onSelectDay, day <= today {
                            Button { onSelectDay(day) } label: { cell }
                                .buttonStyle(.plain)
                        } else {
                            cell
                        }
                    }
                }
            }
        }
    }
}

/// Weeks as rows, like a calendar month. Newest week at the bottom.
struct CalendarGrid: View {
    let data: KevesData
    let habit: Habit?
    let today: Day
    let weeks: Int
    var spacing: CGFloat = 4
    var firstWeekday = Calendar.current.firstWeekday

    var body: some View {
        let lastWeek = today.startOfWeek(firstWeekday: firstWeekday)
        let color = habit?.tint ?? .keves
        VStack(spacing: spacing) {
            ForEach(0..<weeks, id: \.self) { w in
                let start = lastWeek.advanced(by: -7 * (weeks - 1 - w))
                HStack(spacing: spacing) {
                    ForEach(0..<7, id: \.self) { d in
                        let day = start.advanced(by: d)
                        DayCell(value: data.cell(habit, on: day, today: today), color: color, isToday: day == today)
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
    }
}

/// The last `days` days in one row, today on the right.
struct StripGrid: View {
    let data: KevesData
    let habit: Habit?
    let today: Day
    let days: Int
    var spacing: CGFloat = 3

    var body: some View {
        let color = habit?.tint ?? .keves
        HStack(spacing: spacing) {
            ForEach(0..<days, id: \.self) { i in
                let day = today.advanced(by: i - days + 1)
                DayCell(value: data.cell(habit, on: day, today: today), color: color, isToday: false)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
    }
}

// MARK: Progress

struct ProgressRing: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(progress, 1)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
        }
        .padding(lineWidth / 2)
        .animation(.keves, value: progress)
    }
}

/// The round control at the end of each row. Empty, partly filled, or filled with a check.
struct CheckMark: View {
    var progress: Double
    var color: Color
    /// Shown inside instead of the check while counting, like "2".
    var label: String?
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            if progress >= 1 {
                Circle().fill(color)
                    .widgetAccentable()
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(.white)
                    .transition(.opacity)
            } else {
                Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 2)
                if progress > 0 {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(1.25)
                        .widgetAccentable()
                }
                if let label {
                    Text(label)
                        .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
            }
        }
        .frame(width: size, height: size)
        .animation(.keves, value: progress)
        .accessibilityHidden(true)
    }
}

/// A habit's symbol on a soft tinted square.
struct HabitIcon: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 30

    var body: some View {
        SymbolGlyph(symbol: symbol, size: size * 0.5, weight: .medium)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14), in: .rect(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: Text helpers

extension JewishCalendar.Holiday {
    var name: String {
        switch self {
        case .roshHashana: String(localized: "Rosh Hashana")
        case .yomKippur: String(localized: "Yom Kippur")
        case .sukkot: String(localized: "Sukkot")
        case .sheminiAtzeret: String(localized: "Shemini Atzeret")
        case .simchatTorah: String(localized: "Simchat Torah")
        case .hanukkah(let night): String(localized: "Hanukkah \(night)")
        case .purim: String(localized: "Purim")
        case .pesach: String(localized: "Pesach")
        case .shavuot: String(localized: "Shavuot")
        case .tishaBav: String(localized: "Tisha B’Av")
        }
    }
}

extension KevesData {
    /// The day's name for the Today bubble: the weekday, or with the Jewish calendar on,
    /// "Shabbat" and the holiday instead ("Pesach", "Shabbat · Hanukkah 3").
    func dayName(_ day: Day) -> String {
        let weekday = day.noon().formatted(.dateTime.weekday(.wide)).capitalized(with: .current)
        guard settings.jewishCalendar else { return weekday }
        let holiday = JewishCalendar.holiday(day, diaspora: settings.diaspora)?.name
        if day.isShabbat {
            let shabbat = String(localized: "Shabbat")
            return holiday.map { "\(shabbat) · \($0)" } ?? shabbat
        }
        return holiday ?? weekday
    }
}

enum Format {
    /// "45 min", "1 h", "1 h 30 min".
    static func minutes(_ total: Int) -> String {
        Duration.seconds(total * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func clock(_ minutes: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// "3.5 km", "1 h 15 min", or "3.5" with no unit.
    static func amount(_ value: Double, unit: String) -> String {
        if unit == "h" && value != value.rounded() {
            let total = Int((value * 60).rounded())
            let h = total / 60, m = total % 60
            return h > 0 ? String(localized: "\(h) h \(m) min") : String(localized: "\(m) min")
        }
        let number = value.formatted(.number.precision(.fractionLength(0...2)))
        return unit.isEmpty ? number : "\(number) \(unit)"
    }

    /// "Mon, Wed", "Weekdays" or "Every day".
    static func weekdays(_ days: Set<Int>) -> String {
        if days.count == 7 { return String(localized: "Every day") }
        if days == [2, 3, 4, 5, 6] { return String(localized: "Weekdays") }
        let symbols = Calendar.current.shortWeekdaySymbols
        let first = Calendar.current.firstWeekday
        let ordered = (0..<7).map { (first - 1 + $0) % 7 + 1 }.filter(days.contains)
        return ordered.map { symbols[$0 - 1] }.formatted(.list(type: .and, width: .narrow))
    }

    static func percent(_ value: Double?) -> String {
        guard let value else { return "–" }
        return value.formatted(.percent.precision(.fractionLength(0)))
    }
}

extension KevesData {
    /// A short status under the habit's name, like "6:12", "2 of 3" or "Slipped".
    func detail(_ habit: Habit, on day: Day, today: Day) -> String? {
        if habit.isGroup {
            let kids = children(of: habit.id).filter { isScheduled($0, on: day) }
            let done = kids.filter { isComplete($0, on: day, today: today) }.count
            return String(localized: "\(done) of \(kids.count)")
        }
        switch habit.kind {
        case .check:
            if let due = overdueSince(habit, on: day) {
                return String(localized: "Due \(due.noon().formatted(.dateTime.month(.abbreviated).day()))")
            }
            if leafValue(habit, on: day) == 0.5 { return String(localized: "Partly done") }
            if governing(habit).schedule.mode == .perWeek {
                let count = weekCount(habit, containing: day, firstWeekday: Calendar.current.firstWeekday)
                return String(localized: "\(count) of \(governing(habit).schedule.perWeek) this week")
            }
            return nil
        case .avoid:
            return leafValue(habit, on: day) >= 1 ? String(localized: "Kept") : String(localized: "Slipped")
        case .count:
            let n = Int(entry(habit.id, on: day)?.value ?? 0)
            return String(localized: "\(n) of \(habit.target)")
        case .time:
            if let time = entry(habit.id, on: day)?.time {
                let t = time.formatted(date: .omitted, time: .shortened)
                return isOnTime(habit, time: time, day: day) ? t : String(localized: "\(t), late")
            }
            return String(localized: "By \(Format.clock(habit.deadline))")
        case .amount:
            let value = entry(habit.id, on: day)?.value ?? 0
            let dayText: String? = if habit.goal > 0 {
                String(localized: "\(Format.amount(value, unit: habit.unit)) of \(Format.amount(habit.goal, unit: habit.unit))")
            } else if value > 0 {
                Format.amount(value, unit: habit.unit)
            } else {
                nil
            }
            if habit.weeklyGoal > 0 {
                let wk = weekTotal(habit, containing: day, today: today)
                let wkText = String(localized: "\(Format.amount(wk, unit: habit.unit))/\(Format.amount(habit.weeklyGoal, unit: habit.unit)) wk")
                return [dayText, wkText].compactMap { $0 }.joined(separator: " · ")
            }
            return dayText
        }
    }

    /// The number inside the round control for count and amount habits.
    func checkLabel(_ habit: Habit, on day: Day) -> String? {
        guard !habit.isGroup, habit.kind == .count || habit.kind == .amount else { return nil }
        let value = entry(habit.id, on: day)?.value ?? 0
        return value > 0 ? value.formatted(.number.precision(.fractionLength(0...1))) : nil
    }
}
