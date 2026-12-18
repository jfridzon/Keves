import Charts
import SwiftUI

/// How far back Progress looks.
enum Period: Int, CaseIterable, Identifiable {
    case week = 7
    case month = 30
    case quarter = 90
    case year = 365

    var id: Int { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .week: "Last 7 days"
        case .month: "Last 30 days"
        case .quarter: "Last 90 days"
        case .year: "Last year"
        }
    }

    func days(endingOn today: Day) -> ClosedRange<Day> {
        today.advanced(by: -(rawValue - 1))...today
    }
}

/// Progress and insights in one place. The left bubble picks what to look at
/// (everything, a group or one habit); tapping a habit's card drills into it, and the
/// back button in the corner goes up one level.
struct ProgressScreen: View {
    @Environment(HabitStore.self) private var store
    /// Shared with the filter bubble.
    @Binding var selectedHabitID: UUID?
    /// Goes up by one each time the open tab is tapped: back to the top.
    var toTop = 0
    var onOpenDay: (Day) -> Void = { _ in }
    @AppStorage("period") private var range = Period.month
    @State private var inspectedDate: Date?
    @State private var inspectedWeekday: Int?
    @State private var inspectedDay: Day?
    @State private var showsSettings = false
    @State private var editing: EditTarget?
    @State private var copiedAmount = false
    /// The timed habit whose hours are open.
    @State private var hoursHabit: Habit?

