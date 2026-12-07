import SwiftUI

struct ProgressScreen: View {
    @Environment(HabitStore.self) private var store
    @State private var path: [HabitLink] = []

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
                            OverviewCard(habit: nil)
                        }
                        .buttonStyle(.plain)
                        ForEach(store.data.topLevel) { habit in
                            NavigationLink(value: HabitLink.habit(habit.id)) {
                                HabitSummaryCard(habit: habit)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Progress")
            .navigationDestination(for: HabitLink.self) { link in
                switch link {
                case .all: HabitDetailView(habitID: nil)
                case .habit(let id): HabitDetailView(habitID: id)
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

    var body: some View {
        GeometryReader { proxy in
            let weeks = max(Int((proxy.size.width + spacing) / (cell + spacing)), 4)
            WeeksGrid(data: data, habit: habit, today: today, weeks: weeks, spacing: spacing)
                .frame(width: proxy.size.width, alignment: .trailing)
        }
        .frame(height: 7 * cell + 6 * spacing)
    }
}

private struct OverviewCard: View {
    @Environment(HabitStore.self) private var store
    let habit: Habit?

    var body: some View {
        let today = store.today
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("All habits")
                            .font(.headline)
                        Text("Last 30 days")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Format.percent(store.data.average(nil, days: today.advanced(by: -29)...today, today: today)))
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

    var body: some View {
        let today = store.today
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    HabitIcon(symbol: habit.symbol, color: habit.tint, size: 28)
                    Text(habit.name)
                        .font(.headline)
                    Spacer()
                    Text(Format.percent(store.data.average(habit, days: today.advanced(by: -29)...today, today: today)))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                StripGrid(data: store.data, habit: habit, today: today, days: 21, spacing: 3)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct HabitDetailView: View {
    @Environment(HabitStore.self) private var store
    let habitID: UUID?
    @State private var editing: EditTarget?

    private var habit: Habit? { habitID.flatMap { store.data.habit($0) } }

    var body: some View {
        let today = store.today
        let data = store.data
        ScrollView {
            VStack(spacing: 12) {
                Card {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 0) {
                            stat("This week", data.average(habit, days: today.startOfWeek(firstWeekday: Calendar.current.firstWeekday)...today, today: today))
                            stat("30 days", data.average(habit, days: today.advanced(by: -29)...today, today: today))
                            stat("Year", data.average(habit, days: today.advanced(by: -364)...today, today: today))
                        }
                        FittedWeeksGrid(data: data, habit: habit, today: today, cell: 13)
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
                                        Image(systemName: child.symbol)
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
        .toolbar {
            if let habit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { editing = .existing(habit) }
                }
            }
        }
        .sheet(item: $editing) { HabitEditor(target: $0) }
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
            ForEach([0.0, 0.25, 0.5, 0.75, 1], id: \.self) { p in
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
