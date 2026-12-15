import SwiftUI

/// When a timer started, for time already spent before it was turned on:
/// a few quick "minutes ago" choices, or an exact time.
struct TimerStartSheet: View {
    let habit: Habit
    /// The running timer's start, or nil to start a new one.
    let current: Date?
    let save: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var start = Date.now

    private let quick = [5, 10, 15, 20, 30, 45, 60, 90]

    var body: some View {
        NavigationStack {
            Form {
                Section("How long ago did you start?") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(quick, id: \.self) { minutes in
                            chip(minutes)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    DatePicker("Started At", selection: $start,
                               in: Date.now.addingTimeInterval(-12 * 3600)...Date.now,
                               displayedComponents: .hourAndMinute)
                } footer: {
                    Text("\(Format.elapsed(from: start)) so far")
                }
            }
            .navigationTitle(habit.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(current == nil ? "Start" : "Save") {
                        save(min(start, .now))
                        dismiss()
                    }
                    .tint(habit.tint)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { start = current ?? .now.addingTimeInterval(-15 * 60) }
    }

    private func chip(_ minutes: Int) -> some View {
        let selected = abs(Date.now.timeIntervalSince(start) - Double(minutes) * 60) < 30
        return Button {
            withAnimation(.keves) { start = .now.addingTimeInterval(-Double(minutes) * 60) }
        } label: {
            Text(Format.minutes(minutes))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(selected ? .white : habit.tint)
                .background(selected ? habit.tint : habit.tint.opacity(0.14), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

extension Format {
    /// "13 min", "1 h 5 min": time since `start`.
    static func elapsed(from start: Date, now: Date = .now) -> String {
        minutes(Int(max(now.timeIntervalSince(start), 0) / 60))
    }

    /// "45 min", "1 h", "1 h 30 min".
    static func minutes(_ total: Int) -> String {
        Duration.seconds(total * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}
