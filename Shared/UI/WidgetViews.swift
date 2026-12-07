import AppIntents
import SwiftUI
import WidgetKit

/// Widget content. Lives in Shared so the app can render the same views for the
/// README gallery and previews.

extension KevesData {
    /// What a widget shows: a group's habits, a single habit, or every top-level habit.
    func items(for habitID: UUID?, on day: Day) -> [Habit] {
        if let habitID, let habit = habit(habitID) {
            return habit.isGroup ? children(of: habit.id).filter { isScheduled($0, on: day) } : [habit]
        }
        return topLevel.filter { isScheduled($0, on: day) }
    }

    func progressLabel(_ habit: Habit?, on day: Day, today: Day) -> Double {
        if let habit { return progress(habit, on: day, today: today) ?? 0 }
        return dayProgress(day, today: today) ?? 0
    }
}

private struct WidgetTitle: View {
    let habit: Habit?
    var trailing: String?

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: habit?.symbol ?? "square.grid.2x2.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(habit?.tint ?? .accentColor)
                .widgetAccentable()
            Text(habit?.name ?? String(localized: "All habits"))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: Progress grid widget

struct GridWidgetView: View {
    let data: KevesData
    let habit: Habit?
    let today: Day
    let family: WidgetFamily

    private var monthAverage: Double? {
        data.average(habit, days: today.advanced(by: -29)...today, today: today)
    }

    var body: some View {
        switch family {
        case .systemSmall:
            VStack(alignment: .leading, spacing: 8) {
                WidgetTitle(habit: habit)
                Spacer(minLength: 0)
                CalendarGrid(data: data, habit: habit, today: today, weeks: 5, spacing: 3.5)
            }
        case .systemMedium:
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    WidgetTitle(habit: habit)
                    Spacer(minLength: 0)
                    Text(Format.percent(monthAverage))
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                    Text("Last 30 days")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 92, alignment: .leading)
                WeeksGrid(data: data, habit: habit, today: today, weeks: 13, spacing: 3)
            }
        case .systemLarge, .systemExtraLarge:
            LargeGridView(data: data, habit: habit, today: today)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 4) {
                Text(habit?.name ?? "Keves")
                    .font(.headline)
                    .lineLimit(1)
                CalendarGrid(data: data, habit: habit, today: today, weeks: 2, spacing: 3)
            }
        case .accessoryCircular:
            Gauge(value: data.progressLabel(habit, on: today, today: today)) {
                Image(systemName: habit?.symbol ?? "checkmark")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryInline:
            let tally = inlineTally
            Label("\(tally.done) of \(tally.total)", systemImage: habit?.symbol ?? "checkmark.circle")
        default:
            EmptyView()
        }
    }

    private var inlineTally: (done: Int, total: Int) {
        if let habit, habit.isGroup {
            let kids = data.items(for: habit.id, on: today)
            return (kids.filter { data.isComplete($0, on: today, today: today) }.count, kids.count)
        }
        if let habit { return (data.isComplete(habit, on: today, today: today) ? 1 : 0, 1) }
        return data.dayTally(today, today: today)
    }
}

/// Large: the overall grid on top, then one row per habit with its last two weeks.
private struct LargeGridView: View {
    let data: KevesData
    let habit: Habit?
    let today: Day