    private var data: KevesData { store.data }
    private var today: Day { store.today }
    private var selectedHabit: Habit? { selectedHabitID.flatMap { data.habit($0) } }
    private var accent: Color { selectedHabit?.tint ?? .accentColor }
    private var days: ClosedRange<Day> { range.days(endingOn: today) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if data.active.isEmpty {
                        ContentUnavailableView("Nothing to show yet", systemImage: "chart.xyaxis.line",
                                               description: Text("Your progress appears here as you mark habits."))
                            .padding(.top, 80)
                    } else {
                        gridCard
                        summaryRow
                        if selectedHabit == nil || selectedHabit?.isGroup == true {
                            habitsCard
                        }
                        trendCard
                        weekdayCard
                        if let timeHabit = targetTimeHabit {
                            timeCard(for: timeHabit)
                        }
                        if let amountHabit = targetAmountHabit {
                            // A timed habit's hours have their own screen, from the button at the top.
                            if !amountHabit.isTimed { amountCard(for: amountHabit) }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .animation(.keves, value: selectedHabitID)
            }
            .contentMargins(.bottom, RootView.barRoom, for: .scrollContent)
            .scrollsToTop(on: toTop)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let selectedHabit {
                        Button(upLabel(from: selectedHabit), systemImage: "chevron.left") { goUp(from: selectedHabit) }
                    } else {
                        Button("Settings", systemImage: "gearshape") { showsSettings = true }
                    }
                }
                ToolbarItem(placement: .principal) {
                    KevesLogoLoop()
                }
                if let selectedHabit {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Edit") { editing = .existing(selectedHabit) }
                    }
                } else if let timed = data.active.first(where: \.isTimed) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { hoursHabit = timed } label: {
                            Image(systemName: timed.symbol)
                                .font(.system(size: 15, weight: .medium))
                                .accessibilityLabel(timed.name)
                        }
                    }
                }
            }
            .sheet(isPresented: $showsSettings) { SettingsView() }
            .sheet(item: $editing) { HabitEditor(target: $0) }
            .sheet(item: $hoursHabit) { HoursView(habitID: $0.id) }
            .onChange(of: selectedHabitID) { _, _ in
                inspectedDay = nil
                inspectedDate = nil
                inspectedWeekday = nil
            }
            .task {
                if LaunchScreen.name == "detail", let group = data.groups.first { selectedHabitID = group.id }
                if LaunchScreen.name == "shifts", let timed = data.active.first(where: \.isTimed) { selectedHabitID = timed.id }
                if LaunchScreen.name == "hours" || LaunchScreen.name == "shift", let timed = data.active.first(where: \.isTimed) { hoursHabit = timed }
            }
        }
    }

    // MARK: Navigation

    private func select(_ habit: Habit?) {
        withAnimation(.keves) { selectedHabitID = habit?.id }
    }

    private func goUp(from habit: Habit) {
        select(habit.parentID.flatMap { data.habit($0) })
    }

    private func upLabel(from habit: Habit) -> String {
        habit.parentID.flatMap { data.habit($0)?.name } ?? String(localized: "All habits")
    }

    // MARK: Controls

    // MARK: Grid

    /// The heat map of every day, with the period's score. Tap a day to see it,
    /// then open it in Today.
    private var gridCard: some View {
        let habit = selectedHabit
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    if let habit {
                        HabitIcon(symbol: habit.symbol, color: habit.tint, size: 34)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit?.name ?? String(localized: "All habits"))
                            .font(.headline)
                            .lineLimit(2)
                        Menu {
                            Picker("Range", selection: $range) {
                                ForEach(Period.allCases) { option in
                                    Text(option.title).tag(option)
                                }
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text(range.title)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2.weight(.semibold))
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .contentShape(.rect)
                        }
                        .sensoryFeedback(.selection, trigger: range)
                    }
                    Spacer()
                    Text(Format.percent(data.average(habit, days: days, today: today)))
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                FittedWeeksGrid(data: data, habit: habit, today: today, cell: 13, selectedDay: inspectedDay) { day in
                    withAnimation(.keves) { inspectedDay = inspectedDay == day ? nil : day }
                }
                if let inspectedDay {
                    dayInspector(for: inspectedDay)
                }
                legend
            }
        }
    }

    private func dayInspector(for day: Day) -> some View {
        let cell = data.cell(selectedHabit, on: day, today: today)
        let status: String = switch cell {
        case .progress(let p): Format.percent(p)
        case .off: String(localized: "Off / Paused")
        case .empty: "–"
        }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(day.noon().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.subheadline.weight(.semibold))
                if data.settings.jewishCalendar && data.settings.showsHebrewDate {
                    Text(JewishCalendar.hebrewDate(day))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(status)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(accent)
            Button("Open") { onOpenDay(day) }
                .buttonStyle(.glass)
                .controlSize(.small)
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))
        .transition(.opacity)
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("Less")
            ForEach([0.3, 0.65, 0.8, 0.9, 1], id: \.self) { p in
                DayCell(value: .progress(p), color: accent)
                    .frame(width: 11, height: 11)
            }
            Text("More")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityHidden(true)
    }

    // MARK: Habits

    /// Each habit (or each one in the selected group) with its last three weeks.
    /// Tap one to look at it alone.
    private var habitsCard: some View {
        let group = selectedHabit?.isGroup == true ? selectedHabit : nil
        let items = group.map { data.children(of: $0.id) } ?? data.topLevel
        return Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(group == nil ? "Habits" : "In this group")
                    .font(.headline)
                    .padding(.bottom, 6)
                ForEach(items) { habit in
                    Button { select(habit) } label: { habitRow(habit) }
                        .buttonStyle(.plain)
                    if habit.id != items.last?.id { Divider() }
                }
            }
        }
    }

    private func habitRow(_ habit: Habit) -> some View {
        let streak = data.currentStreak(for: habit, today: today)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                HabitIcon(symbol: habit.symbol, color: habit.tint, size: 26)
                Text(habit.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if streak >= 2 {
                    Label("\(streak)d", systemImage: "flame.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(habit.tint)
                }
                Text(Format.percent(data.share(of: habit)))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel("Weight \(Format.percent(data.share(of: habit)))")
                Text(Format.percent(data.average(habit, days: days, today: today)))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            StripGrid(data: data, habit: habit, today: today, days: 21, spacing: 3)
        }
        .padding(.vertical, 8)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    // MARK: Summary

    private var summaryRow: some View {
        let avg = data.average(selectedHabit, days: today.advanced(by: -(range.rawValue - 1))...today, today: today)
        let current = data.currentStreak(for: selectedHabit, today: today)
        let best = data.bestStreak(for: selectedHabit, today: today)
        let perfectCount = data.dailySeries(for: selectedHabit, days: range.rawValue, today: today)
            .filter { ($0.score ?? 0) >= 1 - 1e-9 }.count

        return HStack(spacing: 10) {
            metricTile("Average", value: Format.percent(avg), icon: "chart.line.uptrend.xyaxis")
            metricTile("Streak", value: "\(current)d", icon: "flame.fill")
            metricTile("Best", value: "\(best)d", icon: "trophy.fill")
            metricTile("Perfect", value: "\(perfectCount)", icon: "checkmark.seal.fill")
        }
    }

    private func metricTile(_ title: LocalizedStringKey, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .monospacedDigit()
                .minimumScaleFactor(0.75)
                .lineLimit(1)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 16, style: .continuous))
    }

    // MARK: Trend Chart

    private var trendCard: some View {
        let points = data.dailySeries(for: selectedHabit, days: range.rawValue, today: today)
        let inspected = inspectedDate.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }

        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    if let selectedHabit {
                        HabitIcon(symbol: selectedHabit.symbol, color: selectedHabit.tint, size: 30)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Completion Trend")
                            .font(.headline)
                        Text("Daily score & 7-day rolling average")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                if let inspected {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(inspected.day.noon().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                                .font(.caption.weight(.semibold))
                            if data.settings.jewishCalendar && data.settings.showsHebrewDate {
                                Text(JewishCalendar.hebrewDate(inspected.day))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Label(Format.percent(inspected.score), systemImage: "circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                        if let roll = inspected.rolling7 {
                            Text("7d \(Format.percent(roll))")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .rect(cornerRadius: 12, style: .continuous))
                }

                Chart {
                    ForEach(points) { point in
                        if let score = point.score {
                            AreaMark(
                                x: .value("Day", point.date, unit: .day),
                                y: .value("Score", score * 100)
                            )
                            .foregroundStyle(
                                LinearGradient(colors: [accent.opacity(0.28), accent.opacity(0.02)],
                                               startPoint: .top, endPoint: .bottom)
                            )
                            .interpolationMethod(.catmullRom)

                            LineMark(
                                x: .value("Day", point.date, unit: .day),
                                y: .value("Daily", score * 100)
                            )
                            .foregroundStyle(accent.opacity(0.45))
                            .lineStyle(StrokeStyle(lineWidth: 1.5))
                            .interpolationMethod(.catmullRom)
                        }
                        if let rolling = point.rolling7 {
                            LineMark(
                                x: .value("Day", point.date, unit: .day),
                                y: .value("7-Day Avg", rolling * 100),
                                series: .value("Series", "Rolling")
                            )
                            .foregroundStyle(accent)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .interpolationMethod(.catmullRom)
                        }
                    }

                    if let inspected {
                        RuleMark(x: .value("Selected", inspected.date, unit: .day))
                            .foregroundStyle(Color.primary.opacity(0.25))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { val in
                        AxisGridLine()
                        AxisValueLabel {
                            if let n = val.as(Int.self) { Text("\(n)%") }
                        }
                    }
                }
                .chartXSelection(value: $inspectedDate)
                .frame(height: 190)
            }
        }
    }

    // MARK: Weekday Rhythm

    private var weekdayCard: some View {
        let items = data.weekdayBreakdown(for: selectedHabit, days: range.rawValue, today: today)
        let symbols = Calendar.current.shortWeekdaySymbols
        let bestWeekday = items.filter { $0.average != nil }.max { ($0.average ?? 0) < ($1.average ?? 0) }

        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("By Day of Week")
                            .font(.headline)
                        Text("Average score across each weekday")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let w = inspectedWeekday, let match = items.first(where: { $0.weekday == w }) {
                        Text("\(symbols[w - 1]): \(Format.percent(match.average))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                    } else if let best = bestWeekday {
                        Text("Best: \(symbols[best.weekday - 1])")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                    }
                }

                Chart(items) { item in
                    let pct = (item.average ?? 0) * 100
                    let isSelected = inspectedWeekday == nil || inspectedWeekday == item.weekday
                    BarMark(
                        x: .value("Weekday", symbols[item.weekday - 1]),
                        y: .value("Average", pct)
                    )
                    .foregroundStyle(isSelected ? DayCell.shade(accent, progress: item.average ?? 0) : accent.opacity(0.22))
                    .cornerRadius(6)
                    .annotation(position: .top) {
                        if let avg = item.average {
                            Text(Format.percent(avg))
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .chartYScale(domain: 0...105)
                .chartYAxis(.hidden)
                .chartXSelection(value: Binding<String?>(
                    get: { inspectedWeekday.map { symbols[$0 - 1] } },
                    set: { label in
                        if let label, let idx = symbols.firstIndex(of: label) {
                            inspectedWeekday = idx + 1
                        } else {
                            inspectedWeekday = nil
                        }
                    }
                ))
                .frame(height: 160)
            }
        }
    }

    // MARK: Time & Amount Insights

    private var targetTimeHabit: Habit? {
        if let selectedHabit, selectedHabit.kind == .time, !selectedHabit.isGroup { return selectedHabit }
        if selectedHabit == nil { return data.active.first { $0.kind == .time && !$0.isGroup } }
        return nil
    }

    private func timeCard(for habit: Habit) -> some View {
        let points = data.timeSeries(for: habit, days: min(range.rawValue, 60), today: today)
        let deadline = Day.offset(ofClock: habit.deadline, dayStart: data.settings.dayStart)

        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HabitIcon(symbol: habit.symbol, color: habit.tint, size: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(habit.name) Timing")
                            .font(.headline)
                        Text("Goal: by \(Format.clock(habit.deadline))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                if points.isEmpty {
                    Text("No logged times in this period yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Chart {
                        RuleMark(y: .value("Deadline", deadline))
                            .foregroundStyle(habit.tint.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))

                        ForEach(points) { pt in
                            PointMark(
                                x: .value("Day", pt.date, unit: .day),
                                y: .value("Minutes", pt.loggedMinutes)
                            )
                            .foregroundStyle(pt.onTime ? habit.tint : .orange)
                            .symbolSize(36)
                        }
                    }
                    .chartYAxis {
                        AxisMarks { val in
                            AxisGridLine()
                            AxisValueLabel {
                                if let offset = val.as(Int.self) {
                                    let clock = (offset + data.settings.dayStart) % 1440
                                    Text(Format.clock(clock))
                                }
                            }
                        }
                    }
                    .frame(height: 150)
                }
            }
        }
    }

    private var targetAmountHabit: Habit? {
        if let selectedHabit, selectedHabit.kind == .amount, !selectedHabit.isGroup { return selectedHabit }
        if selectedHabit == nil { return data.active.first { $0.kind == .amount && !$0.isGroup } }
        return nil
    }

    private func amountCard(for habit: Habit) -> some View {
        let weeks = data.weeklyAmounts(for: habit, weeks: 8, today: today)
        let total = weeks.reduce(0) { $0 + $1.total }
        let last14 = (0..<14).reduce(0.0) { sum, offset in
            sum + (data.entry(habit.id, on: today.advanced(by: -offset))?.value ?? 0)
        }
        let target14 = habit.weeklyGoal > 0 ? habit.weeklyGoal * 2 : 0
        let copyText = target14 > 0
            ? "\(Format.amount(last14, unit: habit.unit)) / \(Format.amount(target14, unit: habit.unit))"
            : Format.amount(last14, unit: habit.unit)

        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HabitIcon(symbol: habit.symbol, color: habit.tint, size: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(habit.name) Weekly")
                            .font(.headline)
                        Text("Last 8 weeks: \(Format.amount(total, unit: habit.unit))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Last 14 days")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(copyText)
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
                    Spacer()
                    Button(copiedAmount ? "Copied" : "Copy", systemImage: copiedAmount ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = copyText
                        withAnimation(.keves) { copiedAmount = true }
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            withAnimation(.keves) { copiedAmount = false }
                        }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))

                Chart(weeks) { pt in
                    BarMark(
                        x: .value("Week", pt.date, unit: .weekOfYear),
                        y: .value("Total", pt.total)
                    )
                    .foregroundStyle(habit.tint.gradient)
                    .cornerRadius(6)
                }
                .frame(height: 145)
            }
        }
    }
}

/// A rounded card on the grouped background, used across Progress.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
    }
}

/// Fits as many whole weeks as the width allows, with cells around `cell` points.
struct FittedWeeksGrid: View {
    let data: KevesData
    let habit: Habit?
    let today: Day
    var cell: CGFloat = 13
    var spacing: CGFloat = 3
    var selectedDay: Day? = nil
    var onSelectDay: ((Day) -> Void)? = nil

    var body: some View {
        GeometryReader { proxy in
            let weeks = max(Int((proxy.size.width + spacing) / (cell + spacing)), 4)
            WeeksGrid(data: data, habit: habit, today: today, weeks: weeks, spacing: spacing,
                      selectedDay: selectedDay, onSelectDay: onSelectDay)
                .frame(width: proxy.size.width, alignment: .trailing)
        }
        .frame(height: 7 * cell + 6 * spacing)
    }
}

