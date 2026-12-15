import SwiftUI

/// When a timer started, for time already spent before it was turned on. Minutes ago and
/// the clock time sit side by side and move together: slide the ruler or type the minutes,
/// or tap the time to turn its wheel. The timer keeps going from there.
struct TimerStartSheet: View {
    let habit: Habit
    /// The running timer's start, or nil to start a new one.
    let current: Date?
    /// When the last shift ended, if today: the start can't go back past it.
    var lastStop: Date? = nil
    let save: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var start: Date
    @State private var minute: Int?
    @State private var typed: String
    @State private var turningClock = false
    @FocusState private var typing: Bool

    static let maxMinutes = 12 * 60

    init(habit: Habit, current: Date?, lastStop: Date? = nil, save: @escaping (Date) -> Void) {
        self.habit = habit
        self.current = current
        self.lastStop = lastStop
        self.save = save
        let start = current ?? .now
        let minutes = Self.minutes(since: start)
        _start = State(initialValue: start)
        _minute = State(initialValue: minutes)
        _typed = State(initialValue: String(minutes))
    }

    static func minutes(since start: Date, now: Date = .now) -> Int {
        min(max(Int(now.timeIntervalSince(start) / 60), 0), maxMinutes)
    }

    private var earliest: Date {
        max(Date.now.addingTimeInterval(-Double(Self.maxMinutes) * 60), min(lastStop ?? .distantPast, .now))
    }

    private var range: ClosedRange<Date> { earliest...Date.now }

    /// The most minutes back the ruler goes: to the end of the last shift.
    private var limit: Int { Self.minutes(since: earliest) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    tile("How long ago", selected: !turningClock) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            TextField("0", text: $typed)
                                .keyboardType(.numberPad)
                                .focused($typing)
                                .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(habit.tint)
                                .fixedSize()
                            Text("min")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    } tap: {
                        withAnimation(.snappy) { turningClock = false }
                        typing = true
                    }
                    tile("Since", selected: turningClock) {
                        Text(start, format: .dateTime.hour().minute())
                            .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(habit.tint)
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    } tap: {
                        typing = false
                        withAnimation(.snappy) { turningClock = true }
                    }
                }

                if let lastStop {
                    Label("Last shift ended at \(lastStop.formatted(date: .omitted, time: .shortened))",
                          systemImage: "arrow.uturn.backward")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }

                ZStack {
                    if turningClock {
                        DatePicker("Started at", selection: $start, in: range, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.wheel)
                            .labelsHidden()
                            .transition(.blurReplace)
                    } else {
                        MinuteRuler(minute: $minute, range: 0...limit, tint: habit.tint)
                            .frame(height: 84)
                            .transition(.blurReplace)
                    }
                }
                .frame(height: 150)
                .clipped()

                Button {
                    save(minute == 0 && current == nil ? .now : min(start, .now))
                    dismiss()
                } label: {
                    Text(current == nil ? "Start Timer" : "Save")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .tint(habit.tint)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .navigationTitle(habit.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { typing = false }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.height(lastStop == nil ? 400 : 428)])
        .presentationDragIndicator(.visible)
        // Minutes and the clock move together. Each only writes when the other is off by a
        // whole minute, so an exact time like 4:40 stays 4:40.
        .onChange(of: minute) { _, new in
            let new = new ?? 0
            if !typing, typed != String(new) { typed = String(new) }
            guard new != Self.minutes(since: start) else { return }
            withAnimation(.snappy) { start = .now.addingTimeInterval(-Double(new) * 60) }
        }
        .onChange(of: start) { _, new in
            let minutes = Self.minutes(since: new)
            if minutes != minute { withAnimation(.snappy) { minute = minutes } }
        }
        .onChange(of: typed) { _, new in
            let digits = String(new.filter(\.isNumber).prefix(3))
            if digits != new { typed = digits; return }
            let minutes = min(Int(digits) ?? 0, limit)
            if minutes != minute { minute = minutes }
        }
        .onChange(of: typing) { _, now in
            if !now { typed = String(minute ?? 0) }
        }
        .sensoryFeedback(.selection, trigger: turningClock)
    }

    /// One of the two values: its name small, the value large. The one being changed is outlined.
    private func tile<Content: View>(_ label: LocalizedStringKey, selected: Bool,
                                     @ViewBuilder content: () -> Content,
                                     tap: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(habit.tint.opacity(selected ? 0.9 : 0), lineWidth: 2)
        }
        .contentShape(.rect)
        .onTapGesture(perform: tap)
        .animation(.snappy, value: selected)
    }
}

/// Minutes on a ruler that scrolls under a fixed pointer, like the system timer: a light
/// tick at every minute and a firmer one every five.
struct MinuteRuler: View {
    @Binding var minute: Int?
    let range: ClosedRange<Int>
    let tint: Color

    private let step: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(Array(range), id: \.self) { m in
                            tick(m)
                                .frame(width: step)
                                .id(m)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $minute, anchor: .center)
                // Room on both sides, so 0 and the last minute can sit under the pointer.
                .contentMargins(.horizontal, max((proxy.size.width - step) / 2, 0), for: .scrollContent)
                .task {
                    // The first layout ignores the starting position, so go there once it exists.
                    await Task.yield()
                    if let minute { reader.scrollTo(minute, anchor: .center) }
                }
            }
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                       .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
            .overlay(alignment: .bottom) {
                Image(systemName: "arrowtriangle.up.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(tint)
            }
        }
        .sensoryFeedback(trigger: minute) { _, new in
            (new ?? 0) % 5 == 0 ? .impact(weight: .medium, intensity: 0.9) : .selection
        }
        .accessibilityElement()
        .accessibilityLabel("Minutes ago")
        .accessibilityValue(Format.minutes(minute ?? 0))
        .accessibilityAdjustableAction { direction in
            let m = minute ?? 0
            switch direction {
            case .increment: minute = min(m + 1, range.upperBound)
            case .decrement: minute = max(m - 1, range.lowerBound)
            @unknown default: break
            }
        }
    }

    private func tick(_ m: Int) -> some View {
        let major = m % 5 == 0
        let selected = m == minute
        return VStack(spacing: 6) {
            Text(verbatim: "\(m)")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .fixedSize()
                .foregroundStyle(major ? tint.opacity(selected ? 1 : 0.8) : .clear)
                .frame(height: 16)
            Capsule()
                .fill(tint.opacity(selected ? 1 : major ? 0.85 : 0.4))
                .frame(width: selected ? 3 : 2, height: major || selected ? 36 : 24)
            Spacer(minLength: 0)
        }
    }
}