    var body: some View {
        let rows: [Habit] = {
            if let habit, habit.isGroup { return data.children(of: habit.id) }
            if habit != nil { return [] }
            return data.topLevel
        }()
        VStack(alignment: .leading, spacing: 12) {
            WidgetTitle(habit: habit, trailing: Format.percent(data.average(habit, days: today.advanced(by: -29)...today, today: today)))
            if rows.isEmpty {
                CalendarGrid(data: data, habit: habit, today: today, weeks: 8, spacing: 5)
                Spacer(minLength: 0)
            } else {
                WeeksGrid(data: data, habit: habit, today: today, weeks: 22, spacing: 2.5)
                    .padding(.bottom, 2)
                VStack(spacing: 7) {
                    ForEach(rows.prefix(6)) { row in
                        HStack(spacing: 8) {
                            Image(systemName: row.symbol)
                                .font(.caption)
                                .foregroundStyle(row.tint)
                                .frame(width: 16)
                                .widgetAccentable()
                            Text(row.name)
                                .font(.caption)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            StripGrid(data: data, habit: row, today: today, days: 14, spacing: 2.5)
                                .frame(width: 176)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: Today checklist widget

struct TodayWidgetView: View {
    let data: KevesData
    let habit: Habit?
    let today: Day
    let family: WidgetFamily

    private var items: [Habit] { data.items(for: habit?.id, on: today) }

    var body: some View {
        switch family {
        case .systemSmall:
            if let habit, !habit.isGroup {
                SingleHabitButton(data: data, habit: habit, today: today)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    WidgetTitle(habit: habit, trailing: tallyText)
                    Spacer(minLength: 0)
                    ForEach(items.prefix(3)) { item in
                        ItemButton(data: data, habit: item, today: today, style: .compact)
                    }
                }
            }
        case .systemMedium:
            VStack(alignment: .leading, spacing: 0) {
                WidgetTitle(habit: habit, trailing: tallyText)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 9) {
                    ForEach(items.prefix(6)) { item in
                        ItemButton(data: data, habit: item, today: today, style: .grid)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        case .systemLarge, .systemExtraLarge:
            VStack(alignment: .leading, spacing: 10) {
                WidgetTitle(habit: habit, trailing: tallyText)
                ForEach(items.prefix(8)) { item in
                    ItemButton(data: data, habit: item, today: today, style: .full)
                }
                Spacer(minLength: 0)
            }
        case .accessoryRectangular:
            if let next = items.first(where: { !data.isComplete($0, on: today, today: today) }) {
                Button(intent: ToggleHabitIntent(habitID: next.id)) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Next")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                            Text(next.name)
                                .font(.headline)
                                .lineLimit(1)
                            Text(tallyText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "circle")
                            .font(.title2)
                    }
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading) {
                    Text(habit?.name ?? "Keves").font(.headline)
                    Label("All done", systemImage: "checkmark.circle.fill").font(.caption)
                }
            }
        case .accessoryCircular:
            let target = habit ?? items.first
            if let target {
                Button(intent: ToggleHabitIntent(habitID: target.id)) {
                    Gauge(value: data.progress(target, on: today, today: today) ?? 0) {
                        Image(systemName: target.symbol)
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                }
                .buttonStyle(.plain)
            }
        default:
            EmptyView()
        }
    }

    private var tallyText: String {
        let done = items.filter { data.isComplete($0, on: today, today: today) }.count
        return String(localized: "\(done) of \(items.count)")
    }
}

/// A row that marks a habit with one tap.
private struct ItemButton: View {
    enum Style { case compact, grid, full }

    let data: KevesData
    let habit: Habit
    let today: Day
    let style: Style

    var body: some View {
        let progress = data.progress(habit, on: today, today: today) ?? 0
        Button(intent: ToggleHabitIntent(habitID: habit.id)) {
            HStack(spacing: style == .full ? 10 : 7) {
                if style != .compact {
                    HabitIcon(symbol: habit.symbol, color: habit.tint, size: style == .full ? 26 : 22)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(habit.name)
                        .font(style == .full ? .subheadline.weight(.medium) : .footnote.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if style == .full, let detail = data.detail(habit, on: today, today: today) {
                        Text(detail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 2)
                CheckMark(progress: progress, color: habit.tint, label: data.checkLabel(habit, on: today), size: style == .full ? 24 : 21)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Small widget for one habit: a single large button.
private struct SingleHabitButton: View {
    let data: KevesData
    let habit: Habit
    let today: Day

    var body: some View {
        let progress = data.progress(habit, on: today, today: today) ?? 0
        Button(intent: ToggleHabitIntent(habitID: habit.id)) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    HabitIcon(symbol: habit.symbol, color: habit.tint, size: 30)
                    Spacer()
                    CheckMark(progress: progress, color: habit.tint, size: 34)
                }
                Spacer(minLength: 0)
                Text(habit.name)
                    .font(.headline)
                    .lineLimit(2)
                if let detail = data.detail(habit, on: today, today: today) {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: Live Activity

struct RoutineLockScreenView: View {
    let attributes: RoutineAttributes
    let state: RoutineAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                HabitIcon(symbol: attributes.symbol, color: attributes.color.color, size: 26)
                Text(attributes.name)
                    .font(.headline)
                Spacer()
                Text("\(state.doneCount) of \(state.steps.count)")
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                ProgressRing(progress: state.progress, color: attributes.color.color, lineWidth: 3)
                    .frame(width: 20, height: 20)
            }
            RoutineSteps(attributes: attributes, state: state)
        }
        .padding(16)
    }
}

struct RoutineSteps: View {
    let attributes: RoutineAttributes
    let state: RoutineAttributes.ContentState

    var body: some View {
        HStack(spacing: 8) {
            ForEach(state.steps) { step in
                Button(intent: ToggleHabitIntent(habitID: step.id)) {
                    VStack(spacing: 4) {
                        Image(systemName: step.done ? "checkmark" : step.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .frame(height: 18)
                        Text(step.name)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 4)
                    }
                    .foregroundStyle(step.done ? Color.white : Color.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(step.done ? attributes.color.color : Color.primary.opacity(0.08),
                                in: .rect(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
