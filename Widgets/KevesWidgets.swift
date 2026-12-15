import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct KevesWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        GridWidget()
        HabitControl()
        TimerToggleControl()
        RoutineLiveActivity()
        TimerLiveActivity()
    }
}

// MARK: Timeline

struct HabitEntry: TimelineEntry {
    let date: Date
    let data: KevesData
    let habitID: UUID?

    var today: Day { Day(date, dayStart: data.settings.dayStart) }
    var habit: Habit? { habitID.flatMap { data.habit($0) } }
}

struct HabitProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HabitEntry {
        HabitEntry(date: .now, data: DemoData.make(), habitID: nil)
    }

    func snapshot(for configuration: HabitWidgetConfiguration, in context: Context) async -> HabitEntry {
        let data = StoreFile.read()
        // The widget gallery shows sample data until you add habits.
        if context.isPreview && data.habits.isEmpty {
            return HabitEntry(date: .now, data: DemoData.make(), habitID: nil)
        }
        return HabitEntry(date: .now, data: data, habitID: configuration.habit?.id)
    }

    func timeline(for configuration: HabitWidgetConfiguration, in context: Context) async -> Timeline<HabitEntry> {
        let data = StoreFile.read()
        let entry = HabitEntry(date: .now, data: data, habitID: configuration.habit?.id)
        // Taps reload the widget right away; otherwise it only needs to change when a new day starts.
        let next = entry.today.advanced(by: 1).start(dayStart: data.settings.dayStart)
        return Timeline(entries: [entry], policy: .after(next))
    }
}

private struct EmptyWidgetView: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "plus.circle")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Add a habit in Keves")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

private extension View {
    func kevesBackground() -> some View {
        containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
    }
}

// MARK: Widgets

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "today", intent: HabitWidgetConfiguration.self, provider: HabitProvider()) { entry in
            TodayEntryView(entry: entry)
        }
        .configurationDisplayName("Today")
        .description("Mark habits without opening the app.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

private struct TodayEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HabitEntry

    var body: some View {
        Group {
            if entry.data.active.isEmpty {
                EmptyWidgetView()
            } else {
                TodayWidgetView(data: entry.data, habit: entry.habit, today: entry.today, family: family)
            }
        }
        .kevesBackground()
    }
}

struct GridWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "grid", intent: HabitWidgetConfiguration.self, provider: HabitProvider()) { entry in
            GridEntryView(entry: entry)
        }
        .configurationDisplayName("Progress")
        .description("Recent days at a glance. Stronger color means more done.")
        .supportedFamilies([.systemSmall, .systemMedium,
                            .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

private struct GridEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HabitEntry

    var body: some View {
        Group {
            if entry.data.active.isEmpty {
                EmptyWidgetView()
            } else {
                GridWidgetView(data: entry.data, habit: entry.habit, today: entry.today, family: family)
            }
        }
        .kevesBackground()
    }
}

struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerAttributes.self) { context in
            TimerLockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            let color = context.attributes.color.color
            let start = context.attributes.start(in: context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        SymbolGlyph(symbol: context.attributes.symbol, size: 14, weight: .semibold)
                        Text(context.attributes.name)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(color)
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(start, style: .timer)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(color)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // Time already spent before it was started, then stop.
                    HStack(spacing: 8) {
                        ForEach([5, 15], id: \.self) { minutes in
                            Button(intent: AddTimerMinutesIntent(habitID: context.attributes.habitID, minutes: minutes)) {
                                Text("+\(minutes) min")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.bordered)
                            .tint(color)
                        }
                        Button(intent: StopTimerIntent(habitID: context.attributes.habitID)) {
                            Label("Stop", systemImage: "stop.fill")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(color)
                    }
                }
            } compactLeading: {
                SymbolGlyph(symbol: context.attributes.symbol, size: 13, weight: .semibold)
                    .foregroundStyle(color)
            } compactTrailing: {
                // Sized to its digits; `Text(_:style: .timer)` takes the whole width of the island.
                Text(.currentDate, format: .timer(countingUpIn: start..<Date.distantFuture))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(color)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer")
                    .foregroundStyle(color)
            }
            .keylineTint(color)
        }
    }
}

// MARK: Control

struct HabitControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "habit-control", provider: ControlProvider()) { value in
            ControlWidgetToggle(isOn: value.isOn, action: SetHabitDoneIntent(habit: value.habit)) {
                Label(value.habit?.name ?? String(localized: "Choose a habit"),
                      systemImage: value.habit?.symbol ?? "checkmark.circle")
            } valueLabel: { isOn in
                Text(isOn ? "Done" : "Not done")
            }
            .tint(value.tint)
        }
        .displayName("Log a Habit")
        .description("Mark one habit from Control Center or the Lock Screen.")
    }
}

struct ControlProvider: AppIntentControlValueProvider {
    struct Value {
        var habit: HabitEntity?
        var isOn: Bool
        var tint: Color
    }

    func previewValue(configuration: HabitControlConfiguration) -> Value {
        Value(habit: configuration.habit, isOn: false, tint: .keves)
    }

    func currentValue(configuration: HabitControlConfiguration) async throws -> Value {
        let data = StoreFile.read()
        guard let entity = configuration.habit, let habit = data.habit(entity.id) else {
            return Value(habit: configuration.habit, isOn: false, tint: .keves)
        }
        let today = Day(.now, dayStart: data.settings.dayStart)
        return Value(habit: entity, isOn: data.isComplete(habit, on: today, today: today), tint: habit.tint)
    }
}

// MARK: Live Activity

struct RoutineLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RoutineAttributes.self) { context in
            RoutineLockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            let color = context.attributes.color.color
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        SymbolGlyph(symbol: context.attributes.symbol, size: 13, weight: .semibold)
                        Text(context.attributes.name)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(color)
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(context.state.doneCount)/\(context.state.steps.count)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RoutineSteps(attributes: context.attributes, state: context.state)
                        .padding(.top, 2)
                }
            } compactLeading: {
                SymbolGlyph(symbol: context.attributes.symbol, size: 13, weight: .semibold)
                    .foregroundStyle(color)
            } compactTrailing: {
                ProgressRing(progress: context.state.progress, color: color, lineWidth: 2.5)
                    .frame(width: 16, height: 16)
            } minimal: {
                ProgressRing(progress: context.state.progress, color: color, lineWidth: 2.5)
                    .frame(width: 16, height: 16)
            }
            .keylineTint(color)
        }
    }
}
