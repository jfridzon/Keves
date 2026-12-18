import SwiftUI

/// Screens can be opened directly with `-screen <name>` for screenshots.
enum LaunchScreen {
    static let name = UserDefaults.standard.string(forKey: "screen") ?? ""

    static var tab: Int {
        switch name {
        case "progress", "detail", "insights", "charts", "shifts", "hours", "shift": 1
        default: 0
        }
    }
}

struct RootView: View {
    @Environment(HabitStore.self) private var store
    @State private var tab = LaunchScreen.tab
    @State private var selectedDay: Day?
    @State private var progressHabitID: UUID?
    @Environment(\.scenePhase) private var scenePhase
    /// A timer whose start is being set, from a control or Siri.
    @State private var timerHabit: Habit?
    /// A timer whose stop time is being set, from leaving its place.
    @State private var endingTimer: TimerEnd?
    /// Counts taps on the open tab, so its screen scrolls back to the top.
    @State private var toTop = [0, 0, 0]

    /// Room under each tab's last row for the bubbles at the bottom. Set on each scroll view:
    /// an inset from outside doesn't pass through a NavigationStack to its scroll view.
    static let barRoom: CGFloat = 76

    private var activeDay: Day { selectedDay ?? store.today }
    private var isToday: Bool { activeDay == store.today }

    var body: some View {
        if ProcessInfo.processInfo.arguments.contains("-gallery") {
            WidgetGallery()
        } else {
            TabView(selection: $tab) {
                Tab("Today", systemImage: "checkmark.circle", value: 0) {
                    TodayView(selected: $selectedDay, toTop: toTop[0])
                        .toolbarVisibility(.hidden, for: .tabBar)
                }
                Tab("Progress", systemImage: "chart.xyaxis.line", value: 1) {
                    ProgressScreen(selectedHabitID: $progressHabitID, toTop: toTop[1]) { day in
                        selectedDay = (day == store.today) ? nil : day
                        withAnimation(.keves) { tab = 0 }
                    }
                    .toolbarVisibility(.hidden, for: .tabBar)
                }
            }
            .sheet(item: $timerHabit) { habit in
                TimerStartSheet(habit: habit, current: store.data.timerStart(habit.id)) { start in
                    store.change(undo: String(localized: "Timer started")) { $0.startTimer(habit.id, from: start) }
                }
            }
            .sheet(item: $endingTimer) { end in
                TimerStopSheet(habit: end.habit, start: store.data.timerStart(end.habit.id) ?? end.at, suggested: end.at) { time in
                    store.change(undo: String(localized: "Timer stopped")) { $0.stopTimer(end.habit.id, at: time) }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: TimerRoute.notification)) { _ in takeTimerRoute() }
            .task {
                takeTimerRoute()
                // Screenshots of the stop sheet: `-demo -screen stop`.
                if LaunchScreen.name == "stop", let habit = store.data.active.first(where: { store.data.timerStart($0.id) != nil }) {
                    endingTimer = TimerEnd(habit: habit, at: .now.addingTimeInterval(-4 * 60))
                }
            }
            .onOpenURL { url in
                // A tap on the timer's Live Activity while choosing its start: the ruler.
                if let id = TimerRoute.habit(in: url) { TimerRoute.request(id) }
            }
            .onChange(of: scenePhase) { _, phase in if phase == .active { takeTimerRoute() } }
            // Screenshots of the end of each screen: `-demo -bottom` opens them scrolled down.
            .defaultScrollAnchor(ProcessInfo.processInfo.arguments.contains("-bottom") ? .bottom : nil)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    UndoSlot()
                    bottomBar
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 4)
            }
        }
    }

    // MARK: Bottom bar

    /// Two Liquid Glass bubbles that split the width: the tab's own control pinned left, tabs pinned right.
    private var bottomBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                contextBubble
                // Plain glass: interactive glass would take the touch from the segments.
                tabBarBubble
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
                    .glassEffect(.regular, in: .capsule)
            }
        }
    }

    @ViewBuilder
    private var contextBubble: some View {
        switch tab {
        case 0:
            DayScrubberBar(
                weekday: store.data.dayName(activeDay),
                isToday: isToday,
                onStep: { delta in
                    let next = activeDay.advanced(by: delta)
                    guard next <= store.today else { return }
                    withAnimation(.keves) {
                        selectedDay = (next == store.today) ? nil : next
                    }
                }
            )
        default:
            Menu {
                Button("All habits") { progressHabitID = nil }
                Divider()
                ForEach(store.data.topLevel) { habit in
                    if habit.isGroup {
                        Menu {
                            Button("All in \(habit.name)") { progressHabitID = habit.id }
                            Divider()
                            ForEach(store.data.children(of: habit.id)) { child in
                                Button(child.name) { progressHabitID = child.id }
                            }
                        } label: {
                            Label(habit.name, systemImage: CustomSymbol.sfSymbolName(for: habit.symbol))
                        }
                    } else {
                        Button {
                            progressHabitID = habit.id
                        } label: {
                            Label(habit.name, systemImage: CustomSymbol.sfSymbolName(for: habit.symbol))
                        }
                    }
                }
            } label: {
                let habit = progressHabitID.flatMap { store.data.habit($0) }
                bubbleLabel(icon: habit.map { CustomSymbol.sfSymbolName(for: $0.symbol) } ?? "line.3.horizontal.decrease",
                            title: habit?.name ?? String(localized: "All habits"))
            }
            .buttonStyle(.plain)
        }
    }

    /// The selected filter's name, whole: long names wrap to a second line and shrink a little
    /// rather than being cut off.
    private func bubbleLabel(icon: String, title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
        }
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .glassBubble()
        .contentShape(.capsule)
    }

    /// Opens the start time of the timer a control or Siri asked for.
    private func takeTimerRoute() {
        if let end = TimerRoute.takeEnd(), let habit = store.data.habit(end.id), store.data.timerStart(end.id) != nil {
            withAnimation(.keves) { tab = 0 }
            endingTimer = TimerEnd(habit: habit, at: end.at)
            return
        }
        guard let id = TimerRoute.take(), let habit = store.data.timedHabit(HabitEntity(id: id, name: "", symbol: "")) else { return }
        withAnimation(.keves) { tab = 0 }
        timerHabit = habit
    }

    /// Tapping Progress while it is open goes back up: a habit to its group, a group to all habits.
    /// Tapping the open tab again scrolls it to the top and goes back up: in Progress a habit to its group, a group to
    /// all habits; in the money tab to its first page.
    private func tappedCurrentTab() {
        toTop[tab] += 1
        guard tab == 1, let id = progressHabitID else { return }
        progressHabitID = store.data.habit(id)?.parentID
    }

    private var tabItems: [(icon: String, title: String)] {
        [("checkmark.circle", String(localized: "Today")), ("chart.xyaxis.line", String(localized: "Progress"))]
    }

    /// The tabs: the system's segmented control, so sliding across them is the real Liquid Glass.
    private var tabBarBubble: some View {
        TabSegments(selection: Binding(get: { tab }, set: { new in withAnimation(.keves) { tab = new } }),
                    items: tabItems,
                    reselect: tappedCurrentTab)
            .padding(5)
            .sensoryFeedback(.selection, trigger: tab)
    }
}

