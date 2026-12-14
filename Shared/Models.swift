import Foundation

// MARK: - Day keys ("yyyy-MM-dd"), Monday-first weeks

enum Day {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = .current
        return c
    }()

    static func key(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func date(_ k: String) -> Date {
        let p = k.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return Date() }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) ?? Date()
    }

    static func add(_ k: String, _ n: Int) -> String {
        key(cal.date(byAdding: .day, value: n, to: date(k)) ?? Date())
    }

    static var today: String { key(Date()) }

    /// Monday = 0 … Sunday = 6
    static func weekday(_ k: String) -> Int {
        let w = cal.component(.weekday, from: date(k)) // Sunday = 1
        return (w + 5) % 7
    }

    static func startOfWeek(_ k: String) -> String { add(k, -weekday(k)) }

    static func dayNumber(_ k: String) -> Int { cal.component(.day, from: date(k)) }

    static func format(_ k: String, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = pattern
        return f.string(from: date(k))
    }

    /// Minutes since midnight, now.
    static var nowMinutes: Int {
        let c = cal.dateComponents([.hour, .minute], from: Date())
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

// MARK: - Task

enum RepeatRule: String, Codable, CaseIterable, Identifiable {
    case never, daily, weekdays, weekly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .never: return "Never"
        case .daily: return "Daily"
        case .weekdays: return "Weekdays"
        case .weekly: return "Weekly"
        }
    }
}

struct TaskItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    /// First (or only) occurrence, "yyyy-MM-dd".
    var date: String
    /// Minutes since midnight. nil = anytime that day.
    var start: Int?
    var duration: Int
    var color: String
    var repeatRule: RepeatRule = .never
    /// Occurrence days that were ticked.
    var doneDates: [String] = []
    /// Occurrence days that were deleted from a series.
    var skipDates: [String] = []
    /// Last day of a series (inclusive), after "delete this and future".
    var endDate: String? = nil
    /// The user chose "Skip" on the unfinished-from-yesterday banner.
    var carryDismissed: Bool = false
    var updatedAt: Date = Date()
    /// Checklist inside the task. Optional so older tasks.json files still decode.
    /// Shared by every occurrence of a repeating task.
    var subtasks: [Subtask]? = nil

    var subtaskProgress: String? {
        guard let s = subtasks, !s.isEmpty else { return nil }
        return "\(s.filter(\.done).count)/\(s.count)"
    }

    func occurs(on k: String) -> Bool {
        if k < date { return false }
        if let e = endDate, k > e { return false }
        if skipDates.contains(k) { return false }
        switch repeatRule {
        case .never: return k == date
        case .daily: return true
        case .weekdays: return Day.weekday(k) < 5
        case .weekly: return Day.weekday(k) == Day.weekday(date)
        }
    }

    func isDone(on k: String) -> Bool { doneDates.contains(k) }
}

struct Subtask: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var done: Bool = false
}

struct Occurrence: Identifiable, Hashable {
    let task: TaskItem
    let day: String
    var id: String { task.id.uuidString + "|" + day }
    var done: Bool { task.isDone(on: day) }
    var start: Int? { task.start }
    var end: Int? { task.start.map { $0 + task.duration } }
}

// MARK: - Operations shared by app and widget

enum TaskOps {
    static func occurrences(_ tasks: [TaskItem], on day: String) -> [Occurrence] {
        tasks.filter { $0.occurs(on: day) }
            .map { Occurrence(task: $0, day: day) }
            .sorted { a, b in
                switch (a.start, b.start) {
                case (nil, nil): return a.task.title < b.task.title
                case (nil, _): return true
                case (_, nil): return false
                case let (x?, y?): return x < y
                }
            }
    }

    /// Toggles one occurrence. Returns true if it is now done.
    @discardableResult
    static func toggle(_ tasks: inout [TaskItem], id: UUID, day: String) -> Bool {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return false }
        if let j = tasks[i].doneDates.firstIndex(of: day) {
            tasks[i].doneDates.remove(at: j)
            tasks[i].updatedAt = Date()
            return false
        }
        tasks[i].doneDates.append(day)
        tasks[i].updatedAt = Date()
        return true
    }

    static func allDone(_ tasks: [TaskItem], on day: String) -> Bool {
        let o = occurrences(tasks, on: day)
        return !o.isEmpty && o.allSatisfy { $0.done }
    }
}

// MARK: - Settings shared with the widgets (App Group)

enum SharedDefaults {
    static let store: UserDefaults = {
        if let gid = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String,
           !gid.isEmpty, !gid.hasPrefix("."), let d = UserDefaults(suiteName: gid) {
            return d
        }
        return .standard
    }()
}

// MARK: - Formatting

enum Fmt {
    /// "system" (default) follows the Mac's own 12/24-hour setting.
    static var uses12h: Bool {
        switch SharedDefaults.store.string(forKey: "clock") ?? "system" {
        case "12h": return true
        case "24h": return false
        default: return (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
        }
    }

    static func time(_ m: Int) -> String {
        let h = (m / 60) % 24, mm = m % 60
        if uses12h {
            let h12 = h % 12 == 0 ? 12 : h % 12
            return mm == 0 ? "\(h12)\(h < 12 ? "am" : "pm")" : String(format: "%d:%02d%@", h12, mm, h < 12 ? "am" : "pm")
        }
        return String(format: "%d:%02d", h, mm)
    }

    static func duration(_ m: Int) -> String {
        if m < 60 { return "\(m)m" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }
}
