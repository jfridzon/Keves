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
            SymbolGlyph(symbol: habit?.symbol ?? "square.grid.2x2.fill", size: 12, weight: .semibold)
                .foregroundStyle(habit?.tint ?? .keves)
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

    private var streak: KevesData.StreakSummary {
        data.streakSummary(for: habit, today: today)
    }

    private var flameColor: Color {
        if streak.extendedToday { return .orange }
        if streak.atRisk { return .yellow }
        return .secondary
    }

    var body: some View {
        switch family {
        case .systemSmall:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    WidgetTitle(habit: habit)
                    if streak.current > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "flame.fill")
                            Text("\(streak.current)")
                                .monospacedDigit()
                        }
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(flameColor)
                        .widgetAccentable()
                    }
                }
                Spacer(minLength: 0)
                CalendarGrid(data: data, habit: habit, today: today, weeks: 5, spacing: 3.5)
            }
        case .systemMedium:
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    WidgetTitle(habit: habit)
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Image(systemName: streak.current > 0 ? "flame.fill" : "flame")
                            .foregroundStyle(flameColor)
                        Text("\(streak.current)d")
                            .monospacedDigit()
                            .foregroundStyle(streak.extendedToday ? flameColor : .primary)
                    }
                    .font(.caption.weight(.bold))
                    .padding(.bottom, 2)
                    Text(Format.percent(monthAverage))
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                    Text("Last 30 days")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 96, alignment: .leading)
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
                Image(systemName: CustomSymbol.sfSymbolName(for: habit?.symbol ?? "checkmark"))
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryInline:
            let tally = inlineTally
            Label("\(tally.done) of \(tally.total)", systemImage: CustomSymbol.sfSymbolName(for: habit?.symbol ?? "checkmark.circle"))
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
                            SymbolGlyph(symbol: row.symbol, size: 12, weight: .regular)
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
                        Image(systemName: CustomSymbol.sfSymbolName(for: target.symbol))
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
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                SymbolGlyph(symbol: attributes.symbol, size: 12, weight: .semibold)
                    .foregroundStyle(attributes.color.color)
                Text(attributes.name)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text("\(state.doneCount)/\(state.steps.count)")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                ProgressRing(progress: state.progress, color: attributes.color.color, lineWidth: 2)
                    .frame(width: 13, height: 13)
            }
            RoutineSteps(attributes: attributes, state: state)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct RoutineSteps: View {
    let attributes: RoutineAttributes
    let state: RoutineAttributes.ContentState

    var body: some View {
        HStack(spacing: 5) {
            ForEach(state.steps) { step in
                Button(intent: ToggleHabitIntent(habitID: step.id)) {
                    HStack(spacing: 4) {
                        SymbolGlyph(symbol: step.done ? "checkmark" : step.symbol, size: 10, weight: .bold)
                            .frame(width: 11, height: 11)
                        Text(step.name)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                    }
                    .foregroundStyle(step.done ? Color.white : Color.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(step.done ? attributes.color.color : Color.primary.opacity(0.08),
                                in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: Ultra-Thin Timer Live Activity

struct TimerLockScreenView: View {
    let attributes: TimerAttributes
    let state: TimerAttributes.ContentState

    private var color: Color { attributes.color.color }

    var body: some View {
        Group {
            if state.isPicking { picking } else { running }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    /// Choosing when it started: how long ago, the clock time that makes, −/+ and Start.
    private var picking: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TimerHabitLabel(attributes: attributes)
                Spacer(minLength: 6)
                Button(intent: CancelTimerStartIntent(habitID: attributes.habitID)) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(0.14), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel")
            }
            HStack(alignment: .center, spacing: 10) {
                TimerPickedTime(state: state, color: color, size: 30)
                Spacer(minLength: 4)
                TimerPickerButtons(attributes: attributes, state: state, side: 44)
            }
        }
    }

    /// Running: the time so far, change its start, stop.
    private var running: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                TimerHabitLabel(attributes: attributes)
                Text(attributes.start(in: state), style: .timer)
                    .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(color)
                    .contentTransition(.numericText())
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Button(intent: ChangeTimerStartIntent(habitID: attributes.habitID)) {
                Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.16), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change Start")
            Button(intent: StopTimerIntent(habitID: attributes.habitID)) {
                Image(systemName: "stop.fill")
                    .font(.body.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(color, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop Timer")
        }
    }
}

/// The habit's symbol and name, small, above a timer.
struct TimerHabitLabel: View {
    let attributes: TimerAttributes

    var body: some View {
        HStack(spacing: 6) {
            SymbolGlyph(symbol: attributes.symbol, size: 13, weight: .semibold)
                .foregroundStyle(attributes.color.color)
            Text(attributes.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
    }
}

/// "20 min ago · since 4:40 PM", or "Now".
struct TimerPickedTime: View {
    let state: TimerAttributes.ContentState
    let color: Color
    let size: CGFloat

    var body: some View {
        let minutes = state.minutesAgo ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text(minutes == 0 ? String(localized: "Now") : String(localized: "\(Format.minutes(minutes)) ago"))
                .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
                .contentTransition(.numericText(value: Double(minutes)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let start = state.pickedStart {
                Text("Since \(start.formatted(date: .omitted, time: .shortened))")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .lineLimit(1)
            }
        }
        .animation(.snappy, value: minutes)
    }
}

/// −5, +5 and Start, as round buttons like the system Timer's.
struct TimerPickerButtons: View {
    let attributes: TimerAttributes
    let state: TimerAttributes.ContentState
    let side: CGFloat

    var body: some View {
        let minutes = state.minutesAgo ?? 0
        HStack(spacing: 8) {
            step(-5, "minus", disabled: minutes == 0)
            step(5, "plus", disabled: minutes >= 720)
            Button(intent: ConfirmTimerStartIntent(habitID: attributes.habitID)) {
                Image(systemName: state.start == nil ? "play.fill" : "checkmark")
                    .font(.system(size: side * 0.38, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: side + 6, height: side + 6)
                    .background(attributes.color.color, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.start == nil ? "Start Timer" : "Save")
        }
    }

    private func step(_ minutes: Int, _ symbol: String, disabled: Bool) -> some View {
        Button(intent: NudgeTimerStartIntent(habitID: attributes.habitID, minutes: minutes)) {
            VStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(.system(size: side * 0.3, weight: .bold))
                Text("5")
                    .font(.system(size: side * 0.24, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white.opacity(disabled ? 0.3 : 1))
            .frame(width: side, height: side)
            .background(.white.opacity(0.16), in: .circle)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(minutes > 0 ? "5 minutes earlier" : "5 minutes later")
    }
}

// MARK: Duolingo-Style Streak Widget

struct StreakWidgetView: View {
    let data: KevesData
    let habit: Habit?
    let today: Day
    let family: WidgetFamily

    private var summary: KevesData.StreakSummary {
        data.streakSummary(for: habit, today: today)
    }

    private var flameColor: Color {
        if summary.extendedToday { return .orange }
        if summary.atRisk { return .yellow }
        return .secondary
    }

    private var statusText: LocalizedStringKey {
        if summary.extendedToday { return "Extended today" }
        if summary.atRisk { return "Keep it alive" }
        return "Start a streak"
    }

    var body: some View {
        switch family {
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                WidgetTitle(habit: habit)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: summary.current > 0 ? "flame.fill" : "flame")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(flameColor)
                        .widgetAccentable()
                    Text("\(summary.current)")
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                Text(statusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(summary.extendedToday ? flameColor : .secondary)
            }
        case .systemMedium:
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    WidgetTitle(habit: habit)
                    Spacer(minLength: 0)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: summary.current > 0 ? "flame.fill" : "flame")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(flameColor)
                            .widgetAccentable()
                        Text("\(summary.current)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    Text(statusText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(summary.extendedToday ? flameColor : .secondary)
                    Text("Best \(summary.best)d")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .frame(width: 118, alignment: .leading)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        ForEach(summary.weekDays, id: \.day) { item in
                            let hit = (item.score ?? 0) >= 1 - 1e-9
                            let isToday = item.day == today
                            VStack(spacing: 5) {
                                Text(item.day.noon().formatted(.dateTime.weekday(.narrow)))
                                    .font(.caption2.weight(isToday ? .bold : .medium))
                                    .foregroundStyle(isToday ? Color.primary : Color.secondary)
                                ZStack {
                                    Circle()
                                        .fill(hit ? flameColor : Color.primary.opacity(item.day <= today ? 0.08 : 0.03))
                                    if hit {
                                        Image(systemName: "flame.fill")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(.white)
                                    } else if isToday {
                                        Circle().strokeBorder(flameColor.opacity(0.6), lineWidth: 1.5)
                                    }
                                }
                                .frame(width: 24, height: 24)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    HStack {
                        Text("Today")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(Format.percent(data.progressLabel(habit, on: today, today: today)))
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                    }
                }
            }
        case .accessoryCircular:
            VStack(spacing: 1) {
                Image(systemName: summary.current > 0 ? "flame.fill" : "flame")
                    .font(.caption)
                Text("\(summary.current)")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
        default:
            EmptyView()
        }
    }
}
