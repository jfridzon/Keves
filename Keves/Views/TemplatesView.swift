import SwiftUI

/// Suggestions to start from. Pick any, then edit them like your own.
struct TemplatesView: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                section("Routines", Templates.routines)
                section("Habits", Templates.habits)
            }
            .navigationTitle("Suggestions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", role: .confirm) { add() }
                        .disabled(picked.isEmpty)
                }
            }
        }
    }

    private func section(_ title: LocalizedStringKey, _ templates: [HabitTemplate]) -> some View {
        Section(title) {
            ForEach(templates) { template in
                let on = picked.contains(template.id)
                Button {
                    withAnimation(.keves) {
                        if on { picked.remove(template.id) } else { picked.insert(template.id) }
                    }
                } label: {
                    HStack(spacing: 12) {
                        HabitIcon(symbol: template.symbol, color: template.color.color, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(template.name)
                                .foregroundStyle(.primary)
                            if let summary = summary(template) {
                                Text(summary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        CheckMark(progress: on ? 1 : 0, color: template.color.color, size: 26)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func summary(_ template: HabitTemplate) -> String? {
        if template.isGroup { return template.children.map(\.name).formatted(.list(type: .and)) }
        switch template.kind {
        case .avoid: return String(localized: "Counts as kept unless you mark a slip")
        case .count: return String(localized: "Goal: \(template.target)")
        case .time: return String(localized: "By \(Format.clock(template.deadline))")
        case .amount: return String(localized: "Goal: \(Format.amount(template.goal, unit: template.unit))")
        case .check:
            if template.schedule.mode == .perWeek { return String(localized: "\(template.schedule.perWeek) times a week") }
            return nil
        }
    }

    private func add() {
        let chosen = Templates.all.filter { picked.contains($0.id) }
        let today = store.today
        store.change { data in
            var order = (data.topLevel.map(\.order).max() ?? -1) + 1
            for template in chosen {
                data.habits += template.habits(created: today, order: order)
                order += 1
            }
        }
        dismiss()
    }
}
