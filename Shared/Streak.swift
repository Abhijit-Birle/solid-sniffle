import Foundation

/// A day counts toward the streak when every task on it is ticked.
/// Days with no tasks are neutral: they neither count nor break the streak.
struct StreakInfo {
    var current: Int
    var best: Int
    /// -1 no tasks, 0 none ticked, 1 some, 2 most (≥ half), 3 all.
    var levels: [String: Int]

    func level(_ day: String) -> Int { levels[day] ?? -1 }
}

enum Streak {
    static func level(_ tasks: [TaskItem], on day: String) -> Int {
        let occ = TaskOps.occurrences(tasks, on: day)
        if occ.isEmpty { return -1 }
        let done = occ.filter { $0.done }.count
        if done == occ.count { return 3 }
        if done == 0 { return 0 }
        return Double(done) / Double(occ.count) >= 0.5 ? 2 : 1
    }

    static func compute(_ tasks: [TaskItem], today: String = Day.today) -> StreakInfo {
        guard let first = tasks.map(\.date).min(), first <= today else {
            return StreakInfo(current: 0, best: 0, levels: [:])
        }
        // Look back at most ~2 years to keep it cheap.
        var startDay = first
        let floor = Day.add(today, -730)
        if startDay < floor { startDay = floor }

        var levels: [String: Int] = [:]
        var best = 0, run = 0
        var d = startDay
        while d <= today {
            let l = level(tasks, on: d)
            levels[d] = l
            if l == 3 { run += 1; best = max(best, run) }
            else if l >= 0 && d != today { run = 0 } // today isn't over yet
            d = Day.add(d, 1)
        }

        var current = 0
        if levels[today] == 3 { current += 1 }
        var k = Day.add(today, -1)
        while k >= startDay {
            let l = levels[k] ?? -1
            if l == 3 { current += 1 }
            else if l >= 0 { break }
            k = Day.add(k, -1)
        }
        return StreakInfo(current: current, best: max(best, current), levels: levels)
    }
}
