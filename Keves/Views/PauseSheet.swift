import SwiftUI

/// Pause some habits for a while, like during a trip: pick them, pick how long.
/// A few hours only quiets reminders. Days or more also leave those days out of the score.
struct PauseSheet: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UUID>
    @State private var unit: Unit = .days
    @State private var count = 1
    @State private var until = Date.now.addingTimeInterval(7 * 86400)

    enum Unit: Hashable, CaseIterable {
        case hours, days, weeks, months, date, resume
    }

    init(selected: Set<UUID> = []) {
        _selected = State(initialValue: selected)
    }

    private var habits: [Habit] {
        store.data.topLevel.filter { $0.pauses.active(on: store.today) == nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Pause for", selection: $unit) {
                        Text("Hours").tag(Unit.hours)
                        Text("Days").tag(Unit.days)
                        Text("Weeks").tag(Unit.weeks)
                        Text("Months").tag(Unit.months)
                        Text("Until a Date").tag(Unit.date)
                        Text("Until I Resume").tag(Unit.resume)
                    }
                    switch unit {
                    case .hours, .days, .weeks, .months:
                        Stepper(value: $count, in: 1...maxCount) {
                            LabeledContent(countLabel, value: "\(count)")
                        }
                    case .date:
                        DatePicker("Last day", selection: $until, in: Date.now..., displayedComponents: .date)
                    case .resume:
                        EmptyView()
                    }
                } footer: {
                    Text(footer)
                }

                Section {
                    ForEach(habits) { habit in
                        let on = selected.contains(habit.id)
                        Button {
                            withAnimation(.keves) {
                                if on { selected.remove(habit.id) } else { selected.insert(habit.id) }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                HabitIcon(symbol: habit.symbol, color: habit.tint, size: 28)
                                Text(habit.name).foregroundStyle(.primary)
                                Spacer()
                                CheckMark(progress: on ? 1 : 0, color: habit.tint, size: 24)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                } header: {
                    HStack {
                        Text("Habits")
                        Spacer()
                        Button(selected.count == habits.count ? "Select None" : "Select All") {
                            withAnimation(.keves) {
                                selected = selected.count == habits.count ? [] : Set(habits.map(\.id))
                            }
                        }
                        .font(.subheadline)
                        .textCase(nil)
                    }
                }
            }
            .navigationTitle("Pause Habits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Pause") { pause() }
                        .disabled(selected.isEmpty)
                }
            }
            .onChange(of: unit) { count = min(count, maxCount) }
        }
    }

    private var maxCount: Int {
        switch unit {
        case .hours: 23
        case .days: 30
        case .weeks: 12
        default: 12
        }
    }

    private var countLabel: LocalizedStringKey {
        switch unit {
        case .hours: "Hours"
        case .weeks: "Weeks"
        case .months: "Months"
        default: "Days"
        }
    }

    private var length: KevesData.PauseLength {
        switch unit {
        case .hours: .hours(count)
        case .days: .days(count)
        case .weeks: .weeks(count)
        case .months: .months(count)
        case .date: .until(Day(until, dayStart: 0))
        case .resume: .untilResumed
        }
    }

    private var footer: String {
        switch unit {
        case .hours:
            let end = Date.now.addingTimeInterval(TimeInterval(count * 3600))
            return String(localized: "No reminders until \(end.formatted(date: .omitted, time: .shortened)). The habits still count today.")
        case .resume:
            return String(localized: "Until you resume them. Paused days don’t count as missed, and no reminders are sent.")
        default:
            var data = store.data
            let habit = Habit(name: "", created: store.today)
            let probe = habit.id
            data.habits.append(habit)
            data.pause([probe], for: length)
            let end = data.habit(probe)?.pauses.last?.end ?? store.today
            let date = end.noon().formatted(.dateTime.weekday(.wide).month(.wide).day())
            return String(localized: "Through \(date). Those days don’t count as missed, and no reminders are sent.")
        }
    }

    private func pause() {
        let ids = Array(selected)
        let length = length
        store.change(undo: String(localized: "Paused")) { $0.pause(ids, for: length) }
        dismiss()
    }
}
