import Charts
import SwiftUI

/// A timed habit's shifts a week at a time, Saturday to Friday: a block for each stretch the
/// timer ran, a day per column and the hours down the side, then each day's from–to times,
/// ready to copy into a timesheet. Tapping a day, a block or Edit opens the week to edit.
struct ShiftsCard: View {
    let data: KevesData
    let habit: Habit
    let today: Day

    @Environment(HabitStore.self) private var store
    @State private var weeksBack = 0
    @State private var copied = false
    @State private var editing: Editing?
    @State private var saved = 0

    /// The week opened in the editor, and the day to show first.
    private struct Editing: Identifiable {
        let days: [Day]
        let focus: Day
        var id: Int { focus.ordinal }
    }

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
        let first = today.startOfWeek(firstWeekday: 7).advanced(by: -7 * weeksBack)
        let days = (0..<7).map { first.advanced(by: $0) }
        let last = days[6]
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
                list(rows, days: days)
            }
        }
        .sheet(item: $editing) { editing in
            ShiftsEditor(habit: habit, data: data, days: editing.days, focus: editing.focus) { changes in
                store.change(on: today) { data in
                    for (day, draft) in changes {
                        data.setShifts(habit.id, on: day, to: draft.shifts.map(\.shift), hand: draft.hand)
                    }
                }
                saved += 1
            }
        }
        .sensoryFeedback(.success, trigger: saved)
        .task {
            if LaunchScreen.name == "shiftsedit" {
                try? await Task.sleep(for: .seconds(1))
                let first = today.startOfWeek(firstWeekday: 7)
                edit((0..<7).map { first.advanced(by: $0) }, at: today.advanced(by: -1))
            }
        }
    }

    private func edit(_ days: [Day], at day: Day) {
        editing = Editing(days: days, focus: day)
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
            Button("Earlier", systemImage: "chevron.left") { withAnimation(.keves) { weeksBack += 1 } }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
            Button("Later", systemImage: "chevron.right") { withAnimation(.keves) { weeksBack -= 1 } }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
                .disabled(weeksBack == 0)
        }
        .sensoryFeedback(.selection, trigger: weeksBack)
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
                xStart: .value("Day", block.column.addingTimeInterval(86_400 * 0.12)),
                xEnd: .value("Day", block.column.addingTimeInterval(86_400 * 0.88)),
                yStart: .value("From", -block.from),
                yEnd: .value("To", -block.to)
            )
            .foregroundStyle(habit.tint.gradient)
            .clipShape(.rect(cornerRadius: 5))
            .annotation(position: .overlay) {
                if block.to - block.from >= 70 {
                    Text(ShiftsEditor.length(Double(block.to - block.from)))
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                }
            }
        }
        .chartXScale(domain: first...end)
        .chartYScale(domain: -bottom...(-top))
        .chartXAxis {
            AxisMarks(values: days.map { $0.midnight().addingTimeInterval(43_200) }) { value in
                AxisValueLabel(anchor: .top) {
                    if let date = value.as(Date.self) {
                        VStack(spacing: 0) {
                            Text(date, format: .dateTime.weekday(.abbreviated))
                            Text(date, format: .dateTime.day())
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(size: 10, weight: .medium))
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
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        guard let plot = proxy.plotFrame,
                              let date: Date = proxy.value(atX: location.x - geometry[plot].origin.x) else { return }
                        let day = Day(date, dayStart: 0)
                        if days.contains(day) { edit(days, at: day) }
                    }
            }
        }
        .overlay {
            if blocks.isEmpty {
                Text("Tap a day to add hours.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 250)
    }

    /// The week's days, Saturday first, with their from–to times and totals. A tap edits that day.
    private func list(_ rows: [Row], days: [Day]) -> some View {
        let worked = rows.filter { $0.amount > 0 || !$0.shifts.isEmpty }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("By day")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = text(worked)
                    withAnimation(.keves) { copied = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        withAnimation(.keves) { copied = false }
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
                .disabled(worked.isEmpty)
                .sensoryFeedback(.success, trigger: copied) { _, new in new }
                Button("Edit", systemImage: "pencil") {
                    edit(days, at: worked.last?.day ?? min(today, days[6]))
                }
                .buttonStyle(.glassProminent)
                .controlSize(.small)
                .tint(habit.tint)
            }
            .padding(.bottom, 6)
            ForEach(rows) { row in
                Divider()
                Button { edit(days, at: row.day) } label: { dayRow(row) }
                    .buttonStyle(.plain)
            }
        }
    }

    /// Date with its times under it, the total on the right: each on one line.
    private func dayRow(_ row: Row) -> some View {
        let empty = row.amount == 0 && row.shifts.isEmpty
        let hand = data.handAmount(habit.id, on: row.day)
        return HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.day.noon(), format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(empty ? .secondary : .primary)
                ForEach(row.shifts) { shift in
                    Text(times(shift))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if hand > 0 {
                    Text(row.shifts.isEmpty ? String(localized: "By hand") : String(localized: "+ \(Format.amount(hand, unit: habit.unit)) by hand"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            if empty {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(habit.tint.opacity(0.7))
            } else {
                Text(Format.amount(row.amount, unit: habit.unit))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(habit.tint)
                    .lineLimit(1)
                    .fixedSize()
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, empty ? 6 : 8)
        .contentShape(Rectangle())
    }

    private func times(_ shift: Shift) -> String {
        "\(shift.start.formatted(date: .omitted, time: .shortened)) – \(shift.end.formatted(date: .omitted, time: .shortened))"
    }

    /// The days worked as text, Saturday first, the way a timesheet is filled in.
    private func text(_ rows: [Row]) -> String {
        rows.map { row in
            let day = row.day.noon().formatted(.dateTime.weekday(.abbreviated).month(.defaultDigits).day())
            let spans = row.shifts.isEmpty ? String(localized: "By hand") : row.shifts.map(times).joined(separator: ", ")
            return "\(day): \(spans) (\(Format.amount(row.amount, unit: habit.unit)))"
        }
        .joined(separator: "\n")
    }
}
