import AppIntents
import WidgetKit

/// Ticks / unticks a task straight from a widget.
struct ToggleTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Tick task"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Task ID") var taskID: String
    @Parameter(title: "Day") var day: String

    init() {}

    init(taskID: String, day: String) {
        self.taskID = taskID
        self.day = day
    }

    func perform() async throws -> some IntentResult {
        var tasks = TaskStore.shared.load()
        if let id = UUID(uuidString: taskID) {
            TaskOps.toggle(&tasks, id: id, day: day)
            TaskStore.shared.save(tasks)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
