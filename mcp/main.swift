import Foundation

// Tick MCP server — zero-dependency stdio JSON-RPC 2.0 helper bundled in Tick.app/Contents/MacOS/tick-mcp.
// Works with any MCP client (Claude Desktop, Claude Code, Cursor, Windsurf, VS Code, Codex CLI, Gemini CLI, etc.).
// Talks to the running Tick app at http://127.0.0.1:47321/tasks with header "X-Tick: 1".

// MARK: - Config & HTTP bridge

private let port = ProcessInfo.processInfo.environment["TICK_PORT"] ?? "47321"
private let apiURL = URL(string: "http://127.0.0.1:\(port)/tasks")!

private struct TasksEnvelope: Codable {
    var version: Int = 1
    var tasks: [TaskItem]
}

private enum MCPError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let s): return s }
    }
}

private func makeDecoder() -> JSONDecoder {
    let d = JSONDecoder()
    d.dateDecodingStrategy = .iso8601
    return d
}

private func makeEncoder() -> JSONEncoder {
    let e = JSONEncoder()
    e.dateEncodingStrategy = .iso8601
    return e
}

private func httpRequest(method: String, body: Data? = nil, timeout: TimeInterval = 3) throws -> (Int, Data) {
    var req = URLRequest(url: apiURL, timeoutInterval: timeout)
    req.httpMethod = method
    req.setValue("1", forHTTPHeaderField: "X-Tick")
    if let body {
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
    }
    let sem = DispatchSemaphore(value: 0)
    var result: Result<(Int, Data), Error> = .failure(MCPError.message("Request timed out."))
    URLSession.shared.dataTask(with: req) { data, resp, err in
        if let err {
            result = .failure(err)
        } else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            result = .success((code, data ?? Data()))
        }
        sem.signal()
    }.resume()
    sem.wait()
    return try result.get()
}

private let notRunningMessage = "Tick isn't running. Open Tick (it stays in the menu bar) and try again."

private func loadTasks() throws -> [TaskItem] {
    let code: Int
    let data: Data
    do {
        (code, data) = try httpRequest(method: "GET")
    } catch {
        throw MCPError.message(notRunningMessage)
    }
    guard code == 200 else {
        throw MCPError.message("Tick returned HTTP \(code) when reading tasks.")
    }
    let env = try makeDecoder().decode(TasksEnvelope.self, from: data)
    return env.tasks
}

private func saveTasks(_ tasks: [TaskItem]) throws {
    let payload = try makeEncoder().encode(TasksEnvelope(version: 1, tasks: tasks))
    let code: Int
    let data: Data
    do {
        (code, data) = try httpRequest(method: "PUT", body: payload)
    } catch {
        throw MCPError.message(notRunningMessage)
    }
    guard code == 200 else {
        let msg = String(data: data, encoding: .utf8) ?? ""
        throw MCPError.message("Tick refused the change (\(code)): \(msg)")
    }
}

// MARK: - Helpers

private let colors = ["blue", "teal", "green", "yellow", "orange", "red", "purple", "graphite"]
private let repeats = ["never", "daily", "weekdays", "weekly"]
private let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

private func pretty(_ day: String) -> String {
    Day.format(day, "EEE d MMM")
}

private func resolveDay(_ s: String?) throws -> String {
    guard let raw = s?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty, raw != "today" else {
        return Day.today
    }
    if raw == "tomorrow" { return Day.add(Day.today, 1) }
    if raw == "yesterday" { return Day.add(Day.today, -1) }
    if raw.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil {
        return raw
    }
    let lower = raw.lowercased()
    if let i = weekdays.firstIndex(where: { lower.hasPrefix($0.lowercased()) }) {
        let t = Day.today
        var diff = i - Day.weekday(t)
        if diff < 0 { diff += 7 }
        return Day.add(t, diff)
    }
    throw MCPError.message("Can't read the date \"\(raw)\". Use YYYY-MM-DD, today, tomorrow or a weekday.")
}

private func parseTime(_ s: Any?) throws -> Int? {
    guard let raw = (s as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
          !raw.isEmpty, raw != "anytime" else {
        return nil
    }
    let pattern = #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$"#
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let match = regex.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)) else {
        throw MCPError.message("Can't read the time \"\(raw)\". Use HH:MM (24h) or e.g. 7:30pm.")
    }
    func group(_ idx: Int) -> String? {
        let r = match.range(at: idx)
        guard r.location != NSNotFound, let sr = Range(r, in: raw) else { return nil }
        return String(raw[sr])
    }
    guard var h = group(1).flatMap(Int.init) else {
        throw MCPError.message("Can't read the time \"\(raw)\".")
    }
    let min = group(2).flatMap(Int.init) ?? 0
    if let ap = group(3) {
        h %= 12
        if ap == "pm" { h += 12 }
    }
    guard h <= 23 && min <= 59 else {
        throw MCPError.message("\"\(raw)\" isn't a valid time.")
    }
    return h * 60 + min
}

