import SwiftUI

/// A week of a timed habit's shifts, one section per day, Saturday to Friday. Each shift is a
/// row with its from and to times right there to turn; swipe to delete; "Add Shift" fills in
/// the times you usually keep. Nothing is saved until Done, so Cancel undoes everything.
struct ShiftsEditor: View {
    let habit: Habit
    let days: [Day]
    let focus: Day
    let dayStart: Int
    let save: ([Day: DayDraft]) -> Void

    /// One shift being edited.
    struct Draft: Identifiable, Hashable {
        var id = UUID()
        var start: Date
        var end: Date
        var shift: Shift { Shift(start: start, end: end) }
    }

    /// A day being edited: its shifts and its time by hand, in the habit's unit.
    struct DayDraft: Hashable {
        var shifts: [Draft]
        var hand: Double
    }

    @Environment(\.dismiss) private var dismiss
    @State private var drafts: [Day: DayDraft]
    @State private var asksToDiscard = false
    @State private var added = 0
    private let original: [Day: DayDraft]
    /// The from–to clock times to offer for a new shift, from the latest one.
    private let usual: (start: Int, end: Int)

    init(habit: Habit, data: KevesData, days: [Day], focus: Day, save: @escaping ([Day: DayDraft]) -> Void) {
        self.habit = habit
        self.days = days
        self.focus = focus
        self.dayStart = data.settings.dayStart
        self.save = save
        var drafts: [Day: DayDraft] = [:]
        for day in days {
            drafts[day] = DayDraft(shifts: data.shifts(habit.id, on: day).map { Draft(start: $0.start, end: $0.end) },
                                   hand: data.handAmount(habit.id, on: day))
        }
        _drafts = State(initialValue: drafts)
        original = drafts
        if let last = data.shifts[habit.id.uuidString]?.last {
            usual = (Self.clock(last.start), Self.clock(last.end))
        } else {
            usual = (14 * 60, 17 * 60)
        }
    }

