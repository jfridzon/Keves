import Charts
import SwiftUI

/// A timed habit's shifts over two weeks: a block for each stretch the timer ran, a day per
/// column and the hours down the side, then each day's from–to times, ready to copy into a
/// timesheet day by day.
struct ShiftsCard: View {
    let data: KevesData
    let habit: Habit
    let today: Day

    @State private var periodsBack = 0
    @State private var copied = false

    private let length = 14

    /// One shift placed on the chart: minutes after its day's midnight, past 24:00 after midnight.
    private struct Block: Identifiable {
        let id: Date
        let column: Date
        let from: Int
        let to: Int
    }

    private struct Row: Identifiable {
        let day: Day
        let shifts: [Shift]
        let amount: Double
        var id: Int { day.ordinal }
    }

    var body: some View {
        let last = today.advanced(by: -periodsBack * length)
        let days = (0..<length).map { last.advanced(by: $0 - (length - 1)) }
        let rows = days.map { Row(day: $0, shifts: data.shifts(habit.id, on: $0),
                                  amount: data.entry(habit.id, on: $0)?.value ?? 0) }
        let blocks = rows.flatMap { row in
            row.shifts.map { shift in
                let midnight = row.day.midnight()
                return Block(id: shift.start, column: midnight,
                             from: Int(shift.start.timeIntervalSince(midnight) / 60),
                             to: Int(shift.end.timeIntervalSince(midnight) / 60))
            }
        }
        let total = rows.reduce(0) { $0 + $1.amount }
        // 12:30 PM to 12:30 AM unless a shift falls outside, on the half hour.
        let top = min(blocks.map(\.from).min() ?? 750, 750) / 30 * 30
        let bottom = (max(blocks.map(\.to).max() ?? 1470, 1470) + 29) / 30 * 30

        return Card {
            VStack(alignment: .leading, spacing: 12) {
                header(first: days[0], last: last, total: total)
                chart(blocks, days: days, top: top, bottom: bottom)
                list(rows.filter { $0.amount > 0 || !$0.shifts.isEmpty }.reversed())
            }
        }
    }

    private func header(first: Day, last: Day, total: Double) -> some View {
        HStack(spacing: 10) {
            HabitIcon(symbol: habit.symbol, color: habit.tint, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(habit.name)
                    .font(.headline)
                Text("\(range(first, last)) · \(Format.amount(total, unit: habit.unit))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 4)
            Button("Earlier", systemImage: "chevron.left") { withAnimation(.keves) { periodsBack += 1 } }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
            Button("Later", systemImage: "chevron.right") { withAnimation(.keves) { periodsBack -= 1 } }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
                .disabled(periodsBack == 0)
        }
        .sensoryFeedback(.selection, trigger: periodsBack)
    }

    private func range(_ first: Day, _ last: Day) -> String {
        let style = Date.FormatStyle().month(.abbreviated).day()
        return "\(first.noon().formatted(style)) – \(last.noon().formatted(style))"
    }

    /// Days across, hours down (earlier on top), a block in the habit's color for each shift.
    private func chart(_ blocks: [Block], days: [Day], top: Int, bottom: Int) -> some View {
        let first = days[0].midnight()
        let end = days[days.count - 1].midnight().addingTimeInterval(86_400)
        return Chart(blocks) { block in
            RectangleMark(
                xStart: .value("Day", block.column.addingTimeInterval(86_400 * 0.14)),
                xEnd: .value("Day", block.column.addingTimeInterval(86_400 * 0.86)),
                yStart: .value("From", -block.from),
                yEnd: .value("To", -block.to)
            )
            .foregroundStyle(habit.tint.gradient)
            .clipShape(.rect(cornerRadius: 3))
        }
        .chartXScale(domain: first...end)
        .chartYScale(domain: -bottom...(-top))
        .chartXAxis {
            AxisMarks(values: days.map { $0.midnight().addingTimeInterval(43_200) }) { value in
                AxisValueLabel(anchor: .top) {
                    if let date = value.as(Date.self) {
                        VStack(spacing: 0) {
                            Text(date, format: .dateTime.weekday(.narrow))
                            Text(date, format: .dateTime.day())
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(size: 9, weight: .medium))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: Array(stride(from: -bottom, through: -top, by: 120))) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let minutes = value.as(Int.self) {
                        Text(Format.clock(((-minutes) % 1440 + 1440) % 1440))
                            .font(.system(size: 9))
                    }
                }
            }
        }
        .overlay {
            if blocks.isEmpty {
                Text("Timed shifts show up here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 230)
    }

    /// Each day worked, newest first, with its from–to times and its total.
    private func list(_ rows: [Row]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("By day")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = text(rows)
                    withAnimation(.keves) { copied = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        withAnimation(.keves) { copied = false }
                    }
                }
                .buttonStyle(.glass)
                .controlSize(.small)
                .disabled(rows.isEmpty)
                .sensoryFeedback(.success, trigger: copied) { _, new in new }
            }
            .padding(.bottom, 6)
            ForEach(rows) { row in
                Divider()
                // Date with its times under it, the total on the right: each on one line.
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.day.noon(), format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                            .font(.subheadline.weight(.medium))
                        if row.shifts.isEmpty {
                            Text("By hand")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(row.shifts) { shift in
                            Text(times(shift))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(Format.amount(row.amount, unit: habit.unit))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(habit.tint)
                        .lineLimit(1)
                        .fixedSize()
                }
                .padding(.vertical, 8)
            }
        }
    }

    private func times(_ shift: Shift) -> String {
        "\(shift.start.formatted(date: .omitted, time: .shortened)) – \(shift.end.formatted(date: .omitted, time: .shortened))"
    }

    /// The same list as text, oldest first, the way a timesheet is filled in.
    private func text(_ rows: [Row]) -> String {
        rows.reversed().map { row in
            let day = row.day.noon().formatted(.dateTime.weekday(.abbreviated).month(.defaultDigits).day())
            let spans = row.shifts.isEmpty ? String(localized: "By hand") : row.shifts.map(times).joined(separator: ", ")
            return "\(day): \(spans) (\(Format.amount(row.amount, unit: habit.unit)))"
        }
        .joined(separator: "\n")
    }
}
