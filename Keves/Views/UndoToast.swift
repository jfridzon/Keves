import SwiftUI

extension View {
    /// After any change, a small bar at the bottom says what changed, with Undo, for a few seconds.
    func undoToast(bottom: CGFloat = 12) -> some View {
        modifier(UndoToastModifier(bottom: bottom))
    }
}

private struct UndoToastModifier: ViewModifier {
    let bottom: CGFloat

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            UndoSlot().padding(.bottom, bottom)
        }
    }
}

/// The Undo bar while there is something to undo, gone after a few seconds.
struct UndoSlot: View {
    @Environment(HabitStore.self) private var store

    var body: some View {
        ZStack {
            if let step = store.undoStep {
                UndoBar(label: step.label) {
                    withAnimation(.keves) { store.undo() }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(step.id)
                .task(id: step.id) {
                    try? await Task.sleep(for: .seconds(4))
                    withAnimation(.keves) { store.dismissUndo(step.id) }
                }
            }
        }
        .animation(.keves, value: store.undoStep?.id)
    }
}

private struct UndoBar: View {
    let label: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.keves)
            Text(label)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Button(action: undo) {
                Text("Undo")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.keves)
                    .padding(.horizontal, 6)
                    .frame(minHeight: 32)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
    }
}