    private var changed: Bool { drafts != original }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(days, id: \.ordinal) { day in
                        section(day)
                            .id(day.ordinal)
                    }
                }
                .listSectionSpacing(14)
                .onAppear { proxy.scrollTo(focus.ordinal, anchor: .top) }
            }
            .navigationTitle("Edit Hours")
            .navigationSubtitle("\(range) · \(Format.amount(weekTotal, unit: habit.unit))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") {
                        if changed { asksToDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("Discard your changes?", isPresented: $asksToDiscard, titleVisibility: .visible) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") {
                        save(drafts.filter { original[$0.key] != $0.value })
                        dismiss()
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(!changed)
                }
            }
            .interactiveDismissDisabled(changed)
            .sensoryFeedback(.impact(weight: .light), trigger: added)
        }
        .tint(habit.tint)
    }

    // MARK: A day

    private func section(_ day: Day) -> some View {
        let draft = drafts[day] ?? DayDraft(shifts: [], hand: 0)
        return Section {
            ForEach(draft.shifts) { shift in
                row(shift, on: day)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Delete", systemImage: "trash", role: .destructive) { delete(shift.id, on: day) }
                    }
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) { delete(shift.id, on: day) }
                    }
            }
            if draft.hand > 0 {
                handRow(on: day)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            withAnimation(.keves) { drafts[day]?.hand = 0 }
                        }
                    }
            }
            Button {
                add(on: day)
            } label: {
                Label("Add Shift", systemImage: "plus.circle.fill")
                    .font(.body.weight(.medium))
            }
        } header: {
            HStack {
                Text(day.noon(), format: .dateTime.weekday(.wide).month(.abbreviated).day())
                Spacer()
                let total = total(draft)
                if total > 0 {
                    Text(Format.amount(total, unit: habit.unit))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
        }
    }

    /// From and to, each a tap away from its wheel, and how long it was.
    private func row(_ shift: Draft, on day: Day) -> some View {
        HStack(spacing: 8) {
            DatePicker("From", selection: startBinding(shift.id, on: day), displayedComponents: .hourAndMinute)
                .labelsHidden()
            Image(systemName: "arrow.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            DatePicker("To", selection: endBinding(shift.id, on: day), displayedComponents: .hourAndMinute)
                .labelsHidden()
            if !Calendar.current.isDate(shift.end, inSameDayAs: day.noon()) {
                Text(verbatim: "+1")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Next day")
            }
            Spacer(minLength: 4)
            Text(Self.length(shift.shift.minutes))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(habit.tint)
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText())
        }
        .animation(.keves, value: shift)
    }

    /// Time typed in by hand, not from a shift: in steps of a quarter hour.
    private func handRow(on day: Day) -> some View {
        let quarter = habit.timerCountsMinutes ? 15.0 : 0.25
        let hand = Binding(
            get: { drafts[day]?.hand ?? 0 },
            set: { drafts[day]?.hand = max(($0 / quarter).rounded() * quarter, 0) }
        )
        return Stepper(value: hand, in: 0...(habit.timerCountsMinutes ? 1440 : 24), step: quarter) {
            HStack {
                Label("By hand", systemImage: "hand.point.up.left")
                    .foregroundStyle(.secondary)
                Spacer()
                Text(Format.amount(hand.wrappedValue, unit: habit.unit))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(habit.tint)
                    .contentTransition(.numericText())
            }
        }
    }

    // MARK: Editing

    private func startBinding(_ id: UUID, on day: Day) -> Binding<Date> {
        Binding(
            get: { drafts[day]?.shifts.first { $0.id == id }?.start ?? .now },
            set: { picked in
                guard let i = drafts[day]?.shifts.firstIndex(where: { $0.id == id }), let old = drafts[day]?.shifts[i] else { return }
                let start = date(Self.clock(picked), on: day)
                var end = old.end
                // Keep the end where it was, unless the start now passes it: then keep the length.
                if end <= start { end = start.addingTimeInterval(old.end.timeIntervalSince(old.start)) }
                drafts[day]?.shifts[i].start = start
                drafts[day]?.shifts[i].end = end
            }
        )
    }

    private func endBinding(_ id: UUID, on day: Day) -> Binding<Date> {
        Binding(
            get: { drafts[day]?.shifts.first { $0.id == id }?.end ?? .now },
            set: { picked in
                guard let i = drafts[day]?.shifts.firstIndex(where: { $0.id == id }), let old = drafts[day]?.shifts[i] else { return }
                drafts[day]?.shifts[i].end = after(old.start, clock: Self.clock(picked))
            }
        )
    }

    private func delete(_ id: UUID, on day: Day) {
        withAnimation(.keves) { drafts[day]?.shifts.removeAll { $0.id == id } }
    }

    /// A new shift at the usual times, or right after the day's last one if those are taken.
    private func add(on day: Day) {
        let shifts = drafts[day]?.shifts ?? []
        var start = date(usual.start, on: day)
        var end = after(start, clock: usual.end)
        if let last = shifts.map(\.end).max(), shifts.contains(where: { $0.start < end && start < $0.end }) {
            let length = end.timeIntervalSince(start)
            start = last
            end = last.addingTimeInterval(length)
        }
        withAnimation(.keves) { drafts[day]?.shifts.append(Draft(start: start, end: end)) }
        added += 1
    }

    // MARK: Times

    /// A clock time on a day, after midnight when it falls before the day starts.
    private func date(_ clock: Int, on day: Day) -> Date {
        let base = clock < dayStart ? day.advanced(by: 1) : day
        return Calendar.current.date(byAdding: .minute, value: clock, to: base.midnight()) ?? base.midnight()
    }

    /// The first time the clock reads `clock` after `start`.
    private func after(_ start: Date, clock: Int) -> Date {
        let midnight = Calendar.current.startOfDay(for: start)
        let same = Calendar.current.date(byAdding: .minute, value: clock, to: midnight) ?? start
        return same > start ? same : Calendar.current.date(byAdding: .day, value: 1, to: same) ?? same
    }

    static func clock(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// "2:45", for a shift's length.
    static func length(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func total(_ draft: DayDraft) -> Double {
        draft.hand + draft.shifts.reduce(0) { $0 + habit.amount(of: $1.shift) }
    }

    private var weekTotal: Double { drafts.values.reduce(0) { $0 + total($1) } }

    private var range: String {
        let style = Date.FormatStyle().month(.abbreviated).day()
        return "\(days[0].noon().formatted(style)) – \(days[days.count - 1].noon().formatted(style))"
    }
}