extension View {
    /// One bubble of the bottom bar: half the width, system Liquid Glass that reacts to touch.
    func glassBubble() -> some View {
        frame(maxWidth: .infinity)
            .frame(height: 62)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// What the editor sheet is editing.
enum EditTarget: Identifiable {
    case new(isGroup: Bool)
    case existing(Habit)

    var id: String {
        switch self {
        case .new(let isGroup): isGroup ? "new-group" : "new"
        case .existing(let habit): habit.id.uuidString
        }
    }
}

struct TodayView: View {
    @Environment(HabitStore.self) private var store
    @Binding var selected: Day?
    @State private var editing: EditTarget?
    @State private var showsTemplates = false
    @State private var showsSettings = false
    @State private var showsPause = false
    @State private var showsReorder = false
    @State private var adjustingTimer: Habit?
    @State private var toggledGroups: Set<UUID> = []
    var toTop = 0

    init(selected: Binding<Day?> = .constant(nil), toTop: Int = 0) {
        _selected = selected
        self.toTop = toTop
    }

    private var day: Day { selected ?? store.today }
    private var isToday: Bool { day == store.today }

    private func isExpanded(_ groupID: UUID) -> Bool {
        let defaultExpanded = !store.data.settings.groupsCollapsedByDefault
        return toggledGroups.contains(groupID) ? !defaultExpanded : defaultExpanded
    }

    private func toggleGroup(_ groupID: UUID) {
        withAnimation(.keves) {
            if toggledGroups.contains(groupID) {
                toggledGroups.remove(groupID)
            } else {
                toggledGroups.insert(groupID)
            }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.data.active.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .sheet(item: $editing) { target in
                HabitEditor(target: target)
            }
            .sheet(isPresented: $showsTemplates) { TemplatesView() }
            .sheet(isPresented: $showsSettings) { SettingsView() }
            .sheet(isPresented: $showsPause) { PauseSheet() }
            .sheet(isPresented: $showsReorder) { ReorderHabitsSheet() }
            .sheet(item: $adjustingTimer) { habit in
                TimerStartSheet(habit: habit, current: store.data.timerStart(habit.id)) { start in
                    store.change(undo: String(localized: "Timer started")) { $0.startTimer(habit.id, from: start) }
                }
            }
            .onChange(of: store.data.settings.groupsCollapsedByDefault) { _, _ in
                toggledGroups.removeAll()
            }
            .task {
                switch LaunchScreen.name {
                case "settings": showsSettings = true
                case "templates": showsTemplates = true
                case "editor": if let group = store.data.groups.first { editing = .existing(group) }
                case "new": editing = .new(isGroup: false)
                case "timer": adjustingTimer = store.data.active.first(where: \.isTimed)
                default: break
                }
            }
        }
    }

    // MARK: List

    private var list: some View {
        ScrollViewReader { proxy in
        List {
            if let dayScore = store.data.dayProgress(day, today: store.today) {
                Section {
                    TodaySummaryCard(
                        score: dayScore,
                        counts: store.data.dayCounts(day, today: store.today),
                        streak: store.data.currentStreak(for: nil, today: store.today),
                        remainingShare: max(0, 1 - dayScore),
                        day: day,
                        isToday: isToday
                    )
                    .contentShape(.rect)
                    .gesture(daySwipeGesture)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
                }
                .listSectionSpacing(8)
            }

            Section {
                WeekStrip(selected: Binding(get: { day }, set: { selected = $0 == store.today ? nil : $0 }))
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
                    .listRowBackground(Color.clear)
            }
            .listSectionSpacing(8)

            if isToday, !activeTimerHabits.isEmpty {
                Section {
                    ForEach(activeTimerHabits) { item in
                        if let start = store.data.timerStart(item.id) {
                            ActiveTimerBanner(habit: item, start: start, adjust: { adjustingTimer = item }) {
                                store.change(undo: String(localized: "Timer stopped")) { $0.stopTimer(item.id) }
                            }
                            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                            .listRowBackground(Color.clear)
                        }
                    }
                }
                .listSectionSpacing(10)
            }

            if let away = store.data.settings.pauses.active(on: day) {
                Section {
                    PausedBanner(pause: away) {
                        store.change { $0.resumeAll(on: store.today) }
                    }
                }
            }

            ForEach(sections, id: \.id) { section in
                Section {
                    ForEach(section.habits) { habit in
                        let isGroup = habit.isGroup
                        HabitRow(
                            habit: habit,
                            day: day,
                            isChild: habit.parentID != nil,
                            isExpanded: isGroup ? isExpanded(habit.id) : false,
                            toggleExpand: isGroup ? { toggleGroup(habit.id) } : nil,
                            edit: { editing = .existing(store.data.habit(habit.parentID ?? habit.id) ?? habit) }
                        )
                    }
                } footer: {
                    if let footer = section.footer { Text(footer) }
                }
            }

            if !pausedHabits.isEmpty {
                Section("Paused") {
                    ForEach(pausedHabits) { habit in
                        PausedRow(habit: habit, pause: habit.pauses.active(on: day)) {
                            store.change { $0.resume(habit.id, on: store.today) }
                        }
                    }
                }
            }

            // Room to scroll the last row clear of the bubbles at the bottom.
            Color.clear
                .frame(height: RootView.barRoom - 16)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .accessibilityHidden(true)
                .id("end")
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(8)
        .contentMargins(.top, 8, for: .scrollContent)
        .scrollsToTop(on: toTop)
        .gesture(daySwipeGesture)
        .animation(.keves, value: day)
        .animation(.keves, value: store.data.log[day.key])
        .sensoryFeedback(.impact(flexibility: .soft), trigger: day)
        .task {
            // Screenshots of the end of the list: `-demo -bottom`.
            guard ProcessInfo.processInfo.arguments.contains("-bottom") else { return }
            for _ in 0..<3 {
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation { proxy.scrollTo("end", anchor: .bottom) }
            }
        }
        }
    }

    private var activeTimerHabits: [Habit] {
        store.data.active.filter { store.data.timerStart($0.id) != nil }
    }

    private var timedHabits: [Habit] {
        store.data.active.filter { $0.isTimed && store.data.timerStart($0.id) == nil }
    }

    /// Natural horizontal paging: swiping right-to-left (dx < 0) advances to the next day;
    /// swiping left-to-right (dx > 0) goes back to the previous day.
    private var daySwipeGesture: some Gesture {
        DragGesture(minimumDistance: 28, coordinateSpace: .local)
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > abs(dy) * 1.35, abs(dx) > 48 else { return }
                let next = day.advanced(by: dx < 0 ? 1 : -1)
                guard next <= store.today else { return }
                withAnimation(.keves) {
                    selected = (next == store.today) ? nil : next
                }
            }
    }

    private struct ListSection {
        let id: String
        let habits: [Habit]
        var footer: String?
    }

    /// Each group gets its own section (collapsed or expanded with its sorted children).
    /// Standalone habits in the same tier share a section.
    private var sections: [ListSection] {
        var result: [ListSection] = []
        var loose: [Habit] = []
        var looseTier: Int?
        func flush() {
            if !loose.isEmpty { result.append(ListSection(id: loose[0].id.uuidString, habits: loose)) }
            loose = []
            looseTier = nil
        }
        for habit in store.data.todayDisplayOrder(on: day, today: store.today) {
            if habit.isGroup {
                flush()
                if isExpanded(habit.id) {
                    let kids = store.data.todayChildren(of: habit.id, on: day, today: store.today)
                    result.append(ListSection(id: habit.id.uuidString, habits: [habit] + kids))
                } else {
                    result.append(ListSection(id: habit.id.uuidString, habits: [habit]))
                }
            } else {
                let tier = store.data.todayTier(habit, on: day, today: store.today)
                if let current = looseTier, current != tier { flush() }
                looseTier = tier
                loose.append(habit)
            }
        }
        flush()
        return result
    }

    /// Habits paused on their own (not by "pause everything"), so they stay findable.
    private var pausedHabits: [Habit] {
        guard store.data.settings.pauses.active(on: day) == nil else { return [] }
        return store.data.topLevel.filter { $0.pauses.contains(day) && day >= $0.created }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Settings", systemImage: "gearshape") { showsSettings = true }
        }
        ToolbarItem(placement: .principal) {
            KevesLogoLoop()
        }
        if !isToday {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Today") { withAnimation(.keves) { selected = nil } }
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("Add", systemImage: "plus") {
                Button("New Habit", systemImage: "checkmark.circle") { editing = .new(isGroup: false) }
                Button("New Group", systemImage: "square.stack") { editing = .new(isGroup: true) }
                if !timedHabits.isEmpty {
                    Menu("Start Timer", systemImage: "timer") {
                        ForEach(timedHabits) { item in
                            Button(item.name) { adjustingTimer = item }
                        }
                    }
                }
                Divider()
                Button("Suggestions", systemImage: "sparkles.rectangle.stack") { showsTemplates = true }
                Divider()
                Button("Reorder", systemImage: "arrow.up.arrow.down") { showsReorder = true }
                Button("Pause Habits", systemImage: "pause.circle") { showsPause = true }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            VStack(spacing: 16) {
                KevesIcon(size: 88, animated: true)
                Text("No habits yet")
            }
        } description: {
            Text("Start with suggestions or make your own.")
        } actions: {
            Button("Choose Suggestions") { showsTemplates = true }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            Button("New Habit") { editing = .new(isGroup: false) }
                .buttonStyle(.glass)
        }
    }
}

// MARK: Row

struct HabitRow: View {
    @Environment(HabitStore.self) private var store
    let habit: Habit
    let day: Day
    let isChild: Bool
    var isExpanded: Bool = false
    var toggleExpand: (() -> Void)? = nil
    let edit: () -> Void

    @ScaledMetric(relativeTo: .body) private var iconSize = 30
    @ScaledMetric(relativeTo: .body) private var checkSize = 30
    @State private var settingTime = false
    @State private var enteringAmount = false
    @State private var pausing = false
    @State private var choosingStart = false

    private var data: KevesData { store.data }
    private var progress: Double { data.progress(habit, on: day, today: store.today) ?? 0 }

    private struct Tick: Equatable { var day: Day; var progress: Double }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if habit.isGroup, let toggleExpand {
                    toggleExpand()
                } else if habit.kind == .amount && !habit.isGroup {
                    enteringAmount = true
                } else {
                    store.tap(habit, on: day)
                }
            } label: {
                HStack(spacing: 12) {
                    HabitIcon(symbol: habit.symbol, color: habit.tint, size: isChild ? iconSize * 0.86 : iconSize)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(habit.name)
                                .font(habit.isGroup ? .headline : .body)
                                .foregroundStyle(.primary)
                            if habit.weight > 1 && habit.parentID == nil {
                                Text("\(habit.weight)×")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(habit.tint)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(habit.tint.opacity(0.14), in: .capsule)
                            }
                            if habit.isGroup {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            }
                        }
                        // A running timer shows in the banner at the top, not here as well.
                        if let detail = data.detail(habit, on: day, today: store.today) {
                            Text(detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .contentTransition(.numericText())
                        }
                        if let quiet = quietUntil {
                            Label("Muted until \(quiet.formatted(date: .omitted, time: .shortened))", systemImage: "bell.slash")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if habit.isTimed && day == store.today && timerStart == nil {
                timerButton
            }

            Button {
                if habit.kind == .amount && !habit.isGroup {
                    enteringAmount = true
                } else {
                    store.tap(habit, on: day)
                }
            } label: {
                CheckMark(progress: progress, color: habit.tint, label: data.checkLabel(habit, on: day), size: checkSize)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(habit.isGroup ? "Toggle \(habit.name)" : "Mark \(habit.name)")
        }
        .padding(.leading, isChild ? 10 : 0)
        // A light tap when a habit is completed, a tick for partial steps,
        // and nothing when the row only changed because you moved to another day.
        .sensoryFeedback(trigger: Tick(day: day, progress: progress)) { old, new in
            guard old.day == new.day, new.progress != old.progress else { return nil }
            return new.progress >= 1 && old.progress < 1 ? .impact(weight: .light, intensity: 0.6) : .selection
        }
        .contextMenu { menu }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            leadingSwipeActions
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Edit", systemImage: "pencil", action: edit).tint(.gray)
        }
        .sheet(isPresented: $settingTime) {
            TimeSheet(habit: habit, day: day)
                .presentationDetents([.height(320)])
        }
        .sheet(isPresented: $enteringAmount) {
            if habit.isTimed {
                HoursView(habitID: habit.id, start: day)
            } else {
                AmountSheet(habit: habit, day: day)
                    .presentationDetents([.height(300)])
            }
        }
        .sheet(isPresented: $pausing) { PauseSheet(selected: [habit.id]) }
        .sheet(isPresented: $choosingStart) {
            TimerStartSheet(habit: habit, current: timerStart) { start in
                store.change(undo: String(localized: "Timer started")) { $0.startTimer(habit.id, from: start) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(habit.name)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint(habit.isGroup ? "Tap to expand or collapse" : habit.kind == .count ? "Adds one" : habit.kind == .amount ? "Enter an amount" : "Toggles done")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Edit", edit)
    }

    @ViewBuilder
    private var leadingSwipeActions: some View {
        if !habit.isGroup {
            switch habit.kind {
            case .check:
                let partial = data.isPartial(habit.id, on: day)
                Button(partial ? "Not Partly Done" : "Partly Done", systemImage: "circle.lefthalf.filled") {
                    store.change(on: day) { $0.setPartial(habit.id, on: day, !partial) }
                }
                .tint(.orange)
            case .count:
                let n = Int(data.entry(habit.id, on: day)?.value ?? 0)
                Button("Add One", systemImage: "plus") {
                    store.change(on: day) { $0.setCount(habit.id, on: day, to: n + 1) }
                }
                .tint(habit.tint)
            case .time:
                Button("Set Time", systemImage: "clock") { settingTime = true }
                    .tint(habit.tint)
            case .amount:
                Button("+\(Format.amount(habit.step, unit: ""))", systemImage: "plus") {
                    let current = data.entry(habit.id, on: day)?.value ?? 0
                    store.change(on: day) { $0.setAmount(habit.id, on: day, to: current + habit.step) }
                }
                .tint(habit.tint)
            case .avoid:
                EmptyView()
            }
        }
    }

    private var timerStart: Date? { day == store.today ? data.timerStart(habit.id) : nil }

    private var quietUntil: Date? {
        guard let q = data.habit(habit.id)?.quietUntil, q > store.now, day == store.today else { return nil }
        return q
    }

    /// Opens when it started (Now by default) and starts from there; stops if running.
    private var timerButton: some View {
        let running = timerStart != nil
        return Button {
            if running { store.change(undo: String(localized: "Timer stopped")) { $0.stopTimer(habit.id) } } else { choosingStart = true }
        } label: {
            Image(systemName: running ? "stop.fill" : "play.fill")
                .font(.system(size: checkSize * 0.36, weight: .semibold))
                .foregroundStyle(running ? .white : habit.tint)
                .frame(width: checkSize, height: checkSize)
                .background(Circle().fill(running ? habit.tint : habit.tint.opacity(0.14)))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(running ? "Stop Timer" : "Start Timer")
    }

    private var accessibilityValue: String {
        let state = data.isComplete(habit, on: day, today: store.today) ? String(localized: "Done") : String(localized: "Not done")
        return [state, data.detail(habit, on: day, today: store.today)].compactMap { $0 }.joined(separator: ", ")
    }

    @ViewBuilder
    private var menu: some View {
        if habit.kind == .count && !habit.isGroup {
            let n = Int(data.entry(habit.id, on: day)?.value ?? 0)
            Button("Add One", systemImage: "plus") { store.change(on: day) { $0.setCount(habit.id, on: day, to: n + 1) } }
            Button("Remove One", systemImage: "minus") { store.change(on: day) { $0.setCount(habit.id, on: day, to: max(n - 1, 0)) } }
                .disabled(n == 0)
        }
        if habit.kind == .time && !habit.isGroup {
            Button("Set Time", systemImage: "clock") { settingTime = true }
        }
        if habit.kind == .check && !habit.isGroup {
            let partial = data.isPartial(habit.id, on: day)
            Button(partial ? "Not Partly Done" : "Partly Done", systemImage: "circle.lefthalf.filled") {
                store.change(on: day) { $0.setPartial(habit.id, on: day, !partial) }
            }
        }
        if habit.isTimed && day == store.today {
            if timerStart != nil {
                Button("Stop Timer", systemImage: "stop") { store.change(undo: String(localized: "Timer stopped")) { $0.stopTimer(habit.id) } }
                Button("Change Start…", systemImage: "clock.arrow.circlepath") { choosingStart = true }
                Button("Discard Timer", systemImage: "xmark", role: .destructive) { store.change(undo: String(localized: "Timer discarded")) { $0.cancelTimer(habit.id) } }
            } else {
                Button("Start Timer…", systemImage: "play") { choosingStart = true }
                Button("Start Now", systemImage: "play.fill") { store.change(undo: String(localized: "Timer started")) { $0.startTimer(habit.id) } }
            }
        }
        if habit.isGroup && day == store.today {
            Button("Show on Lock Screen", systemImage: "rectangle.badge.checkmark") {
                try? RoutineActivity.start(groupID: habit.id, data: data)
            }
        }
        Button("Edit", systemImage: "pencil", action: edit)
        if habit.parentID == nil && day == store.today {
            if quietUntil != nil {
                Button("Unmute", systemImage: "bell") { store.change { $0.resumeNow(habit.id) } }
            }
            Button("Pause…", systemImage: "pause.circle") { pausing = true }
        }
        if data.entry(habit.id, on: day) != nil || (habit.isGroup && progress > 0) {
            Button("Clear", systemImage: "arrow.uturn.backward", role: .destructive) {
                store.change(on: day) { $0.setDone(habit.id, on: day, done: habit.kind == .avoid) }
            }
        }
    }
}

/// Type a number for an amount habit, like hours studied.
private struct AmountSheet: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let habit: Habit
    let day: Day
    @State private var value = 0.0
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("0", value: $value, format: .number.precision(.fractionLength(0...2)))
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .font(.system(size: 56, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.trailing)
                        .fixedSize()
                    if !habit.unit.isEmpty {
                        Text(habit.unit)
                            .font(.title2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 12) {
                    Button("−\(Format.amount(habit.step, unit: ""))") { value = max(value - habit.step, 0) }
                    Button("+\(Format.amount(habit.step, unit: ""))") { value += habit.step }
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                if habit.goal > 0 {
                    Text("Goal: \(Format.amount(habit.goal, unit: habit.unit))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(habit.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        store.change(on: day) { $0.setAmount(habit.id, on: day, to: value) }
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            value = store.data.entry(habit.id, on: day)?.value ?? 0
            focused = value == 0
        }
    }
}

/// Shown when everything is paused.
private struct PausedBanner: View {
    let pause: Pause
    let resume: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "pause.circle.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text("All habits paused")
                    .font(.headline)
                Text(pause.untilText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Resume", action: resume)
                .buttonStyle(.glass)
        }
    }
}

private struct PausedRow: View {
    let habit: Habit
    let pause: Pause?
    let resume: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            HabitIcon(symbol: habit.symbol, color: .secondary, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(habit.name)
                    .foregroundStyle(.secondary)
                if let pause {
                    Text(pause.untilText)
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            Button("Resume", action: resume)
                .buttonStyle(.borderless)
        }
    }
}

extension Pause {
    var untilText: String {
        guard let end else { return String(localized: "Until you resume") }
        return String(localized: "Until \(end.noon().formatted(.dateTime.month(.abbreviated).day()))")
    }
}

/// Pick the exact time for a habit like "wake up by 6:30".
private struct TimeSheet: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let habit: Habit
    let day: Day
    @State private var time = Date.now

    var body: some View {
        NavigationStack {
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .navigationTitle(habit.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) {
                            store.change(on: day) { $0.setTime(habit.id, on: day, to: resolved) }
                            dismiss()
                        }
                    }
                }
        }
        .onAppear {
            if let logged = store.data.entry(habit.id, on: day)?.time { time = logged }
        }
    }

    /// Places the chosen clock time on the right calendar date for this day.
    private var resolved: Date {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let dayStart = store.data.settings.dayStart
        return day.start(dayStart: dayStart).addingTimeInterval(TimeInterval(Day.offset(ofClock: minutes, dayStart: dayStart) * 60))
    }
}

// MARK: Week strip

/// The week around the selected day. Swipe for earlier weeks; tap a day to fill it in.
struct WeekStrip: View {
    @Environment(HabitStore.self) private var store
    @Binding var selected: Day
    @State private var week: Int?

    private let weeksBack = 52
    private var firstWeekday: Int { Calendar.current.firstWeekday }
    private var currentWeek: Day { store.today.startOfWeek(firstWeekday: firstWeekday) }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(-weeksBack...0, id: \.self) { offset in
                    let start = currentWeek.advanced(by: offset * 7)
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            DayButton(day: start.advanced(by: i), selected: $selected)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, 16)
                    .containerRelativeFrame(.horizontal)
                    .id(offset)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $week)
        .onAppear { week = weekOffset(of: selected) }
        .onChange(of: selected) { _, day in
            let target = weekOffset(of: day)
            if week != target { withAnimation(.keves) { week = target } }
        }
    }

    private func weekOffset(of day: Day) -> Int {
        currentWeek.distance(to: day.startOfWeek(firstWeekday: firstWeekday)) / 7
    }
}

private struct DayButton: View {
    @Environment(HabitStore.self) private var store
    let day: Day
    @Binding var selected: Day
    @ScaledMetric(relativeTo: .body) private var size = 36

    private var isFuture: Bool { day > store.today }
    private var isSelected: Bool { day == selected }

    var body: some View {
        Button {
            withAnimation(.keves) { selected = day }
        } label: {
            VStack(spacing: 6) {
                Text(day.noon().formatted(.dateTime.weekday(.narrow)))
                    .font(.caption2.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                ZStack {
                    if !isFuture, let p = store.data.dayProgress(day, today: store.today) {
                        if p >= 1 - 1e-9 {
                            Circle()
                                .fill(Color.accentColor.opacity(0.14))
                                .padding(2)
                        }
                        ProgressRing(progress: p, color: .accentColor, lineWidth: 2.5)
                    }
                    Text(day.components.day, format: .number)
                        .font(.subheadline.weight(isSelected || day == store.today ? .bold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(isFuture ? AnyShapeStyle(.tertiary) : (isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary)))
                }
                .frame(width: size, height: size)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.opacity(0.20))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityLabel(day.noon().formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: Summary, Active Timers & Reorder

private struct TodaySummaryCard: View {
    let score: Double
    let counts: (groups: (done: Int, total: Int), habits: (done: Int, total: Int))
    let streak: Int
    let remainingShare: Double
    let day: Day
    let isToday: Bool

    private var isPerfect: Bool { score >= 1 - 1e-9 }

    private struct Perfect: Equatable { var day: Day; var on: Bool }

    /// "▣ 2/4": a small symbol, then done of total, green once all are done.
    private func count(_ value: (done: Int, total: Int), symbol: String, label: LocalizedStringResource) -> some View {
        let all = value.total > 0 && value.done == value.total
        return HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.caption2)
                .foregroundStyle(all ? Color.accentColor : .secondary)
            Text(verbatim: "\(value.done)/\(value.total)")
                .monospacedDigit()
                .foregroundStyle(all ? Color.accentColor : .secondary)
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(value.done) of \(value.total) \(String(localized: label))"))
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Format.percent(score))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if isPerfect {
                        Label("Perfect", systemImage: "checkmark.seal.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    } else if remainingShare > 0.005 {
                        Text("· \(Format.percent(remainingShare)) left")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 8) {
                    if counts.groups.total > 0 {
                        count(counts.groups, symbol: "square.stack.fill", label: "groups")
                    }
                    count(counts.habits, symbol: "checkmark.circle.fill", label: "habits")
                    if isToday && streak > 0 {
                        Text("·").foregroundStyle(.tertiary)
                        Label("\(streak)d", systemImage: "flame.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .font(.caption.weight(.medium))
            }

            Spacer(minLength: 8)

            ProgressRing(progress: score, color: .accentColor, lineWidth: 4)
                .frame(width: 34, height: 34)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: 20, style: .continuous))
        // Once, when the day you're on reaches 100%. Browsing to a perfect day stays quiet.
        .sensoryFeedback(trigger: Perfect(day: day, on: isPerfect)) { old, new in
            old.day == new.day && new.on && !old.on ? .success : nil
        }
    }
}

private struct ActiveTimerBanner: View {
    let habit: Habit
    let start: Date
    /// Opens the start time, for time spent before the timer was turned on.
    let adjust: () -> Void
    let stop: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: adjust) {
                HStack(spacing: 12) {
                    HabitIcon(symbol: habit.symbol, color: habit.tint, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(habit.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        HStack(spacing: 4) {
                            Image(systemName: "timer")
                            Text(start, style: .timer).monospacedDigit()
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(habit.tint)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Changes when the timer started")
            Spacer()
            Button(action: stop) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(habit.tint))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop Timer")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular.tint(habit.tint.opacity(0.16)), in: .rect(cornerRadius: 18, style: .continuous))
    }
}

private struct ReorderHabitsSheet: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var items: [Habit] = []

    var body: some View {
        NavigationStack {
            List {
                if store.data.settings.ordersByTime {
                    Section {
                        Toggle("Order Today by Time", isOn: Binding(
                            get: { store.data.settings.ordersByTime },
                            set: { on in store.change(undo: nil) { $0.settings.ordersByTime = on } }
                        ))
                    } footer: {
                        Text("Turn off “Order Today by Time” so Today uses your custom order below.")
                    }
                }
                Section("Order") {
                    ForEach(items) { habit in
                        HStack(spacing: 12) {
                            HabitIcon(symbol: habit.symbol, color: habit.tint, size: 28)
                            Text(habit.name)
                            Spacer()
                            if habit.weight > 1 {
                                Text("\(habit.weight)×")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onMove { from, to in
                        items.move(fromOffsets: from, toOffset: to)
                        let ids = items.map(\.id)
                        store.change { $0.reorder(parent: nil, ids: ids) }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .onAppear { items = store.data.topLevel }
        }
    }
}

/// The whole bubble is one swipe surface: swipe right for the day before, left for the
/// day after. The chevrons only hint at the gesture; the date follows the finger a little.
private struct DayScrubberBar: View {
    let weekday: String
    let isToday: Bool
    let onStep: (Int) -> Void
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "chevron.compact.left")
            Text(weekday)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .offset(x: drag)
            .contentTransition(.numericText())
            Image(systemName: "chevron.compact.right")
                .opacity(isToday ? 0.3 : 1)
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, 16)
        .glassBubble()
        .contentShape(.capsule)
        .gesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .local)
                .updating($drag) { value, state, _ in
                    let dx = value.translation.width
                    // Resist past today, and never travel far: it's a hint, not a carousel.
                    let limit: CGFloat = isToday && dx < 0 ? 6 : 22
                    state = max(-limit, min(limit, dx * 0.4))
                }
                .onEnded { value in
                    let dx = value.predictedEndTranslation.width
                    guard abs(dx) > 30 else { return }
                    onStep(dx < 0 ? 1 : -1)
                }
        )
        .animation(.keves, value: drag)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Swipe to change the day")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(1)
            case .decrement: onStep(-1)
            @unknown default: break
            }
        }
    }
}
