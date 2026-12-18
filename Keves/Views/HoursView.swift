import Charts
import SwiftUI

/// Everything about a timed habit in one place: the week from Saturday to Friday, a column
/// per day you tap to pick it, and that day's shifts below. A shift opens in its own sheet to
/// change; every change can be undone from the bar at the bottom.
struct HoursView: View {
    let habitID: UUID
    /// The day to open on.
    var start: Day?

    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Day?
    @State private var editing: ShiftDraft?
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
                    VStack(spacing: 24) {
                        weekHeader(habit)
                        WeekBlocks(data: data, habit: habit, week: week, selected: day, today: today) { picked in
                            withAnimation(.keves) { selected = picked }
                        }
                        .frame(height: 280)
                        dayPanel(habit)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 90)
                }
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle(habit.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar(habit) }
                .sheet(item: $editing) { draft in
                    ShiftSheet(habit: habit, draft: draft, dayStart: data.settings.dayStart,
                               save: { save(draft, as: $0) },
                               delete: draft.original.map { original in { remove(original, on: draft.day) } })
                }
                .sheet(isPresented: $choosingStart) {
                    TimerStartSheet(habit: habit, current: data.timerStart(habit.id)) { start in
                        store.change(undo: String(localized: "Timer started")) { $0.startTimer(habit.id, from: start) }
                    }
                }
                .sensoryFeedback(.selection, trigger: day)
                .undoToast(bottom: 20)
                .task {
                    // Screenshots of a shift open: `-demo -screen shift`.
                    guard LaunchScreen.name == "shift" else { return }
                    let yesterday = today.advanced(by: -1)
                    selected = yesterday
                    try? await Task.sleep(for: .seconds(1))
                    if let shift = data.shifts(habit.id, on: yesterday).first {
                        editing = ShiftDraft(day: yesterday, start: shift.start, end: shift.end, original: shift)
                    }
                }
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

    /// ‹ This week › and the week's total big underneath.
    private func weekHeader(_ habit: Habit) -> some View {
        let total = week.reduce(0) { $0 + (data.entry(habit.id, on: $1)?.value ?? 0) }
        let isThisWeek = week.contains(today)
        return VStack(spacing: 6) {
            HStack {
                Button("Previous Week", systemImage: "chevron.left") { move(-7) }
                    .labelStyle(.iconOnly)
                Spacer()
                Button {
                    withAnimation(.keves) { selected = today }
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
                .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
                .animation(.keves, value: total)
        }
    }

    private func move(_ days: Int) {
        withAnimation(.keves) { selected = min(day.advanced(by: days), today) }
    }

    private var range: String {
        let style = Date.FormatStyle().month(.abbreviated).day()
        return "\(week[0].noon().formatted(style)) – \(week[6].noon().formatted(style))"
    }

    // MARK: Day

    /// The chosen day: a card per shift, time by hand, the running timer, then Add and Start.
    private func dayPanel(_ habit: Habit) -> some View {
        let shifts = data.shifts(habit.id, on: day)
        let hand = data.handAmount(habit.id, on: day)
        let total = data.entry(habit.id, on: day)?.value ?? 0
        let running = day == today ? data.timerStart(habit.id) : nil
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(day.noon(), format: .dateTime.weekday(.wide).month(.abbreviated).day())
                    .font(.title3.weight(.bold))
                    .lineLimit(1)
                Spacer(minLength: 12)
                Text(total > 0 ? Self.short(minutes: habit.timerCountsMinutes ? total : total * 60) : "–")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 2)

            if let running { runningCard(habit, since: running) }
            ForEach(shifts) { shift in
                shiftCard(shift, habit: habit)
            }
            if hand > 0 { handCard(habit, hand: hand) }
            if shifts.isEmpty && hand == 0 && running == nil {
                Text("Nothing logged this day.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .background(card)
            }
            HStack(spacing: 12) {
                actionButton("Add Shift", symbol: "plus") { add(habit) }
                if day == today && running == nil {
                    actionButton("Start Timer", symbol: "timer") { choosingStart = true }
                }
            }
            .padding(.top, 4)
        }
        .animation(.keves, value: shifts)
        .animation(.keves, value: day)
    }

    private var card: some ShapeStyle { Color(uiColor: .secondarySystemGroupedBackground) }

    /// "4:19 PM – 6:46 PM" on one line and its length on the right. Tap to change it.
    private func shiftCard(_ shift: Shift, habit: Habit) -> some View {
        Button {
            editing = ShiftDraft(day: day, start: shift.start, end: shift.end, original: shift)
        } label: {
            HStack(spacing: 14) {
                Capsule()
                    .fill(habit.tint)
                    .frame(width: 4, height: 28)
                Text(ShiftSheet.span(shift.start, shift.end))
                    .font(.body.weight(.medium).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text(Self.short(minutes: shift.minutes))
                    .font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 60)
            .background(card, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Delete Shift", systemImage: "trash", role: .destructive) { remove(shift, on: day) }
        }
    }

    private func handCard(_ habit: Habit, hand: Double) -> some View {
        let quarter = habit.timerCountsMinutes ? 15.0 : 0.25
        return HStack(spacing: 14) {
            Image(systemName: "hand.point.up.left.fill")
                .foregroundStyle(habit.tint)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text("By hand")
                    .font(.body.weight(.medium))
                Text(Self.short(minutes: habit.timerCountsMinutes ? hand : hand * 60))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            Stepper("By hand", value: Binding(get: { hand }, set: { setHand(habit, max($0, 0)) }), in: 0...24, step: quarter)
                .labelsHidden()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .background(card, in: .rect(cornerRadius: 18, style: .continuous))
    }

    private func runningCard(_ habit: Habit, since: Date) -> some View {
        HStack(spacing: 14) {
            Circle().fill(habit.tint).frame(width: 10, height: 10)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(since, style: .timer)
                    .font(.title3.weight(.semibold).monospacedDigit())
                Text("Running since \(since.formatted(date: .omitted, time: .shortened))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Stop", systemImage: "stop.fill") {
                store.change(undo: String(localized: "Timer stopped")) { $0.stopTimer(habit.id) }
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .tint(habit.tint)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 72)
        .background(card, in: .rect(cornerRadius: 18, style: .continuous))
    }

    private func actionButton(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.glass)
        .foregroundStyle(Color.keves)
    }

    // MARK: Changes

    private func save(_ draft: ShiftDraft, as shift: Shift) {
        guard let habit else { return }
        let day = draft.day
        let shifts = data.shifts(habit.id, on: day)
        let hand = data.handAmount(habit.id, on: day)
        let updated = draft.original.map { original in shifts.map { $0 == original ? shift : $0 } } ?? shifts + [shift]
        let label = draft.original == nil ? String(localized: "Shift added") : String(localized: "Shift changed")
        withAnimation(.keves) {
            store.change(on: day, undo: label) { $0.setShifts(habit.id, on: day, to: updated, hand: hand) }
        }
    }

    private func remove(_ shift: Shift, on day: Day) {
        guard let habit else { return }
        let shifts = data.shifts(habit.id, on: day)
        let hand = data.handAmount(habit.id, on: day)
        withAnimation(.keves) {
            store.change(on: day, undo: String(localized: "Shift deleted")) {
                $0.setShifts(habit.id, on: day, to: shifts.filter { $0 != shift }, hand: hand)
            }
        }
    }

    private func setHand(_ habit: Habit, _ value: Double) {
        let day = day
        let shifts = data.shifts(habit.id, on: day)
        store.change(on: day, undo: String(localized: "Time by hand changed")) {
            $0.setShifts(habit.id, on: day, to: shifts, hand: value)
        }
    }

    /// A new shift, offered at the times of the latest one or right after the day's last.
    private func add(_ habit: Habit) {
        let shifts = data.shifts(habit.id, on: day)
        let dayStart = data.settings.dayStart
        let usual = data.shifts[habit.id.uuidString]?.last.map { (ShiftSheet.clock($0.start), ShiftSheet.clock($0.end)) } ?? (14 * 60, 17 * 60)
        var from = ShiftSheet.date(usual.0, on: day, dayStart: dayStart)
        var to = ShiftSheet.after(from, clock: usual.1)
        if let last = shifts.map(\.end).max(), shifts.contains(where: { $0.start < to && from < $0.end }) {
            let length = to.timeIntervalSince(from)
            from = last
            to = last.addingTimeInterval(length)
        }
        editing = ShiftDraft(day: day, start: from, end: to, original: nil)
    }

    /// The week as text, Saturday first, the way a timesheet is filled in.
    private func weekText(_ habit: Habit) -> String {
        week.compactMap { day in
            let amount = data.entry(habit.id, on: day)?.value ?? 0
            let shifts = data.shifts(habit.id, on: day)
            guard amount > 0 || !shifts.isEmpty else { return nil }
            let name = day.noon().formatted(.dateTime.weekday(.abbreviated).month(.defaultDigits).day())
            let spans = shifts.isEmpty ? String(localized: "By hand") : shifts.map { ShiftSheet.span($0.start, $0.end) }.joined(separator: ", ")
            return "\(name): \(spans) (\(Format.amount(amount, unit: habit.unit)))"
        }
        .joined(separator: "\n")
    }

    /// "2h 27m", "46m", "3h".
    static func short(minutes: Double) -> String {
        let total = Int(minutes.rounded())
        let h = total / 60, m = total % 60
        if h == 0 { return "\(m)m" }
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}

// MARK: - Editing one shift

/// A shift being added or changed.
struct ShiftDraft: Identifiable {
    let id = UUID()
    let day: Day
    var start: Date
    var end: Date
    /// The shift as it was, or nil for a new one.
    let original: Shift?
}

/// One shift: Start and End side by side, tap one and turn the wheel below, or nudge it a
/// minute or five. Undo steps back through what you turned. Save keeps it.
private struct ShiftSheet: View {
    let habit: Habit
    let dayStart: Int
    let save: (Shift) -> Void
    let delete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var draft: ShiftDraft
    @State private var editingEnd = false
    @State private var history: [ShiftDraft] = []
    @State private var confirmsDelete = false

    init(habit: Habit, draft: ShiftDraft, dayStart: Int, save: @escaping (Shift) -> Void, delete: (() -> Void)?) {
        self.habit = habit
        self.dayStart = dayStart
        self.save = save
        self.delete = delete
        _draft = State(initialValue: draft)
    }

    private var minutes: Double { max(draft.end.timeIntervalSince(draft.start), 0) / 60 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    tile("Shift Start", draft.start, selected: !editingEnd) { editingEnd = false }
                    tile("Shift End", draft.end, selected: editingEnd) { editingEnd = true }
                }
                HStack {
                    Text(HoursView.short(minutes: minutes))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                    if !Calendar.current.isDate(draft.end, inSameDayAs: draft.start) {
                        Text("ends the next day")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button("Undo", systemImage: "arrow.uturn.backward") { undo() }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.glass)
                        .disabled(history.isEmpty)
                }
                DatePicker(editingEnd ? "To" : "From", selection: wheel, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .frame(height: 170)
                    .clipped()
                HStack(spacing: 8) {
                    ForEach([-5, -1, 1, 5], id: \.self) { step in
                        Button(step > 0 ? "+\(step)" : "−\(-step)") { nudge(step) }
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .frame(maxWidth: .infinity)
                            .buttonStyle(.glass)
                    }
                }
                if delete != nil {
                    Button("Delete Shift", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.red)
                        .padding(.top, 6)
                        .confirmationDialog("Delete \(Self.span(draft.start, draft.end))?", isPresented: $confirmsDelete,
                                            titleVisibility: .visible) {
                            Button("Delete Shift", role: .destructive) {
                                delete?()
                                dismiss()
                            }
                            Button("Cancel", role: .cancel) {}
                        }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .navigationTitle(draft.original == nil ? "New Shift" : "Edit Shift")
            .navigationSubtitle(Text(draft.day.noon(), format: .dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark") {
                        save(Shift(start: draft.start, end: draft.end))
                        dismiss()
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(draft.end <= draft.start)
                }
            }
            .sensoryFeedback(.selection, trigger: editingEnd)
        }
        .tint(Color.keves)
        .presentationDetents([.height(delete == nil ? 540 : 600)])
    }

    private func tile(_ title: LocalizedStringKey, _ time: Date, selected: Bool, tap: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { tap() }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected ? Color.keves : .secondary)
                Text(time, format: .dateTime.hour().minute())
                    .font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Color.keves : .clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
    }

    /// The wheel turns whichever tile is chosen.
    private var wheel: Binding<Date> {
        Binding(
            get: { editingEnd ? draft.end : draft.start },
            set: { picked in record { editingEnd ? setEnd(Self.clock(picked)) : setStart(Self.clock(picked)) } }
        )
    }

    private func nudge(_ minutes: Int) {
        let current = editingEnd ? draft.end : draft.start
        let clock = Self.clock(current.addingTimeInterval(Double(minutes * 60)))
        withAnimation(.keves) { record { editingEnd ? setEnd(clock) : setStart(clock) } }
    }

    private func record(_ change: () -> Void) {
        let before = draft
        change()
        if draft.start != before.start || draft.end != before.end { history.append(before) }
    }

    private func undo() {
        guard let last = history.popLast() else { return }
        withAnimation(.keves) { draft = last }
    }

    /// The end stays put, unless the start now passes it: then the length does.
    private func setStart(_ clock: Int) {
        let start = Self.date(clock, on: draft.day, dayStart: dayStart)
        if draft.end <= start { draft.end = start.addingTimeInterval(draft.end.timeIntervalSince(draft.start)) }
        draft.start = start
    }

    private func setEnd(_ clock: Int) {
        draft.end = Self.after(draft.start, clock: clock)
    }

    static func span(_ start: Date, _ end: Date) -> String {
        "\(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))"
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

/// Seven columns, Saturday to Friday, each shift a block down the hours with its length on
/// it. The chosen day is solid and the rest faded; under each day, its total. Tap to choose.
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
        var minutes: Int { to - from }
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
                    width: .ratio(0.7)
                )
                .foregroundStyle(habit.tint.opacity(selected == nil || block.day == selected ? 1 : 0.4))
                .clipShape(.rect(cornerRadius: 5, style: .continuous))
                .annotation(position: .overlay) {
                    if !compact {
                        Text(Self.short(Double(block.minutes) / 60))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .fixedSize()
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

    /// Under each column: the weekday, the date and the day's total.
    private func label(_ day: Day) -> some View {
        let total = data.entry(habit.id, on: day)?.value ?? 0
        let isSelected = day == selected
        let dayStyle: AnyShapeStyle = isSelected ? AnyShapeStyle(Color.keves) : day > today ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary)
        return VStack(spacing: 2) {
            Text(day.noon(), format: .dateTime.weekday(.abbreviated))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isSelected ? AnyShapeStyle(Color.keves) : AnyShapeStyle(.secondary))
            Text(day.noon(), format: .dateTime.day())
                .font(.system(size: 15, weight: isSelected ? .bold : .medium).monospacedDigit())
                .foregroundStyle(dayStyle)
            if !compact {
                Text(total > 0 ? Self.short(habit.timerCountsMinutes ? total / 60 : total) : "–")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 4)
    }

    /// "2h", "1.5h", "1.25h", rounded to the quarter hour; "0.25h" at the least.
    static func short(_ hours: Double) -> String {
        let quarters = max((hours * 4).rounded() / 4, 0.25)
        return quarters.formatted(.number.precision(.fractionLength(0...2))) + "h"
    }

    /// "1 PM", "4 PM", "1 AM".
    static func hour(_ minutes: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        return date.formatted(.dateTime.hour())
    }
}
