import SwiftUI
import WidgetKit

/// Renders the real widget views at their iPhone sizes on a plain backdrop.
/// Launched with `-demo -gallery` to make README images. Not reachable in normal use.
struct WidgetGallery: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let data = store.data
        let today = store.today
        let morning = data.groups.first
        ScrollView {
            VStack(spacing: 22) {
                if ProcessInfo.processInfo.arguments.contains("-timer"),
                   let habit = data.active.first(where: \.isTimed) ?? data.active.first(where: { !$0.isGroup }) {
                    timerPreviews(habit)
                }
                HStack(spacing: 22) {
                    tile(170, 170) { GridWidgetView(data: data, habit: morning, today: today, family: .systemSmall) }
                    tile(170, 170) { TodayWidgetView(data: data, habit: data.topLevel.first { !$0.isGroup && $0.kind == .avoid }, today: today, family: .systemSmall) }
                }
                tile(364, 170) { TodayWidgetView(data: data, habit: morning, today: today, family: .systemMedium) }
                tile(364, 170) { GridWidgetView(data: data, habit: nil, today: today, family: .systemMedium) }
                tile(364, 382) { GridWidgetView(data: data, habit: nil, today: today, family: .systemLarge) }
                HStack(spacing: 16) {
                    lock(76, 76) { GridWidgetView(data: data, habit: morning, today: today, family: .accessoryCircular) }
                    lock(172, 76) { TodayWidgetView(data: data, habit: morning, today: today, family: .accessoryRectangular) }
                }
                HStack(spacing: 16) {
                    lock(172, 76) { GridWidgetView(data: data, habit: morning, today: today, family: .accessoryRectangular) }
                    lock(76, 76) { TodayWidgetView(data: data, habit: nil, today: today, family: .accessoryCircular) }
                }
                if let morning {
                    RoutineLockScreenView(
                        attributes: RoutineAttributes(groupID: morning.id, name: morning.name, symbol: morning.symbol,
                                                      color: morning.color, day: today.key),
                        state: RoutineActivity.state(for: morning, data: data, day: today, today: today))
                        .frame(width: 364)
                        .background(.regularMaterial, in: .rect(cornerRadius: 24, style: .continuous))
                }
            }
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
        }
        .background(backdrop)
    }

    /// The timer's Live Activity on the Lock Screen: choosing its start, then running.
    @ViewBuilder
    private func timerPreviews(_ habit: Habit) -> some View {
        let now = Date.now
        let attributes = TimerAttributes(habitID: habit.id, name: habit.name, symbol: habit.symbol, color: habit.color, start: now)
        ForEach([0, 40], id: \.self) { minutes in
            TimerLockScreenView(attributes: attributes, state: .init(running: false, minutesAgo: minutes, pickedAt: now))
                .frame(width: 364)
                .background(.black.opacity(0.75), in: .rect(cornerRadius: 24, style: .continuous))
                .environment(\.colorScheme, .dark)
        }
        TimerLockScreenView(attributes: attributes, state: .init(running: true, start: now.addingTimeInterval(-2400)))
            .frame(width: 364)
            .background(.black.opacity(0.75), in: .rect(cornerRadius: 24, style: .continuous))
            .environment(\.colorScheme, .dark)
    }

    private var backdrop: some View {
        LinearGradient(colors: scheme == .dark ? [Color(white: 0.16), Color(white: 0.06)] : [Color(red: 0.86, green: 0.89, blue: 0.95), Color(red: 0.95, green: 0.93, blue: 0.90)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }

    private func tile<V: View>(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ content: () -> V) -> some View {
        content()
            .padding(16)
            .frame(width: w, height: h)
            .background(Color(uiColor: .systemBackground), in: .rect(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private func lock<V: View>(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ content: () -> V) -> some View {
        content()
            .frame(width: w, height: h)
            .foregroundStyle(.primary)
            .padding(6)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: 18, style: .continuous))
    }
}
