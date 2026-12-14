import Foundation

/// One JSON file in the shared App Group container, so the app and its widgets see the same tasks.
final class TaskStore {
    static let shared = TaskStore()

    let url: URL

    private struct File: Codable {
        var version = 1
        var tasks: [TaskItem]
    }

    private init() {
        let fm = FileManager.default
        var dir: URL
        if let gid = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String,
           !gid.isEmpty, !gid.hasPrefix("."),
           let c = fm.containerURL(forSecurityApplicationGroupIdentifier: gid) {
            dir = c
        } else {
            // Fallback: app-only storage (widgets won't see it). Happens if the App Group isn't set up.
            dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Tick", isDirectory: true)
        }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("tasks.json")
    }

    func load() -> [TaskItem] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode(File.self, from: data))?.tasks ?? []
    }

    func save(_ tasks: [TaskItem]) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(File(tasks: tasks)) else { return }
        try? data.write(to: url, options: .atomic)
    }

    var modifiedAt: Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}
