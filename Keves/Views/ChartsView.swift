import Charts
import SwiftUI

struct ChartsView: View {
    @Environment(HabitStore.self) private var store
    @State private var range: RangeOption = .month
    @State private var selectedHabitID: UUID?
    @State private var inspectedDate: Date?
    @State private var inspectedWeekday: Int?
    @State private var showsSettings = false
    @State private var copiedAmount = false

    enum RangeOption: Int, CaseIterable, Identifiable {
        case week = 7
        case month = 30
        case quarter = 90
        case year = 365

        var id: Int { rawValue }
        var label: LocalizedStringKey {
            switch self {
            case .week: "7D"
            case .month: "30D"
            case .quarter: "90D"
            case .year: "1Y"
            }
        }
    }

    private var data: KevesData { store.data }
    private var today: Day { store.today }
    private var selectedHabit: Habit? { selectedHabitID.flatMap { data.habit($0) } }
    private var accent: Color { selectedHabit?.tint ?? .accentColor }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if data.active.isEmpty {
                        ContentUnavailableView("Nothing to chart yet", systemImage: "chart.xyaxis.line",
                                               description: Text("Track habits for a few days to see trends and breakdowns."))
                            .padding(.top, 80)
                    } else {
                        controls
                        summaryRow
                        trendCard
                        weekdayCard
                        breakdownCard
                        if let timeHabit = targetTimeHabit {
                            timeCard(for: timeHabit)
                        }
                        if let amountHabit = targetAmountHabit {
                            amountCard(for: amountHabit)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Charts")
            .navigationSubtitle(selectedHabit?.name ?? String(localized: "All habits"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
            }
            .sheet(isPresented: $showsSettings) { SettingsView() }
        }
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 10) {
            Picker("Range", selection: $range) {
                ForEach(RangeOption.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Showing")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Habit", selection: $selectedHabitID) {
                    Text("All habits").tag(UUID?.none)
                    ForEach(data.topLevel) { habit in
                        Label(habit.name, systemImage: CustomSymbol.sfSymbolName(for: habit.symbol))
                            .tag(Optional(habit.id))
                        if habit.isGroup {
                            ForEach(data.children(of: habit.id)) { child in
                                Text("  \(child.name)").tag(Optional(child.id))
                            }
                        }
                    }
                }
                .pickerStyle(.menu)
                .tint(accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 14, style: .continuous))
        }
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
            metricTile("100% days", value: "\(perfectCount)", icon: "checkmark.seal.fill")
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
                        HabitIcon(symbol: selectedHabit.symbol, color: selectedHabit.tint, size: 32)
                    } else {
                        KevesIcon(size: 32, animated: true)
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
                    .foregroundStyle(accent.opacity(isSelected ? KevesData.visualIntensity(for: item.average ?? 0).clampedBarOpacity : 0.22))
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

    // MARK: Habit Breakdown

    private var breakdownCard: some View {
        let groupScope = (selectedHabit?.isGroup == true) ? selectedHabit : nil
        let ranks = data.habitRanks(in: groupScope, days: range.rawValue, today: today)
            .sorted { ($0.average ?? -1) > ($1.average ?? -1) }

        return Card {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(groupScope != nil ? "Inside Group" : "Habits & Weight")
                        .font(.headline)
                    Text("Completion rate and share of score")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach(ranks) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            SymbolGlyph(symbol: item.habit.symbol, size: 13, weight: .medium)
                                .foregroundStyle(item.habit.tint)
                                .frame(width: 18)
                            Text(item.habit.name)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text("\(item.habit.weight)× · \(Format.percent(item.share))")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Text(Format.percent(item.average))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        GeometryReader { proxy in
                            let ratio = min(max(item.average ?? 0, 0), 1)
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.07))
                                Capsule()
                                    .fill(item.habit.tint.opacity(max(0.35, KevesData.visualIntensity(for: ratio))))
                                    .frame(width: proxy.size.width * ratio)
                            }
                        }
                        .frame(height: 8)
                    }
                }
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

private extension Double {
    var clampedBarOpacity: Double {
        max(0.28, self)
    }
}
