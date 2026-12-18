import SwiftUI

/// A timed habit's week at a glance in Insights. A tap opens the hours to edit.
struct ShiftsCard: View {
    let data: KevesData
    let habit: Habit
    let today: Day
    let open: () -> Void

    var body: some View {
        let first = today.startOfWeek(firstWeekday: 7)
        let week = (0..<7).map { first.advanced(by: $0) }
        let total = week.reduce(0) { $0 + (data.entry(habit.id, on: $1)?.value ?? 0) }
        Button(action: open) {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        HabitIcon(symbol: habit.symbol, color: habit.tint, size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(habit.name)
                                .font(.headline)
                            Text("This week")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Format.amount(total, unit: habit.unit))
                            .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    WeekBlocks(data: data, habit: habit, week: week, selected: nil, today: today, compact: true) { _ in open() }
                        .frame(height: 140)
                        .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