private func fmtTime24(_ m: Int) -> String {
    String(format: "%02d:%02d", (m / 60) % 24, m % 60)
}

private func findTaskIndex(_ tasks: [TaskItem], id raw: String?) throws -> Int {
    let q = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    guard !q.isEmpty else {
        throw MCPError.message("Give the task id (the 8-character id from list_tasks is enough).")
    }
    let hits = tasks.indices.filter { tasks[$0].id.uuidString.uppercased().hasPrefix(q) }
    if hits.isEmpty { throw MCPError.message("No task with id \(q). Call list_tasks to see ids.") }
    if hits.count > 1 { throw MCPError.message("Id \(q) matches \(hits.count) tasks; give more characters.") }
    return hits[0]
}

private func subProgress(_ t: TaskItem) -> String {
    guard let p = t.subtaskProgress else { return "" }
    return "  [\(p) subtasks]"
}

private func taskLine(_ o: Occurrence) -> String {
    let t = o.task
    let time = o.start.map(fmtTime24) ?? "anytime"
    let rep = t.repeatRule == .never ? "" : ", \(t.repeatRule.rawValue)"
    let shortID = String(t.id.uuidString.prefix(8))
    return "[\(o.done ? "x" : " ")] \(time)  \(t.title)  (\(Fmt.duration(t.duration)), \(t.color)\(rep))  id=\(shortID)\(subProgress(t))"
}

private func subLines(_ t: TaskItem) -> String {
    (t.subtasks ?? []).enumerated().map { i, s in
        "      \(i + 1). [\(s.done ? "x" : " ")] \(s.title)"
    }.joined(separator: "\n")
}

private func makeSubtasks(_ titles: [String], existing: [Subtask] = []) -> [Subtask] {
    titles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .map { title in
            existing.first(where: { $0.title == title }) ?? Subtask(title: title, done: false)
        }
}

private func asInt(_ v: Any?) -> Int? {
    if let i = v as? Int { return i }
    if let d = v as? Double { return Int(d.rounded()) }
    return nil
}

// MARK: - Tool definitions

private struct ToolDef {
    let name: String
    let description: String
    let inputSchema: [String: Any]
    let run: ([String: Any]) throws -> String
}

