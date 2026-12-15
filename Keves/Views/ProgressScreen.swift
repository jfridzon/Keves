import SwiftUI

/// How far back Progress and Insights look.
enum Period: Int, CaseIterable, Identifiable {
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

/// The order of the cards in Progress.
enum ProgressSort: String, CaseIterable, Identifiable {
    case manual, best, worst, streak

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .manual: "My order"
        case .best: "Best first"
        case .worst: "Needs work first"
        case .streak: "Longest streak"
        }
    }

    var symbol: String {
        switch self {
        case .manual: "line.3.horizontal"
        case .best: "arrow.down.right"
        case .worst: "arrow.up.right"
        case .streak: "flame"
        }
    }
}

struct ProgressScreen: View {
    @Environment(HabitStore.self) private var store
    @State private var path: [HabitLink] = []
    @State private var showsSettings = false
    var period: Period = .month
    var sort: ProgressSort = .manual
    var groupsOnly = false
    var onOpenDay: (Day) -> Void = { _ in }

    private var visibleTopLevel: [Habit] {
        let data = store.data
        let today = store.today
        let list = groupsOnly ? data.groups : data.topLevel
        switch sort {
        case .manual:
            return list
        case .best, .worst:
            let days = period.days(endingOn: today)
            let score = Dictionary(uniqueKeysWithValues: list.map { ($0.id, data.average($0, days: days, today: today)) })
            // Habits with nothing to score yet go last either way.
            return list.sorted { a, b in
                switch (score[a.id] ?? nil, score[b.id] ?? nil) {
                case let (x?, y?): sort == .best ? x > y : x < y
                case (.some, nil): true
                default: false
                }
            }
        case .streak:
            let streak = Dictionary(uniqueKeysWithValues: list.map { ($0.id, data.currentStreak(for: $0, today: today)) })
            return list.sorted { (streak[$0.id] ?? 0) > (streak[$1.id] ?? 0) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 12) {
                    if store.data.active.isEmpty {
                        ContentUnavailableView("Nothing to show yet", systemImage: "square.grid.3x3",
                                               description: Text("Your progress appears here as you mark habits."))
                            .padding(.top, 80)
                    } else {
                        NavigationLink(value: HabitLink.all) {
                            OverviewCard(period: period)
                        }
                        .buttonStyle(.plain)
                        ForEach(visibleTopLevel) { habit in
                            NavigationLink(value: HabitLink.habit(habit.id)) {
                                HabitSummaryCard(habit: habit, period: period)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .animation(.keves, value: visibleTopLevel.map(\.id))
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
                ToolbarItem(placement: .principal) {
                    KevesLogoLoop()
                }
            }
            .sheet(isPresented: $showsSettings) { SettingsView() }
            .navigationDestination(for: HabitLink.self) { link in
                switch link {
                case .all: HabitDetailView(habitID: nil, onOpenDay: onOpenDay)
                case .habit(let id): HabitDetailView(habitID: id, onOpenDay: onOpenDay)
                }
            }
            .task {
                if LaunchScreen.name == "detail", let group = store.data.groups.first { path = [.habit(group.id)] }
            }
        }
    }
}

enum HabitLink: Hashable {
    case all
    case habit(UUID)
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

private struct OverviewCard: View {
    @Environment(HabitStore.self) private var store
    let period: Period

    var body: some View {
        let today = store.today
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("All habits")
                            .font(.headline)
                        Text(period.title)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Format.percent(store.data.average(nil, days: period.days(endingOn: today), today: today)))
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                }
                FittedWeeksGrid(data: store.data, habit: nil, today: today, cell: 14)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct HabitSummaryCard: View {
    @Environment(HabitStore.self) private var store
    let habit: Habit
    let period: Period

    var body: some View {
        let today = store.today
        let streak = store.data.currentStreak(for: habit, today: today)
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    HabitIcon(symbol: habit.symbol, color: habit.tint, size: 28)
                    Text(habit.name)
                        .font(.headline)
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if streak >= 2 {
                            Label("\(streak)d", systemImage: "flame.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(habit.tint)
                        }
                        if habit.weight > 1 {
                            Text("\(habit.weight)×")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(habit.tint)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(habit.tint.opacity(0.14), in: .capsule)
                        }
                        Text(Format.percent(store.data.average(habit, days: period.days(endingOn: today), today: today)))
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                StripGrid(data: store.data, habit: habit, today: today, days: 21, spacing: 3)
                if habit.weeklyGoal > 0 {
                    let wk = store.data.weekTotal(habit, containing: today, today: today)
                    let ratio = min(max(wk / habit.weeklyGoal, 0), 1)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("This week")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Format.amount(wk, unit: habit.unit)) / \(Format.amount(habit.weeklyGoal, unit: habit.unit))")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(ratio >= 1 ? habit.tint : .secondary)
                        }
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.08))
                                Capsule()
                                    .fill(habit.tint)
                                    .frame(width: proxy.size.width * ratio)
                            }
                        }
                        .frame(height: 6)
                    }
                    .padding(.top, 2)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct HabitDetailView: View {
    @Environment(HabitStore.self) private var store
    let habitID: UUID?
    var onOpenDay: (Day) -> Void = { _ in }
    @State private var editing: EditTarget?
    @State private var selectedDay: Day?

    private var habit: Habit? { habitID.flatMap { store.data.habit($0) } }

    var body: some View {
        let today = store.today
        let data = store.data
        let streak = data.currentStreak(for: habit, today: today)
        let best = data.bestStreak(for: habit, today: today)
        ScrollView {
            VStack(spacing: 12) {
                Card {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 0) {
                            stat("This week", data.average(habit, days: today.startOfWeek(firstWeekday: Calendar.current.firstWeekday)...today, today: today))
                            stat("30 days", data.average(habit, days: today.advanced(by: -29)...today, today: today))
                            stat("Year", data.average(habit, days: today.advanced(by: -364)...today, today: today))
                        }
                        HStack(spacing: 10) {
                            Label("\(streak)d streak", systemImage: "flame.fill")
                                .foregroundStyle(streak > 0 ? (habit?.tint ?? .accentColor) : .secondary)
                            Text("·").foregroundStyle(.tertiary)
                            Text("Best \(best)d")
                                .foregroundStyle(.secondary)
                            if let habit {
                                Text("·").foregroundStyle(.tertiary)
                                Text("Day share \(Format.percent(data.share(of: habit)))")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption.weight(.medium))
                        FittedWeeksGrid(data: data, habit: habit, today: today, cell: 13,
                                        selectedDay: selectedDay) { day in
                            withAnimation(.keves) {
                                selectedDay = (selectedDay == day) ? nil : day
                            }
                        }
                        if let inspected = selectedDay {
                            dayInspector(for: inspected, data: data, today: today)
                        }
                        legend
                    }
                }
                if let habit, habit.isGroup {
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("In this group")
                                .font(.headline)
                            ForEach(data.children(of: habit.id)) { child in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        SymbolGlyph(symbol: child.symbol, size: 14, weight: .medium)
                                            .foregroundStyle(habit.tint)
                                            .frame(width: 20)
                                        Text(child.name)
                                        Spacer()
                                        Text("Weight \(Format.percent(data.share(of: child)))")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                        Text(Format.percent(data.average(child, days: today.advanced(by: -29)...today, today: today)))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                    .font(.subheadline)
                                    StripGrid(data: data, habit: child, today: today, days: 21, spacing: 3)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(habit?.name ?? String(localized: "All habits"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let habit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { editing = .existing(habit) }
                }
            }
        }
        .sheet(item: $editing) { HabitEditor(target: $0) }
    }

    private func dayInspector(for day: Day, data: KevesData, today: Day) -> some View {
        let cell = data.cell(habit, on: day, today: today)
        let statusText: String = switch cell {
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
            Text(statusText)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(habit?.tint ?? .accentColor)
            Button("Open") {
                onOpenDay(day)
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))
        .transition(.opacity)
    }

    private func stat(_ title: LocalizedStringKey, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Format.percent(value))
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .monospacedDigit()
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("Less")
            ForEach([0.3, 0.65, 0.8, 0.9, 1], id: \.self) { p in
                DayCell(value: .progress(p), color: habit?.tint ?? .accentColor)
                    .frame(width: 11, height: 11)
            }
            Text("More")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityHidden(true)
    }
}
