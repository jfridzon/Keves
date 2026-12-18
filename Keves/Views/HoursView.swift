import Charts
import SwiftUI

/// Everything about a timed habit in one place: the week from Saturday to Friday, a column
/// per day you tap to pick it, and that day's shifts below to fix in a couple of taps.
/// Changes save as you go; deleting asks first.
struct HoursView: View {
    let habitID: UUID
    /// The day to open on.
    var start: Day?

    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Day?
    @State private var open: Date?
    @State private var deleting: Shift?
    @State private var copied = false
    @State private var choosingStart = false

    private var data: KevesData { store.data }
    private var today: Day { store.today }
    private var habit: Habit? { data.habit(habitID) }
    private var day: Day { selected ?? start ?? today }
    private var week: [Day] {
        let first = day.startOfWeek(firstWeekday: 7)
        return (0..<7).map { first.advanced(by: $0) }
    }

    var body: some View {
        NavigationStack {
            if let habit {
                ScrollView {
                    VStack(spacing: 16) {
                        weekHeader(habit)
                        WeekBlocks(data: data, habit: habit, week: week, selected: day, today: today) { picked in
                            withAnimation(.keves) { selected = picked; open = nil }
                        }
                        .frame(height: 260)
                        dayPanel(habit)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle(habit.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar(habit) }
                .confirmationDialog(deleteTitle, isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                    titleVisibility: .visible, presenting: deleting) { shift in
                    Button("Delete Shift", role: .destructive) { remove(shift) }
                    Button("Cancel", role: .cancel) {}
                }
                .sheet(isPresented: $choosingStart) {
                    TimerStartSheet(habit: habit, current: data.timerStart(habit.id)) { start in
                        store.change { $0.startTimer(habit.id, from: start) }
                    }
                }
                .sensoryFeedback(.selection, trigger: day)
            }
        }
        .tint(Color.keves)
    }

    @ToolbarContentBuilder
    private func toolbar(_ habit: Habit) -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: "xmark") { dismiss() }
        }
        ToolbarItem(placement: .primaryAction) {
            Button(copied ? "Copied" : "Copy Week", systemImage: copied ? "checkmark" : "doc.on.doc") {
                UIPasteboard.general.string = weekText(habit)
                withAnimation(.keves) { copied = true }
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    withAnimation(.keves) { copied = false }
                }
            }
            .sensoryFeedback(.success, trigger: copied) { _, new in new }
        }
    }

    // MARK: Week

    /// ‹ Dec 12 – 18 ›, and the week's total big underneath.
    private func weekHeader(_ habit: Habit) -> some View {
        let total = week.reduce(0) { $0 + (data.entry(habit.id, on: $1)?.value ?? 0) }
        let isThisWeek = week.contains(today)
        return VStack(spacing: 2) {
            HStack {
                Button("Previous Week", systemImage: "chevron.left") { move(-7) }
                    .labelStyle(.iconOnly)
                Spacer()
                Button {
                    withAnimation(.keves) { selected = today; open = nil }
                } label: {
                    Text(isThisWeek ? String(localized: "This week") : range)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .disabled(isThisWeek)
                Spacer()
                Button("Next Week", systemImage: "chevron.right") { move(7) }
                    .labelStyle(.iconOnly)
                    .disabled(isThisWeek)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            Text(Format.amount(total, unit: habit.unit))
                .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
                .animation(.keves, value: total)
        }
        .padding(.top, 4)
    }

    private func move(_ days: Int) {
        withAnimation(.keves) {
            selected = min(day.advanced(by: days), today)
            open = nil
        }
    }

    private var range: String {
        let style = Date.FormatStyle().month(.abbreviated).day()
        return "\(week[0].noon().formatted(style)) – \(week[6].noon().formatted(style))"
    }

    // MARK: Day

    /// The chosen day: its shifts, time by hand, the running timer, and Add.
    private func dayPanel(_ habit: Habit) -> some View {
        let shifts = data.shifts(habit.id, on: day)
        let hand = data.handAmount(habit.id, on: day)
        let total = data.entry(habit.id, on: day)?.value ?? 0
        let running = day == today ? data.timerStart(habit.id) : nil
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(day.noon(), format: .dateTime.weekday(.wide).month(.abbreviated).day())
                    .font(.title3.weight(.semibold))
                Spacer()
                if total > 0 {
                    Text(Format.amount(total, unit: habit.unit))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(shifts) { shift in
                    ShiftRow(shift: shift, habit: habit, isOpen: open == shift.start, dayStart: data.settings.dayStart, day: day,
                             toggle: { withAnimation(.keves) { open = open == shift.start ? nil : shift.start } },
                             change: { replace(shift, with: $0) },
                             delete: { deleting = shift })
                    Divider().padding(.leading, 16)
                }
                if hand > 0 { handRow(habit, hand: hand); Divider().padding(.leading, 16) }
                if let running { runningRow(habit, since: running); Divider().padding(.leading, 16) }
                HStack(spacing: 0) {
                    Button { add(habit) } label: {
                        Label("Add Shift", systemImage: "plus")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    if day == today && running == nil {
                        Divider().frame(height: 28)
                        Button { choosingStart = true } label: {
                            Label("Start Timer", systemImage: "timer")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 50)
                        }
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.keves)
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
            if shifts.isEmpty && hand == 0 && running == nil {
                Text("Nothing logged this day.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
        .animation(.keves, value: shifts)
    }

    private func handRow(_ habit: Habit, hand: Double) -> some View {
        let quarter = habit.timerCountsMinutes ? 15.0 : 0.25
        return HStack(spacing: 12) {
            Image(systemName: "hand.point.up.left.fill")
                .foregroundStyle(habit.tint)
                .frame(width: 22)
            Text("By hand")
            Spacer()
            Text(Format.amount(hand, unit: habit.unit))
                .font(.body.weight(.semibold).monospacedDigit())
                .contentTransition(.numericText())
            Stepper("By hand", value: Binding(get: { hand }, set: { setHand(habit, max($0, 0)) }), in: 0...24, step: quarter)
                .labelsHidden()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 54)
    }

    private func runningRow(_ habit: Habit, since: Date) -> some View {
        HStack(spacing: 12) {
            Circle().fill(habit.tint).frame(width: 8, height: 8)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text("Running")
                    .font(.body.weight(.semibold))
                Text("since \(since.formatted(date: .omitted, time: .shortened))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(since, style: .timer)
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(habit.tint)
            Button("Stop", systemImage: "stop.fill") {
                store.change { $0.stopTimer(habit.id) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .tint(habit.tint)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 60)
    }

    private var deleteTitle: String {
        guard let deleting else { return "" }
        return String(localized: "Delete \(ShiftRow.span(deleting))?")
    }

    // MARK: Changes

    private func shiftsAndHand(_ habit: Habit) -> ([Shift], Double) {
        (data.shifts(habit.id, on: day), data.handAmount(habit.id, on: day))
    }

    private func replace(_ old: Shift, with new: Shift) {
        guard let habit else { return }
        let (shifts, hand) = shiftsAndHand(habit)
        let updated = shifts.map { $0 == old ? new : $0 }
        let day = day
        store.change(on: day) { $0.setShifts(habit.id, on: day, to: updated, hand: hand) }
        if open == old.start { open = new.start }
    }

    private func remove(_ shift: Shift) {
        guard let habit else { return }
        let (shifts, hand) = shiftsAndHand(habit)
        let day = day
        withAnimation(.keves) {
            store.change(on: day) { $0.setShifts(habit.id, on: day, to: shifts.filter { $0 != shift }, hand: hand) }
            open = nil
        }
    }

    private func setHand(_ habit: Habit, _ value: Double) {
        let (shifts, _) = shiftsAndHand(habit)
        let day = day
        store.change(on: day) { $0.setShifts(habit.id, on: day, to: shifts, hand: value) }
    }

    /// A new shift at the times of the latest one, or right after the day's last shift.
    private func add(_ habit: Habit) {
        let (shifts, hand) = shiftsAndHand(habit)
        let dayStart = data.settings.dayStart
        let usual = data.shifts[habit.id.uuidString]?.last.map { (ShiftRow.clock($0.start), ShiftRow.clock($0.end)) } ?? (14 * 60, 17 * 60)
        var from = ShiftRow.date(usual.0, on: day, dayStart: dayStart)
        var to = ShiftRow.after(from, clock: usual.1)
        if let last = shifts.map(\.end).max(), shifts.contains(where: { $0.start < to && from < $0.end }) {
            let length = to.timeIntervalSince(from)
            from = last
            to = last.addingTimeInterval(length)
        }
        let new = Shift(start: from, end: to)
        let day = day
        withAnimation(.keves) {
            store.change(on: day) { $0.setShifts(habit.id, on: day, to: shifts + [new], hand: hand) }
            open = new.start
        }
    }

    /// The week as text, Saturday first, the way a timesheet is filled in.
    private func weekText(_ habit: Habit) -> String {
        week.compactMap { day in
            let amount = data.entry(habit.id, on: day)?.value ?? 0
            let shifts = data.shifts(habit.id, on: day)
            guard amount > 0 || !shifts.isEmpty else { return nil }
            let name = day.noon().formatted(.dateTime.weekday(.abbreviated).month(.defaultDigits).day())
            let spans = shifts.isEmpty ? String(localized: "By hand") : shifts.map(ShiftRow.span).joined(separator: ", ")
            return "\(name): \(spans) (\(Format.amount(amount, unit: habit.unit)))"
        }
        .joined(separator: "\n")
    }
}

// MARK: - A shift

/// "4:45 PM – 6:45 PM   2 h". Tap to open the From and To wheels right there.
private struct ShiftRow: View {
    let shift: Shift
    let habit: Habit
    let isOpen: Bool
    let dayStart: Int
    let day: Day
    let toggle: () -> Void
    let change: (Shift) -> Void
    let delete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(habit.tint)
                        .frame(width: 4, height: 30)
                        .frame(width: 22)
                    Text(Self.span(shift))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(Format.amount(habit.amount(of: shift), unit: habit.unit))
                        .font(.body.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 54)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Delete Shift", systemImage: "trash", role: .destructive, action: delete)
            }
            if isOpen {
                HStack(spacing: 0) {
                    wheel("From", Binding(get: { shift.start }, set: { setStart($0) }))
                    wheel("To", Binding(get: { shift.end }, set: { setEnd($0) }))
                }
                .padding(.horizontal, 8)
                Button("Delete Shift", systemImage: "trash", role: .destructive, action: delete)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                    .padding(.bottom, 14)
            }
        }
    }

    private func wheel(_ title: LocalizedStringKey, _ value: Binding<Date>) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            DatePicker(title, selection: value, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(height: 130)
                .clipped()
        }
        .frame(maxWidth: .infinity)
    }

    /// The end stays put, unless the start now passes it: then the length does.
    private func setStart(_ picked: Date) {
        let start = Self.date(Self.clock(picked), on: day, dayStart: dayStart)
        var end = shift.end
        if end <= start { end = start.addingTimeInterval(shift.end.timeIntervalSince(shift.start)) }
        change(Shift(start: start, end: end))
    }

    private func setEnd(_ picked: Date) {
        change(Shift(start: shift.start, end: Self.after(shift.start, clock: Self.clock(picked))))
    }

    static func span(_ shift: Shift) -> String {
        "\(shift.start.formatted(date: .omitted, time: .shortened)) – \(shift.end.formatted(date: .omitted, time: .shortened))"
    }

    static func clock(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// A clock time on a day, after midnight when it falls before the day starts.
    static func date(_ clock: Int, on day: Day, dayStart: Int) -> Date {
        let base = clock < dayStart ? day.advanced(by: 1) : day
        return Calendar.current.date(byAdding: .minute, value: clock, to: base.midnight()) ?? base.midnight()
    }

    /// The first time the clock reads `clock` after `start`.
    static func after(_ start: Date, clock: Int) -> Date {
        let midnight = Calendar.current.startOfDay(for: start)
        let same = Calendar.current.date(byAdding: .minute, value: clock, to: midnight) ?? start
        return same > start ? same : Calendar.current.date(byAdding: .day, value: 1, to: same) ?? same
    }
}

// MARK: - The week's blocks

/// Seven columns, Saturday to Friday, each shift a block down the hours. The chosen day is
/// solid and the rest faded; under each day, its total. Tap a column to choose it.
struct WeekBlocks: View {
    let data: KevesData
    let habit: Habit
    let week: [Day]
    let selected: Day?
    let today: Day
    var compact = false
    let pick: (Day) -> Void

    private struct Block: Identifiable {
        let id: Date
        let day: Day
        let from: Int
        let to: Int
    }

    var body: some View {
        let blocks = week.flatMap { day in
            data.shifts(habit.id, on: day).map { shift in
                let midnight = day.midnight()
                return Block(id: shift.start, day: day,
                             from: Int(shift.start.timeIntervalSince(midnight) / 60),
                             to: Int(shift.end.timeIntervalSince(midnight) / 60))
            }
        }
        // 1 PM to 1 AM unless a shift falls outside, on the hour.
        let top = min(blocks.map(\.from).min() ?? 780, 780) / 60 * 60
        let bottom = (max(blocks.map(\.to).max() ?? 1500, 1500) + 59) / 60 * 60
        let marks = Array(stride(from: top, through: bottom, by: (bottom - top) > 900 ? 240 : 180))

        VStack(spacing: 6) {
            Chart {
                ForEach(marks, id: \.self) { mark in
                    RuleMark(y: .value("Hour", -mark))
                        .foregroundStyle(Color.primary.opacity(0.08))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                }
                ForEach(blocks) { block in
                    RectangleMark(
                        x: .value("Day", block.day.key),
                        yStart: .value("From", -block.from),
                        yEnd: .value("To", -block.to),
                        width: .ratio(0.62)
                    )
                    .foregroundStyle(habit.tint.opacity(selected == nil || block.day == selected ? 1 : 0.35))
                    .clipShape(.rect(cornerRadius: 6, style: .continuous))
                    .annotation(position: .overlay) {
                        if !compact && block.to - block.from >= 100 {
                            Text(Self.short(Double(block.to - block.from) / 60))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                }
            }
            .chartXScale(domain: week.map(\.key))
            .chartYScale(domain: -bottom...(-top))
            .chartXAxis {
                AxisMarks(values: week.map(\.key)) { value in
                    AxisValueLabel(centered: true) {
                        if let key = value.as(String.self), let day = Day(key: key) { label(day) }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: marks.map { -$0 }) { value in
                    AxisValueLabel {
                        if let minutes = value.as(Int.self) {
                            Text(Self.hour((-minutes) % 1440))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    if let plot = proxy.plotFrame {
                        let frame = geometry[plot]
                        HStack(spacing: 0) {
                            ForEach(week, id: \.ordinal) { day in
                                Rectangle()
                                    .fill(day == selected ? Color.keves.opacity(0.10) : .clear)
                                    .clipShape(.rect(cornerRadius: 10, style: .continuous))
                                    .contentShape(.rect)
                                    .onTapGesture { if day <= today { pick(day) } }
                            }
                        }
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                    }
                }
            }
        }
    }

    /// Under each column: the weekday, the date and the day's total.
    private func label(_ day: Day) -> some View {
        let total = data.entry(habit.id, on: day)?.value ?? 0
        let isSelected = day == selected
        let dayStyle: AnyShapeStyle = isSelected ? AnyShapeStyle(Color.keves) : day > today ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary)
        return VStack(spacing: 1) {
            Text(day.noon(), format: .dateTime.weekday(.abbreviated))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isSelected ? AnyShapeStyle(Color.keves) : AnyShapeStyle(.secondary))
            Text(day.noon(), format: .dateTime.day())
                .font(.system(size: 14, weight: isSelected ? .bold : .medium).monospacedDigit())
                .foregroundStyle(dayStyle)
            if !compact {
                Text(total > 0 ? Self.short(habit.timerCountsMinutes ? total / 60 : total) : "–")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// "2h", "1.5h", "1.75h".
    static func short(_ hours: Double) -> String {
        let quarters = (hours * 4).rounded() / 4
        return quarters.formatted(.number.precision(.fractionLength(0...2))) + "h"
    }

    /// "1 PM", "4 PM", "1 AM".
    static func hour(_ minutes: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        return date.formatted(.dateTime.hour())
    }
}
