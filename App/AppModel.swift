import SwiftUI
import AppKit
import WidgetKit
import Observation

enum ViewMode: Int, CaseIterable, Identifiable {
    case day = 1, three = 3, week = 7
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .day: return "Day"
        case .three: return "3 Days"
        case .week: return "Week"
        }
    }
}

struct EditorState: Identifiable {
    let id = UUID()
    var task: TaskItem
    var isNew: Bool
    /// The occurrence day that was opened (matters for repeating tasks).
    var day: String
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let body: String
}

enum DeleteScope { case one, future, all }

@Observable
final class AppModel {
    static let shared = AppModel()

    var tasks: [TaskItem] = []
    var selected: String = Day.today
    var mode: ViewMode = .week
    var editor: EditorState? = nil
    var quickAddOpen = false
    var weeklySummaryOpen = false
    var toast: Toast? = nil

    @ObservationIgnored private var lastWrite: Date? = nil
    @ObservationIgnored private var watcher: Timer? = nil
    @ObservationIgnored private var toastTimer: Timer? = nil

    init() {
        tasks = TaskStore.shared.load()
        lastWrite = TaskStore.shared.modifiedAt
        // Pick up ticks made from widgets or notifications.
        watcher = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.reloadIfChanged()
        }
    }

    // MARK: Derived

    var today: String { Day.today }

    var visibleDays: [String] {
        switch mode {
        case .day: return [selected]
        case .three: return (0..<3).map { Day.add(selected, $0) }
        case .week:
            let s = Day.startOfWeek(selected)
            return (0..<7).map { Day.add(s, $0) }
        }
    }

    func occurrences(on day: String) -> [Occurrence] { TaskOps.occurrences(tasks, on: day) }

    var streak: StreakInfo { Streak.compute(tasks) }

    func weeklySummary(for day: String? = nil) -> WeeklySummary {
        WeeklySummary.compute(tasks, weekStart: day ?? selected, today: today)
    }

    /// Unticked one-off tasks from the past week the user hasn't dealt with.
    var carryOver: [TaskItem] {
        let t = today, floor = Day.add(t, -7)
        return tasks.filter {
            $0.repeatRule == .never && $0.date < t && $0.date >= floor && !$0.isDone(on: $0.date) && !$0.carryDismissed
        }
    }

    var monthTitle: (String, String) {
        (Day.format(selected, "MMMM"), Day.format(selected, "yyyy"))
    }

    // MARK: Persistence

    func persist() {
        TaskStore.shared.save(tasks)
        lastWrite = TaskStore.shared.modifiedAt
        AppModel.refreshWidgets()
        Notifier.reschedule(tasks)
    }

    /// macOS sometimes drops or delays a reload request, so ask twice.
    static func refreshWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func reloadIfChanged() {
        let m = TaskStore.shared.modifiedAt
        if m != nil && m != lastWrite {
            lastWrite = m
            tasks = TaskStore.shared.load()
            Notifier.reschedule(tasks)
            AppModel.refreshWidgets() // e.g. Claude changed tasks via MCP
        }
    }

    /// Replace everything (used by the Claude connector through LocalServer).
    func replaceAll(_ newTasks: [TaskItem]) {
        tasks = newTasks
        persist()
    }

    // MARK: Navigation

    func goToday() { selected = today }

    func step(_ dir: Int) { selected = Day.add(selected, dir * mode.rawValue) }

    // MARK: Ticking

    func toggle(_ occ: Occurrence) { setDone(occ.task.id, day: occ.day, toggle: true) }

    func markDone(_ id: UUID, day: String) { setDone(id, day: day, toggle: false) }

    private func setDone(_ id: UUID, day: String, toggle: Bool) {
        guard let t = tasks.first(where: { $0.id == id }) else { return }
        let wasDone = t.isDone(on: day)
        if !toggle && wasDone { return }
        TaskOps.toggle(&tasks, id: id, day: day)
        persist()
        if !wasDone && TaskOps.allDone(tasks, on: day) {
            if day == today {
                let n = streak.current
                showToast(Toast(title: "All done today", body: "\(n)-day streak. See you tomorrow."))
                if !NSApp.isActive { Notifier.postAllDone(streak: n) }
            } else {
                let count = occurrences(on: day).count
                showToast(Toast(title: "All done for \(Day.format(day, "EEEE d"))", body: "\(count) of \(count) tasks ticked"))
            }
        }
    }

    func showToast(_ t: Toast) {
        withAnimation(.spring(duration: 0.3)) { toast = t }
        toastTimer?.invalidate()
        toastTimer = Timer.scheduledTimer(withTimeInterval: 3.2, repeats: false) { [weak self] _ in
            withAnimation(.easeOut(duration: 0.25)) { self?.toast = nil }
        }
    }

    // MARK: Create / edit / delete

    var defaultDuration: Int {
        let v = UserDefaults.standard.integer(forKey: "defaultDuration")
        return v > 0 ? v : 60
    }

    func newTask(day: String? = nil, start: Int? = nil) {
        let d = day ?? selected
        var s = 9 * 60
        if let start { s = start } else if d == today { s = min(((Day.nowMinutes / 30) + 1) * 30, 23 * 60) }
        let t = TaskItem(title: "", date: d, start: s, duration: defaultDuration, color: "blue")
        editor = EditorState(task: t, isNew: true, day: d)
    }

    func edit(_ occ: Occurrence) {
        editor = EditorState(task: occ.task, isNew: false, day: occ.day)
    }

    func save(_ task: TaskItem) {
        var t = task
        t.title = t.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.title.isEmpty { t.title = "Untitled" }
        t.updatedAt = Date()
        if let i = tasks.firstIndex(where: { $0.id == t.id }) { tasks[i] = t } else { tasks.append(t) }
        persist()
    }

    func setSubtasks(_ id: UUID, _ subs: [Subtask]) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].subtasks = subs.isEmpty ? nil : subs
        tasks[i].updatedAt = Date()
        persist()
    }

    func delete(_ task: TaskItem, day: String, scope: DeleteScope) {
        guard let i = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        switch scope {
        case .all:
            tasks.remove(at: i)
        case .one:
            if tasks[i].repeatRule == .never { tasks.remove(at: i) } else { tasks[i].skipDates.append(day) }
        case .future:
            if day <= tasks[i].date { tasks.remove(at: i) } else { tasks[i].endDate = Day.add(day, -1) }
        }
        persist()
    }

    /// Drag on the grid. Repeating tasks move as a whole series.
    func move(_ occ: Occurrence, byMinutes dm: Int, byDays dd: Int) {
        guard let i = tasks.firstIndex(where: { $0.id == occ.task.id }), let s = tasks[i].start else { return }
        if dm == 0 && dd == 0 { return }
        let ns = max(0, min(24 * 60 - 15, s + dm))
        tasks[i].start = ns
        if dd != 0 && tasks[i].repeatRule == .never {
            tasks[i].date = Day.add(tasks[i].date, dd)
            tasks[i].doneDates = tasks[i].doneDates.map { Day.add($0, dd) }
        }
        tasks[i].updatedAt = Date()
        persist()
    }

    func resize(_ occ: Occurrence, to minutes: Int) {
        guard let i = tasks.firstIndex(where: { $0.id == occ.task.id }) else { return }
        tasks[i].duration = max(15, min(12 * 60, minutes))
        tasks[i].updatedAt = Date()
        persist()
    }

    func moveToTomorrow(_ occ: Occurrence) {
        guard let i = tasks.firstIndex(where: { $0.id == occ.task.id }) else { return }
        if tasks[i].repeatRule == .never {
            tasks[i].date = Day.add(occ.day, 1)
            tasks[i].doneDates = []
        } else {
            // Skip this one; the series continues tomorrow anyway.
            tasks[i].skipDates.append(occ.day)
        }
        persist()
    }

    // MARK: Carry-over

    func moveCarryOverToToday() {
        let ids = Set(carryOver.map(\.id))
        for i in tasks.indices where ids.contains(tasks[i].id) {
            tasks[i].date = today
        }
        persist()
    }

    func dismissCarryOver() {
        let ids = Set(carryOver.map(\.id))
        for i in tasks.indices where ids.contains(tasks[i].id) {
            tasks[i].carryDismissed = true
        }
        persist()
    }

    // MARK: Quick add

    func quickAdd(_ text: String) {
        let d = QuickParse.parse(text, base: today)
        guard !d.title.isEmpty else { return }
        let t = TaskItem(title: d.title, date: d.day, start: d.start, duration: d.duration ?? defaultDuration,
                         color: d.color ?? "blue", repeatRule: d.repeatRule)
        tasks.append(t)
        persist()
        selected = d.day
        showToast(Toast(title: "Added", body: "\(t.title) · \(Day.format(d.day, "EEE d MMM"))"))
    }

    // MARK: Sample data

    func addSampleWeek() {
        let s = Day.startOfWeek(today)
        func add(_ off: Int, _ start: Int?, _ dur: Int, _ title: String, _ color: String, _ rep: RepeatRule = .never) {
            tasks.append(TaskItem(title: title, date: Day.add(s, off), start: start, duration: dur, color: color, repeatRule: rep))
        }
        add(0, 450, 45, "Morning run", "green", .weekdays)
        add(0, 540, 120, "Deep work", "blue", .weekdays)
        add(0, 750, 60, "Lunch", "orange", .daily)
        add(0, 1110, 30, "German practice", "teal", .daily)
        add(1, 900, 30, "Groceries", "yellow")
        add(2, 660, 60, "Design review", "purple")
        add(3, 960, 60, "Dentist", "red")
        add(4, 900, 60, "Weekly review", "yellow")
        add(5, 600, 90, "Farmers market", "orange")
        add(6, 1080, 45, "Plan the week", "purple")
        add(0, nil, 30, "Call the bank", "graphite")
        persist()
    }
}
