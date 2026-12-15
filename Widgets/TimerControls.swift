import AppIntents
import SwiftUI
import WidgetKit

/// Starts or stops a habit's timer from Control Center, the Lock Screen or the Action button.
struct TimerToggleControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "timer-toggle", provider: TimerControlProvider()) { value in
            ControlWidgetToggle(isOn: value.start != nil, action: ToggleTimerIntent(habit: value.habit)) {
                Label(value.habit?.name ?? String(localized: "Timer"), systemImage: value.habit?.symbol ?? "timer")
            } valueLabel: { isOn in
                if isOn, let start = value.start {
                    Text(start, style: .timer)
                } else {
                    Text("Start")
                }
            }
            .tint(value.tint)
        }
        .displayName("Habit Timer")
        .description("Starts or stops a habit's timer.")
    }
}

/// Opens Keves on the timer's start time, for when it was forgotten.
struct TimerEarlierControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "timer-earlier", provider: TimerControlProvider()) { value in
            ControlWidgetButton(action: OpenTimerIntent(value.habit ?? .noTimer)) {
                Label("Started Earlier", systemImage: "clock.arrow.circlepath")
            }
            .tint(value.tint)
        }
        .displayName("Started Earlier")
        .description("Opens Keves to set when you started. The timer keeps going from there.")
    }
}

struct TimerControlProvider: AppIntentControlValueProvider {
    struct Value {
        var habit: HabitEntity?
        var start: Date?
        var tint: Color
    }

    func previewValue(configuration: TimerControlConfiguration) -> Value {
        Value(habit: configuration.habit, start: nil, tint: .keves)
    }

    func currentValue(configuration: TimerControlConfiguration) async throws -> Value {
        let data = StoreFile.read()
        guard let habit = data.timedHabit(configuration.habit) else {
            return Value(habit: configuration.habit, start: nil, tint: .keves)
        }
        return Value(habit: HabitEntity(habit), start: data.timerStart(habit.id), tint: habit.tint)
    }
}
