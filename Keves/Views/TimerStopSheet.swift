import SwiftUI

/// A running timer to stop, from leaving its place.
struct TimerEnd: Identifiable {
    let habit: Habit
    let at: Date
    var id: UUID { habit.id }
}

/// When a timer should have stopped: the moment you left, give or take the minutes it took
/// to notice. Turn the wheel or take off a few minutes, then Stop.
struct TimerStopSheet: View {
    let habit: Habit
    let start: Date
    let suggested: Date
    let save: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var end: Date

    init(habit: Habit, start: Date, suggested: Date, save: @escaping (Date) -> Void) {
        self.habit = habit
        self.start = start
        self.suggested = suggested
        self.save = save
        _end = State(initialValue: min(max(suggested, start), .now))
    }

    private var minutes: Int { max(Int(end.timeIntervalSince(start) / 60), 0) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text(Format.minutes(minutes))
                        .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                        .animation(.keves, value: minutes)
                    Text("\(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                DatePicker("Stopped at", selection: $end, in: start...Date.now, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .clipped()
                HStack(spacing: 10) {
                    ForEach([1, 5, 10], id: \.self) { m in
                        Button("−\(m) min") { nudge(-m) }
                            .buttonStyle(.glass)
                    }
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .navigationTitle(habit.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Keep Going", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Stop", systemImage: "stop.fill") {
                        save(end)
                        dismiss()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(habit.tint)
                }
            }
            .sensoryFeedback(.selection, trigger: minutes)
        }
        .presentationDetents([.height(420)])
    }

    private func nudge(_ minutes: Int) {
        withAnimation(.keves) {
            end = min(max(end.addingTimeInterval(Double(minutes * 60)), start), .now)
        }
    }
}
