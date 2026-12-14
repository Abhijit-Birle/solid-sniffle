import Foundation
import UserNotifications

/// Local notifications only (no server). Settings keys are shared with SettingsView via @AppStorage.
enum Notifier {
    static let center = UNUserNotificationCenter.current()
    static let endCategory = "TASK_END"
    static let doneAction = "DONE"
    static let snoozeAction = "SNOOZE"

    private static func flag(_ key: String, _ def: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? def
    }
    private static func int(_ key: String, _ def: Int) -> Int {
        let v = UserDefaults.standard.integer(forKey: key)
        return v > 0 ? v : def
    }

    static func setUp() {
        let done = UNNotificationAction(identifier: doneAction, title: "Mark done", options: [])
        let snooze = UNNotificationAction(identifier: snoozeAction, title: "Snooze 15 min", options: [])
        let cat = UNNotificationCategory(identifier: endCategory, actions: [done, snooze], intentIdentifiers: [], options: [])
        center.setNotificationCategories([cat])
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Rebuilds every pending notification for today and the next two days.
    static func reschedule(_ tasks: [TaskItem]) {
        center.removeAllPendingNotificationRequests()
        let before = flag("notifyBefore", true), after = flag("notifyAfter", true), evening = flag("notifyEvening", true)
        let lead = int("leadMinutes", 10), eveningHour = int("eveningHour", 20)
        let now = Date(), today = Day.today

        for offset in 0..<3 {
            let day = Day.add(today, offset)
            for occ in TaskOps.occurrences(tasks, on: day) where !occ.done {
                guard let s = occ.start else { continue }
                if before {
                    let fire = date(day, s - lead)
                    if fire > now {
                        add(id: "before-\(occ.id)", at: fire, title: "\(occ.task.title) in \(lead) min",
                            body: "\(Fmt.time(s)) – \(Fmt.time(s + occ.task.duration))")
                    }
                }
                if after {
                    let fire = date(day, s + occ.task.duration)
                    if fire > now {
                        add(id: "after-\(occ.id)", at: fire, title: "Did you finish \(occ.task.title)?",
                            body: "\(Fmt.time(s)) – \(Fmt.time(s + occ.task.duration))",
                            category: endCategory, info: ["id": occ.task.id.uuidString, "day": day])
                    }
                }
            }
        }

        if evening {
            let left = TaskOps.occurrences(tasks, on: today).filter { !$0.done }.count
            let fire = date(today, eveningHour * 60)
            if left > 0 && fire > now {
                let streak = Streak.compute(tasks).current
                let keep = streak > 0 ? " to keep your \(streak)-day streak" : ""
                add(id: "evening-\(today)", at: fire, title: "\(left) task\(left == 1 ? "" : "s") left today",
                    body: "Tick them off before midnight\(keep).")
            }
        }
    }

    static func postAllDone(streak: Int) {
        guard flag("notifyAllDone", true) else { return }
        let c = UNMutableNotificationContent()
        c.title = "All done today"
        c.body = "Your streak is now \(streak) day\(streak == 1 ? "" : "s")."
        center.add(UNNotificationRequest(identifier: "alldone-\(Day.today)", content: c, trigger: nil))
    }

    static func snooze(_ content: UNNotificationContent) {
        guard let m = content.mutableCopy() as? UNMutableNotificationContent else { return }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 15 * 60, repeats: false)
        center.add(UNNotificationRequest(identifier: "snooze-\(UUID().uuidString)", content: m, trigger: trigger))
    }

    // MARK: helpers

    private static func date(_ day: String, _ minutes: Int) -> Date {
        Day.date(day).addingTimeInterval(TimeInterval(minutes * 60))
    }

    private static func add(id: String, at: Date, title: String, body: String, category: String? = nil, info: [String: String] = [:]) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        if let category { c.categoryIdentifier = category }
        c.userInfo = info
        let comps = Day.cal.dateComponents([.year, .month, .day, .hour, .minute], from: at)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
    }
}