private let tools: [ToolDef] = [
    ToolDef(
        name: "list_tasks",
        description: "List Tick tasks for a day or several days, with done state, time, length, colour, repeat and id.",
        inputSchema: [
            "type": "object",
            "properties": [
                "date": ["type": "string", "description": "YYYY-MM-DD, today, tomorrow, yesterday or a weekday. Default today."],
                "days": ["type": "integer", "minimum": 1, "maximum": 14, "description": "How many days from that date. Default 1."],
                "show_subtasks": ["type": "boolean", "description": "Also list each task's subtasks. Default false."],
            ],
        ],
        run: { args in
            let tasks = try loadTasks()
            let start = try resolveDay(args["date"] as? String)
            let days = max(1, min(14, asInt(args["days"]) ?? 1))
            let showSubs = (args["show_subtasks"] as? Bool) ?? false
            var out: [String] = []
            for i in 0..<days {
                let k = Day.add(start, i)
                let occ = TaskOps.occurrences(tasks, on: k)
                let done = occ.filter(\.done).count
                out.append("\(pretty(k)) (\(k)) — \(done)/\(occ.count) done")
                if occ.isEmpty {
                    out.append("  nothing planned")
                } else {
                    for o in occ {
                        if showSubs, let subs = o.task.subtasks, !subs.isEmpty {
                            out.append(taskLine(o) + "\n" + subLines(o.task))
                        } else {
                            out.append(taskLine(o))
                        }
                    }
                }
            }
            return out.joined(separator: "\n")
        }
    ),
    ToolDef(
        name: "add_task",
        description: "Add a task. Leave start empty for an 'anytime' task.",
        inputSchema: [
            "type": "object",
            "required": ["title"],
            "properties": [
                "title": ["type": "string"],
                "date": ["type": "string", "description": "YYYY-MM-DD, today, tomorrow or a weekday. Default today."],
                "start": ["type": "string", "description": "Start time, HH:MM (24h) or e.g. 7pm. Omit for anytime."],
                "duration": ["type": "integer", "minimum": 5, "maximum": 720, "description": "Minutes. Default 60."],
                "color": ["type": "string", "enum": colors],
                "repeat": ["type": "string", "enum": repeats],
                "subtasks": ["type": "array", "items": ["type": "string"], "description": "Checklist titles, in order."],
            ],
        ],
        run: { args in
            guard let title = (args["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
                throw MCPError.message("A title is needed.")
            }
            let color = (args["color"] as? String) ?? "blue"
            guard colors.contains(color) else {
                throw MCPError.message("Colour must be one of \(colors.joined(separator: ", ")).")
            }
            let repStr = (args["repeat"] as? String) ?? "never"
            guard let rep = RepeatRule(rawValue: repStr) else {
                throw MCPError.message("Repeat must be one of \(repeats.joined(separator: ", ")).")
            }
            var tasks = try loadTasks()
            let day = try resolveDay(args["date"] as? String)
            let start = try parseTime(args["start"])
            let dur = max(5, min(720, asInt(args["duration"]) ?? 60))
            var t = TaskItem(title: title, date: day, start: start, duration: dur, color: color, repeatRule: rep)
            if let subTitles = args["subtasks"] as? [String], !subTitles.isEmpty {
                let subs = makeSubtasks(subTitles)
                t.subtasks = subs.isEmpty ? nil : subs
            }
            tasks.append(t)
            try saveTasks(tasks)
            return "Added: \(pretty(t.date)) \(taskLine(Occurrence(task: t, day: t.date)))"
        }
    ),
    ToolDef(
        name: "set_done",
        description: "Tick or untick a task on a given day.",
        inputSchema: [
            "type": "object",
            "required": ["id"],
            "properties": [
                "id": ["type": "string"],
                "date": ["type": "string", "description": "Which day's occurrence. Default today."],
                "done": ["type": "boolean", "description": "Default true."],
            ],
        ],
        run: { args in
            var tasks = try loadTasks()
            let idx = try findTaskIndex(tasks, id: args["id"] as? String)
            let k = try resolveDay(args["date"] as? String)
            let done = (args["done"] as? Bool) ?? true
            guard tasks[idx].occurs(on: k) else {
                throw MCPError.message("\"\(tasks[idx].title)\" isn't on \(pretty(k)).")
            }
            tasks[idx].doneDates.removeAll { $0 == k }
            if done { tasks[idx].doneDates.append(k) }
            tasks[idx].updatedAt = Date()
            try saveTasks(tasks)
            let left = TaskOps.occurrences(tasks, on: k).filter { !$0.done }.count
            return "\(done ? "Ticked" : "Unticked") \"\(tasks[idx].title)\" on \(pretty(k)). " +
                (left == 0 ? "Everything on \(pretty(k)) is done." : "\(left) left that day.")
        }
    ),
    ToolDef(
        name: "set_subtask_done",
        description: "Tick or untick one subtask of a task. Name the subtask by its number (1-based, from list_tasks with show_subtasks) or the start of its title.",
        inputSchema: [
            "type": "object",
            "required": ["id", "subtask"],
            "properties": [
                "id": ["type": "string"],
                "subtask": ["type": "string", "description": "Number, e.g. \"2\", or the start of its title."],
                "done": ["type": "boolean", "description": "Default true."],
            ],
        ],
        run: { args in
            var tasks = try loadTasks()
            let idx = try findTaskIndex(tasks, id: args["id"] as? String)
            guard var subs = tasks[idx].subtasks, !subs.isEmpty else {
                throw MCPError.message("\"\(tasks[idx].title)\" has no subtasks.")
            }
            let q = ((args["subtask"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let done = (args["done"] as? Bool) ?? true
            let hitIndex: Int
            if let num = Int(q), num >= 1, num <= subs.count {
                hitIndex = num - 1
            } else {
                let hits = subs.indices.filter { subs[$0].title.lowercased().hasPrefix(q.lowercased()) }
                if hits.count != 1 {
                    let msg = hits.isEmpty
                        ? "No subtask \"\(q)\" in \"\(tasks[idx].title)\"."
                        : "\"\(q)\" matches \(hits.count) subtasks; be more specific."
                    throw MCPError.message(msg)
                }
                hitIndex = hits[0]
            }
            subs[hitIndex].done = done
            tasks[idx].subtasks = subs
            tasks[idx].updatedAt = Date()
            try saveTasks(tasks)
            return "\(done ? "Ticked" : "Unticked") \"\(subs[hitIndex].title)\" in \"\(tasks[idx].title)\".\(subProgress(tasks[idx]))"
        }
    ),
    ToolDef(
        name: "update_task",
        description: "Change a task's title, date, start, length, colour, repeat or subtasks. For repeating tasks this changes the whole series.",
        inputSchema: [
            "type": "object",
            "required": ["id"],
            "properties": [
                "id": ["type": "string"],
                "title": ["type": "string"],
                "date": ["type": "string"],
                "start": ["type": "string", "description": "HH:MM, e.g. 7pm, or 'anytime'."],
                "duration": ["type": "integer", "minimum": 5, "maximum": 720],
                "color": ["type": "string", "enum": colors],
                "repeat": ["type": "string", "enum": repeats],
                "subtasks": [
                    "type": "array",
                    "items": ["type": "string"],
                    "description": "Replace the checklist with these titles, in order. Titles already there keep their ticks. [] clears it.",
                ],
            ],
        ],
        run: { args in
            var tasks = try loadTasks()
            let idx = try findTaskIndex(tasks, id: args["id"] as? String)
            if let title = (args["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                tasks[idx].title = title
            }
            if let dateStr = args["date"] as? String {
                let nd = try resolveDay(dateStr)
                if tasks[idx].repeatRule == .never && tasks[idx].doneDates.contains(tasks[idx].date) {
                    tasks[idx].doneDates = [nd]
                }
                tasks[idx].date = nd
            }
            if args["start"] != nil {
                tasks[idx].start = try parseTime(args["start"])
            }
            if let dur = asInt(args["duration"]) {
                tasks[idx].duration = max(5, min(720, dur))
            }
            if let color = args["color"] as? String {
                guard colors.contains(color) else { throw MCPError.message("Unknown colour.") }
                tasks[idx].color = color
            }
            if let repStr = args["repeat"] as? String {
                guard let rep = RepeatRule(rawValue: repStr) else { throw MCPError.message("Unknown repeat.") }
                tasks[idx].repeatRule = rep
            }
            if let subTitles = args["subtasks"] as? [String] {
                let subs = makeSubtasks(subTitles, existing: tasks[idx].subtasks ?? [])
                tasks[idx].subtasks = subs.isEmpty ? nil : subs
            }
            tasks[idx].updatedAt = Date()
            try saveTasks(tasks)
            let t = tasks[idx]
            return "Updated: \(pretty(t.date)) \(taskLine(Occurrence(task: t, day: t.date)))"
        }
    ),
    ToolDef(
        name: "delete_task",
        description: "Delete a task. For repeating tasks choose scope: one (that day only), future (that day onward) or all.",
        inputSchema: [
            "type": "object",
            "required": ["id"],
            "properties": [
                "id": ["type": "string"],
                "date": ["type": "string", "description": "The day, for scope one or future. Default today."],
                "scope": ["type": "string", "enum": ["one", "future", "all"], "description": "Default: all for one-off tasks, one for repeating."],
            ],
        ],
        run: { args in
            var tasks = try loadTasks()
            let idx = try findTaskIndex(tasks, id: args["id"] as? String)
            let k = try resolveDay(args["date"] as? String)
            let t = tasks[idx]
            let sc = (args["scope"] as? String) ?? (t.repeatRule == .never ? "all" : "one")
            let msg: String
            if sc == "all" || t.repeatRule == .never || (sc == "future" && k <= t.date) {
                tasks.remove(at: idx)
                msg = "Deleted \"\(t.title)\"."
            } else if sc == "one" {
                tasks[idx].skipDates.append(k)
                tasks[idx].updatedAt = Date()
                msg = "Removed \"\(t.title)\" on \(pretty(k)) only."
            } else {
                tasks[idx].endDate = Day.add(k, -1)
                tasks[idx].updatedAt = Date()
                msg = "\"\(t.title)\" now ends before \(pretty(k))."
            }
            try saveTasks(tasks)
            return msg
        }
    ),
    ToolDef(
        name: "get_streak",
        description: "Current streak (days in a row with every task ticked), best streak, today's progress and the last 14 days.",
        inputSchema: ["type": "object", "properties": [:]],
        run: { _ in
            let tasks = try loadTasks()
            let today = Day.today
            let info = Streak.compute(tasks, today: today)
            let occ = TaskOps.occurrences(tasks, on: today)
            let sym: [Int: String] = [-1: "·", 0: "○", 1: "◔", 2: "◑", 3: "●"]
            let last = (0..<14).reversed().map { i -> String in
                sym[info.level(Day.add(today, -i))] ?? "·"
            }.joined(separator: " ")
            return "Streak: \(info.current) day(s) · best \(info.best)\n" +
                "Today: \(occ.filter(\.done).count)/\(occ.count) done\n" +
                "Last 14 days (oldest → today): \(last)   ● all done ◑ most ◔ some ○ none · no tasks"
        }
    ),
    ToolDef(
        name: "find_free_time",
        description: "Find free slots on a day that fit a given length, between two times.",
        inputSchema: [
            "type": "object",
            "required": ["duration"],
            "properties": [
                "duration": ["type": "integer", "minimum": 5, "maximum": 720, "description": "Minutes needed."],
                "date": ["type": "string", "description": "Default today."],
                "from": ["type": "string", "description": "Earliest start, default 08:00 (or now, if today)."],
                "to": ["type": "string", "description": "Latest end, default 21:00."],
            ],
        ],
        run: { args in
            guard let duration = asInt(args["duration"]), duration >= 5 else {
                throw MCPError.message("Give duration in minutes (minimum 5).")
            }
            let k = try resolveDay(args["date"] as? String)
            var lo = (try parseTime(args["from"] ?? "08:00")) ?? 8 * 60
            let hi = (try parseTime(args["to"] ?? "21:00")) ?? 21 * 60
            if k == Day.today {
                let rounded = Int(ceil(Double(Day.nowMinutes) / 15.0)) * 15
                lo = max(lo, rounded)
            }
            let busy = TaskOps.occurrences(try loadTasks(), on: k)
                .compactMap { o -> (Int, Int)? in
                    guard let s = o.start, let e = o.end else { return nil }
                    return (s, e)
                }
                .sorted { $0.0 < $1.0 }
            var free: [(Int, Int)] = []
            var cur = lo
            for (s, e) in busy {
                if s - cur >= duration && s <= hi { free.append((cur, min(s, hi))) }
                cur = max(cur, e)
            }
            if hi - cur >= duration { free.append((cur, hi)) }
            if free.isEmpty {
                return "No \(Fmt.duration(duration)) gap on \(pretty(k)) between \(fmtTime24(lo)) and \(fmtTime24(hi))."
            }
            return "Free on \(pretty(k)) for \(Fmt.duration(duration)):\n" +
                free.map { "  \(fmtTime24($0.0))–\(fmtTime24($0.1))" }.joined(separator: "\n")
        }
    ),
]

// MARK: - JSON-RPC 2.0 over stdio

private func send(_ obj: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: obj),
          let line = String(data: data, encoding: .utf8) else { return }
    FileHandle.standardOutput.write(Data((line + "\n").utf8))
}

private func reply(_ id: Any, _ result: [String: Any]) {
    send(["jsonrpc": "2.0", "id": id, "result": result])
}

private func fail(_ id: Any?, _ code: Int, _ message: String) {
    send(["jsonrpc": "2.0", "id": id ?? NSNull(), "error": ["code": code, "message": message]])
}

private func handle(_ msg: [String: Any]) {
    guard let id = msg["id"], !(id is NSNull) else { return } // notifications need no reply
    let method = (msg["method"] as? String) ?? ""
    let params = (msg["params"] as? [String: Any]) ?? [:]
    switch method {
    case "initialize":
        let proto = (params["protocolVersion"] as? String) ?? "2025-06-18"
        reply(id, [
            "protocolVersion": proto,
            "capabilities": ["tools": [:]],
            "serverInfo": ["name": "tick", "version": "1.0.0"],
            "instructions":
                "Tick is the user's minimal task calendar. Days are local dates (YYYY-MM-DD), times are 24h. " +
                "Call list_tasks first to see ids. A day counts toward the streak when every task on it is ticked.",
        ])
    case "ping":
        reply(id, [:])
    case "tools/list":
        reply(id, [
            "tools": tools.map { t -> [String: Any] in
                ["name": t.name, "description": t.description, "inputSchema": t.inputSchema]
            }
        ])
    case "tools/call":
        let name = (params["name"] as? String) ?? ""
        guard let tool = tools.first(where: { $0.name == name }) else {
            fail(id, -32602, "Unknown tool: \(name)")
            return
        }
        let args = (params["arguments"] as? [String: Any]) ?? [:]
        do {
            let text = try tool.run(args)
            reply(id, ["content": [["type": "text", "text": text]]])
        } catch {
            reply(id, ["content": [["type": "text", "text": error.localizedDescription]], "isError": true])
        }
    default:
        fail(id, -32601, "Method not found: \(method)")
    }
}

if CommandLine.arguments.contains("--version") {
    print("tick-mcp 1.0.0")
    exit(0)
}

while let line = readLine(strippingNewline: true) {
    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { continue }
    guard let data = trimmed.data(using: .utf8),
          let msg = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
        fail(nil, -32700, "Parse error")
        continue
    }
    handle(msg)
}
