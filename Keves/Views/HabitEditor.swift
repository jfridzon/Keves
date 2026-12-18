import SwiftUI

/// Creates or edits a habit or a group. Simple by default: name, icon and color.
/// Everything else has a sensible default and sits below.
struct HabitEditor: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Habit
    @State private var children: [Habit] = []
    @State private var loaded = false
    @State private var editingChild: Habit?
    @State private var addingChild = false
    @State private var confirmsDelete = false
    @State private var pausing = false
    @State private var pauseHasEnd = true
    @State private var pauseEnd = Date.now.addingTimeInterval(7 * 86400)
    @State private var editingSession: Session?

    private let isNew: Bool
    /// Set when editing a habit inside a group that is itself being edited.
    private let parent: Habit?
    private let onSave: ((Habit) -> Void)?
    private let onDelete: (() -> Void)?

    init(target: EditTarget) {
        switch target {
        case .new(let isGroup):
            _draft = State(initialValue: Habit(name: "", symbol: isGroup ? "square.stack" : "checkmark",
                                               color: .blue, isGroup: isGroup, created: Day(ordinal: 0)))
            isNew = true
        case .existing(let habit):
            _draft = State(initialValue: habit)
            isNew = false
        }
        parent = nil
        onSave = nil
        onDelete = nil
    }

    init(child: Habit, parent: Habit, isNew: Bool, onSave: @escaping (Habit) -> Void, onDelete: (() -> Void)? = nil) {
        _draft = State(initialValue: child)
        self.isNew = isNew
        self.parent = parent
        self.onSave = onSave
        self.onDelete = onDelete
    }

    var body: some View {
        NavigationStack {
            Form {
                basics
                if !draft.isGroup { kindSection }
                if draft.isGroup { childrenSection }
                weightSection
                if parent == nil {
                    scheduleSection
                } else {
                    Section {
                        Toggle("Custom schedule", isOn: $draft.overridesSchedule)
                        if draft.overridesSchedule {
                            Picker("Repeat", selection: $draft.schedule.mode) {
                                Text("Certain Days").tag(Schedule.Mode.weekdays)
                                Text("Monthly").tag(Schedule.Mode.monthly)
                            }
                            .onAppear { if draft.schedule.mode != .monthly { draft.schedule.mode = .weekdays } }
                            if draft.schedule.mode == .monthly {
                                MonthDayChoice(days: $draft.schedule.monthDays, color: draft.tint)
                            } else {
                                WeekdayChoice(days: $draft.schedule.weekdays, color: draft.tint)
                            }
                        }
                        if store.data.settings.jewishCalendar {
                            RestDayChoice(days: $draft.pausesOnRestDays, eves: $draft.pausesOnRestEves)
                        }
                    } footer: {
                        Text("By default, this habit follows \(parent?.name ?? String(localized: "its group")).")
                    }
                }
                if draft.isTimed {
                    sessionsSection
                    PlaceSection(place: $draft.place, color: draft.tint)
                }
                if !draft.isTimed { reminderSection }
                if parent == nil && !isNew { pauseSection }
                if !isNew {
                    Section {
                        Button(draft.isGroup ? "Delete Group" : "Delete Habit", role: .destructive) { confirmsDelete = true }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
            .confirmationDialog("Delete \(draft.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { delete() }
            } message: {
                Text("Its history is deleted too.")
            }
            .sheet(item: $editingChild) { child in
                HabitEditor(child: child, parent: draft, isNew: false) { updated in
                    if let i = children.firstIndex(where: { $0.id == updated.id }) { children[i] = updated }
                } onDelete: {
                    children.removeAll { $0.id == child.id }
                }
            }
            .sheet(isPresented: $addingChild) {
                HabitEditor(child: Habit(name: "", color: draft.color, parentID: draft.id, created: store.today),
                            parent: draft, isNew: true) { children.append($0) }
            }
            .onAppear(perform: load)
        }
    }

    private var title: String {
        if isNew { return draft.isGroup ? String(localized: "New Group") : String(localized: "New Habit") }
        return draft.isGroup ? String(localized: "Edit Group") : String(localized: "Edit Habit")
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: Sections

    private var basics: some View {
        Section {
            TextField(draft.isGroup ? "Group name, like Morning" : "Name", text: $draft.name)
                .font(.headline)
                .submitLabel(.done)
            NavigationLink {
                SymbolPicker(symbol: $draft.symbol, color: draft.tint)
            } label: {
                HStack {
                    Text("Icon")
                    Spacer()
                    HabitIcon(symbol: draft.symbol, color: draft.tint, size: 28)
                }
            }
            if parent == nil {
                ColorChoice(color: $draft.color)
            }
        }
    }

    private var kindSection: some View {
        Section {
            Picker("Type", selection: $draft.kind) {
                Label("Do", systemImage: "checkmark.circle").tag(HabitKind.check)
                Label("Avoid", systemImage: "nosign").tag(HabitKind.avoid)
                Label("Count", systemImage: "number").tag(HabitKind.count)
                Label("Amount", systemImage: "plusminus").tag(HabitKind.amount)
                Label("By a Time", systemImage: "clock").tag(HabitKind.time)
            }
            .pickerStyle(.menu)
            switch draft.kind {
            case .count:
                Stepper(value: $draft.target, in: 1...50) {
                    LabeledContent("Goal", value: "\(draft.target)")
                }
            case .time:
                DatePicker("Done by", selection: clockBinding($draft.deadline), displayedComponents: .hourAndMinute)
            case .amount:
                Toggle("Timer", isOn: Binding(get: { draft.timer }, set: { on in
                    draft.timer = on
                    if on && !draft.timerCountsMinutes { draft.unit = "h" }
                }))
                if draft.timer {
                    Picker("Measure in", selection: $draft.unit) {
                        Text("Hours").tag("h")
                        Text("Minutes").tag("min")
                    }
                } else {
                    LabeledContent("Unit") {
                        TextField("hours", text: $draft.unit)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Stepper(value: $draft.goal, in: 0...1000, step: draft.step) {
                    LabeledContent("Goal", value: draft.goal > 0 ? Format.amount(draft.goal, unit: draft.unit) : String(localized: "Any"))
                }
                Stepper(value: $draft.weeklyGoal, in: 0...1000, step: max(draft.step, 1)) {
                    LabeledContent("Weekly goal", value: draft.weeklyGoal > 0 ? Format.amount(draft.weeklyGoal, unit: draft.unit) : String(localized: "None"))
                }
                Picker("Widget tap adds", selection: $draft.step) {
                    ForEach([0.25, 0.5, 1, 5, 10, 15, 30], id: \.self) { step in
                        Text(Format.amount(step, unit: draft.unit)).tag(step)
                    }
                }
            default:
                EmptyView()
            }
        } header: {
            Text("Type")
        } footer: {
            Text(kindFooter)
        }
    }

    private var kindFooter: LocalizedStringKey {
        switch draft.kind {
        case .check: "Tap once when it’s done."
        case .avoid: "Counts as kept unless you mark a slip. Nothing to tap on a good day."
        case .count: "Tap once each time. Done when you reach the goal."
        case .time: "Done on time if marked before the deadline. Later counts as half."
        case .amount: draft.timer
            ? "Start and stop the timer in Today and the time is added for you. You can still type an amount."
            : "Tap to type how much, like hours studied. With no goal, any amount counts as done."
        }
    }

    /// Planned times for a timed habit: a reminder to start when each begins, and to stop when it ends.
    private var sessionsSection: some View {
        Section {
            ForEach(draft.sessions) { session in
                Button {
                    editingSession = session
                } label: {
                    LabeledContent {
                        Text(verbatim: "\(Format.clock(session.start)) – \(Format.clock(session.end))")
                            .monospacedDigit()
                    } label: {
                        Text(Format.weekdays(session.weekdays))
                    }
                }
                .tint(.primary)
            }
            .onDelete { draft.sessions.remove(atOffsets: $0) }
            Button("Add Time", systemImage: "plus") {
                editingSession = Session()
            }
        } header: {
            Text("Planned Times")
        } footer: {
            Text("When each one starts, a notification asks to start the timer. Tap it and the timer runs in the app, with nothing on the Lock Screen. When it ends, another asks to stop it. At other times, start the timer yourself.")
        }
        .sheet(item: $editingSession) { session in
            SessionEditor(session: session, color: draft.tint) { saved in
                if let i = draft.sessions.firstIndex(where: { $0.id == saved.id }) {
                    draft.sessions[i] = saved
                } else {
                    draft.sessions.append(saved)
                }
                draft.sessions.sort { ($0.weekdays.min() ?? 0, $0.start) < ($1.weekdays.min() ?? 0, $1.start) }
            }
            .presentationDetents([.medium])
        }
    }

    private var childrenSection: some View {
        Section {
            ForEach(children) { child in
                Button {
                    editingChild = child
                } label: {
                    HStack(spacing: 12) {
                        HabitIcon(symbol: child.symbol, color: draft.tint, size: 28)
                        Text(child.name).foregroundStyle(.primary)
                        Spacer()
                        Text(Format.percent(share(of: child)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(.primary)
            }
            .onMove { children.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { children.remove(atOffsets: $0) }
            Button("Add Habit", systemImage: "plus") { addingChild = true }
        } header: {
            Text("In this group")
        } footer: {
            Text("The percentage is how much each one adds to the group. Change it with the weight inside each habit.")
        }
    }

    private func share(of child: Habit) -> Double {
        let total = children.reduce(0) { $0 + max($1.weight, 1) }
        return total > 0 ? Double(max(child.weight, 1)) / Double(total) : 0
    }

    private var weightSection: some View {
        Section {
            Stepper(value: $draft.weight, in: 1...10) {
                LabeledContent("Weight", value: "\(draft.weight)×")
            }
            HStack(spacing: 8) {
                ForEach([1, 2, 3, 4, 5], id: \.self) { preset in
                    let active = draft.weight == preset
                    Button("\(preset)×") {
                        withAnimation(.keves) { draft.weight = preset }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(active ? .white : .primary)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(active ? draft.tint : Color.primary.opacity(0.07), in: .capsule)
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        } footer: {
            if let parent {
                Text("A habit with weight 2 counts twice as much as one with weight 1 in \(parent.name).")
            } else {
                Text("Share of the day: \(Format.percent(topLevelPreviewShare)). Higher weights make a habit or group count for more of your daily score.")
            }
        }
    }

    private var topLevelPreviewShare: Double {
        let others = store.data.topLevel.filter { $0.id != draft.id }.reduce(0) { $0 + max($1.weight, 1) }
        let total = others + max(draft.weight, 1)
        return total > 0 ? Double(max(draft.weight, 1)) / Double(total) : 1
    }

    private var scheduleSection: some View {
        Section {
            Picker("Repeat", selection: $draft.schedule.mode) {
                Text("Every Day").tag(Schedule.Mode.daily)
                Text("Certain Days").tag(Schedule.Mode.weekdays)
                Text("Every 2 Weeks").tag(Schedule.Mode.biweekly)
                Text("Times a Week").tag(Schedule.Mode.perWeek)
                Text("Monthly").tag(Schedule.Mode.monthly)
            }
            switch draft.schedule.mode {
            case .weekdays:
                WeekdayChoice(days: $draft.schedule.weekdays, color: draft.tint)
            case .biweekly:
                WeekdayChoice(days: $draft.schedule.weekdays, color: draft.tint)
                DatePicker("Starting week", selection: Binding(
                    get: { (draft.schedule.anchor ?? store.today).noon() },
                    set: { draft.schedule.anchor = Day($0, dayStart: store.data.settings.dayStart) }
                ), displayedComponents: .date)
            case .perWeek:
                Stepper(value: $draft.schedule.perWeek, in: 1...6) {
                    LabeledContent("Times a week", value: "\(draft.schedule.perWeek)")
                }
            case .monthly:
                MonthDayChoice(days: $draft.schedule.monthDays, color: draft.tint)
            case .daily:
                EmptyView()
            }
            if store.data.settings.jewishCalendar {
                RestDayChoice(days: $draft.pausesOnRestDays, eves: $draft.pausesOnRestEves)
            }
        } header: {
            Text("Schedule")
        } footer: {
            if store.data.settings.jewishCalendar {
                Text(draft.pausesOnRestDays || draft.pausesOnRestEves
                     ? "Those days are left out instead of counting as missed."
                     : "You can fill in Shabbat after it ends. Tap a day at the top of Today.")
            }
        }
    }

    /// Pausing keeps the habit and its history, and paused days don't count as missed.
    private var pauseSection: some View {
        Section {
            if let pause = draft.pauses.active(on: store.today) {
                LabeledContent("Paused", value: pause.untilText)
                Button("Resume") { withAnimation(.keves) { draft.pauses.resume(on: store.today) } }
            } else {
                Toggle("Pause", isOn: $pausing)
                if pausing {
                    Toggle("Until a date", isOn: $pauseHasEnd)
                    if pauseHasEnd {
                        DatePicker("Resume on", selection: $pauseEnd, in: Date.now..., displayedComponents: .date)
                    }
                }
            }
        } footer: {
            Text("For a trip or a break. The habit and its history stay, and paused days don’t count as missed.")
        }
    }

    private var reminderSection: some View {
        Section {
            Toggle("Reminder", isOn: Binding(
                get: { draft.reminder != nil },
                set: { draft.reminder = $0 ? (draft.kind == .time ? max(draft.deadline - 30, 0) : 8 * 60) : nil }
            ))
            if draft.reminder != nil {
                DatePicker("Time", selection: clockBinding(Binding(get: { draft.reminder ?? 480 }, set: { draft.reminder = $0 })),
                           displayedComponents: .hourAndMinute)
            }
        } footer: {
            Text("Only sent if it isn’t done yet. Never on Shabbat or Yom Tov.")
        }
    }

    // MARK: Actions

    private func load() {
        guard !loaded else { return }
        loaded = true
        if draft.isGroup && !isNew { children = store.data.children(of: draft.id) }
    }

    private func save() {
        draft.name = trimmedName
        if isNew && draft.created.ordinal == 0 { draft.created = store.today }
        if pausing {
            let end = pauseHasEnd ? Day(pauseEnd, dayStart: 0) : nil
            draft.pauses.pause(from: store.today, until: end)
        }
        if let onSave {
            onSave(draft)
            dismiss()
            return
        }
        let group = draft
        let kids = children
        store.change { data in
            if group.isGroup {
                let keep = Set(kids.map(\.id))
                for old in data.children(of: group.id) where !keep.contains(old.id) { data.delete(old.id) }
            }
            data.upsert(group)
            for (index, var kid) in kids.enumerated() {
                kid.parentID = group.id
                kid.color = group.color
                kid.order = index
                if kid.created.ordinal == 0 { kid.created = group.created }
                data.upsert(kid)
                data.reorder(parent: group.id, ids: kids.map(\.id))
            }
        }
        dismiss()
    }

    private func delete() {
        if let onDelete {
            onDelete()
        } else {
            let id = draft.id
            store.change(undo: String(localized: "Habit deleted")) { $0.delete(id) }
        }
        dismiss()
    }

    private func clockBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding {
            Calendar.current.date(from: DateComponents(hour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60)) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
    }
}

// MARK: Pieces

private struct ColorChoice: View {
    @Binding var color: HabitColor
    @ScaledMetric private var size = 30

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 12) {
            ForEach(HabitColor.allCases) { option in
                Button {
                    withAnimation(.keves) { color = option }
                } label: {
                    Circle()
                        .fill(option.color)
                        .frame(width: size, height: size)
                        .padding(4)
                        .overlay {
                            if option == color {
                                Circle().strokeBorder(option.color, lineWidth: 2)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(option.label))
                .accessibilityAddTraits(option == color ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
    }
}

/// Days of the month, 1 to 31, in rows of seven like a calendar page.
private struct MonthDayChoice: View {
    @Binding var days: Set<Int>
    var color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(1...31, id: \.self) { day in
                    let on = days.contains(day)
                    Button {
                        withAnimation(.keves) {
                            if on { if days.count > 1 { days.remove(day) } } else { days.insert(day) }
                        }
                    } label: {
                        Text(verbatim: "\(day)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(on ? .white : .primary)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(on ? color : Color.primary.opacity(0.07), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if days.contains(where: { $0 > 28 }) {
                Text("In shorter months it falls on the last day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: days)
    }
}

/// What a habit does around Shabbat and Yom Tov: counts as usual, or is left out on the
/// day itself, the day before (for evening things, like Arvit on Friday), or both.
private struct RestDayChoice: View {
    @Binding var days: Bool
    @Binding var eves: Bool

    var body: some View {
        Picker("Shabbat & Yom Tov", selection: Binding(
            get: { (days ? 1 : 0) + (eves ? 2 : 0) },
            set: { days = $0 & 1 != 0; eves = $0 & 2 != 0 }
        )) {
            Text("Counts as usual").tag(0)
            Text("Skip the day").tag(1)
            Text("Skip the day before").tag(2)
            Text("Skip both").tag(3)
        }
    }
}

private struct WeekdayChoice: View {
    @Binding var days: Set<Int>
    var color: Color

    var body: some View {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let first = Calendar.current.firstWeekday
        HStack {
            ForEach(0..<7, id: \.self) { i in
                let weekday = (first - 1 + i) % 7 + 1
                let on = days.contains(weekday)
                Button {
                    withAnimation(.keves) {
                        if on { if days.count > 1 { days.remove(weekday) } } else { days.insert(weekday) }
                    }
                } label: {
                    Text(symbols[weekday - 1])
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(on ? .white : .primary)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(on ? color : Color.primary.opacity(0.07), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.standaloneWeekdaySymbols[weekday - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

struct SymbolPicker: View {
    @Binding var symbol: String
    var color: Color
    @Environment(\.dismiss) private var dismiss

    static let categories: [(title: LocalizedStringKey, symbols: [String])] = [
        ("Mind & Study", [
            "book", "book.closed", "book.pages", "books.vertical", "text.book.closed",
            "character.book.closed.he", "bookmark", "pencil.line", "graduationcap",
            "building.columns", "lamp.desk", "brain.head.profile", "lightbulb",
            "doc.text", "newspaper", "sparkles", "globe", "music.note",
        ]),
        ("Body & Health", [
            "figure.walk", "figure.run", "figure.flexibility", "figure.mind.and.body",
            "figure.strengthtraining.traditional", "dumbbell", "bicycle", "drop",
            "cup.and.saucer", "fork.knife", "carrot", "pills", "heart", "lungs",
            "bed.double", "shower", "sink",
        ]),
        ("Routine & Time", [
            "checkmark", "sunrise", "sunset", "sun.max", "moon", "moon.stars", "moon.zzz",
            "alarm", "clock", "timer", "calendar", "list.bullet", "checklist", "flame", "star", "target",
        ]),
        ("Focus & Life", [
            "eye", "eye.slash", "mouth", "ear", "hand.raised", "hands.clap", "hands.and.sparkles",
            "iphone.slash", "iphone", "laptopcomputer", "headphones", "phone", "envelope",
            "person.2", "house", "car", "cart", "dollarsign.circle", "gift", "leaf", "tree", "broom",
        ]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(Array(Self.categories.enumerated()), id: \.offset) { _, category in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(category.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 10)], spacing: 10) {
                            ForEach(category.symbols, id: \.self) { name in
                                Button {
                                    symbol = name
                                    dismiss()
                                } label: {
                                    SymbolGlyph(symbol: name, size: 22, weight: .medium)
                                        .foregroundStyle(name == symbol ? .white : color)
                                        .frame(width: 52, height: 52)
                                        .background(name == symbol ? color : color.opacity(0.12),
                                                    in: .rect(cornerRadius: 14, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(symbolLabel(for: name))
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Icon")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func symbolLabel(for name: String) -> Text {
        Text(name.replacingOccurrences(of: ".", with: " "))
    }
}

/// One planned time: days of the week, start and end.
private struct SessionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var session: Session
    let color: Color
    let onSave: (Session) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    WeekdayChoice(days: $session.weekdays, color: color)
                    DatePicker("Starts", selection: clock(\.start), displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: clock(\.end), displayedComponents: .hourAndMinute)
                }
            }
            .navigationTitle("Planned Time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        onSave(session)
                        dismiss()
                    }
                    .disabled(session.weekdays.isEmpty || session.end <= session.start)
                }
            }
        }
    }

    private func clock(_ keyPath: WritableKeyPath<Session, Int>) -> Binding<Date> {
        Binding {
            let m = session[keyPath: keyPath]
            return Calendar.current.date(from: DateComponents(hour: m / 60, minute: m % 60)) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            session[keyPath: keyPath] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
    }
}
