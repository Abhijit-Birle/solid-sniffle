import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import WidgetKit

// MARK: - Edit / new task

struct TaskEditor: View {
    let state: EditorState
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var t: TaskItem
    @State private var askDelete = false

    init(state: EditorState) {
        self.state = state
        _t = State(initialValue: state.task)
    }

    private var anytime: Binding<Bool> {
        Binding(get: { t.start == nil }, set: { t.start = $0 ? nil : 9 * 60 })
    }

    private var startTime: Binding<Date> {
        Binding(
            get: { Day.date(Day.today).addingTimeInterval(TimeInterval((t.start ?? 540) * 60)) },
            set: { d in
                let c = Day.cal.dateComponents([.hour, .minute], from: d)
                t.start = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }

    private var dayDate: Binding<Date> {
        Binding(get: { Day.date(t.date) }, set: { t.date = Day.key($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(state.isNew ? "New task" : "Edit task")
                .font(.system(size: 18, weight: .bold))

            TextField("What needs doing?", text: $t.title)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .medium))
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 10).strokeBorder(T.line, lineWidth: 1))
                .onSubmit(save)

            HStack(spacing: 18) {
                DatePicker("Date", selection: dayDate, displayedComponents: .date)
                    .fixedSize()
                Toggle("Anytime", isOn: anytime)
                    .toggleStyle(.checkbox)
                if t.start != nil {
                    DatePicker("Starts", selection: startTime, displayedComponents: .hourAndMinute)
                        .fixedSize()
                }
            }
            .font(.system(size: 13))

            field("Length") {
                HStack(spacing: 6) {
                    ForEach([15, 30, 45, 60, 90, 120], id: \.self) { m in
                        Chip(label: Fmt.duration(m), on: t.duration == m) { t.duration = m }
                    }
                    Stepper("", value: $t.duration, in: 15...720, step: 15)
                        .labelsHidden()
                        .help("Fine-tune in 15-minute steps")
                }
            }

            field("Repeat") {
                HStack(spacing: 6) {
                    ForEach(RepeatRule.allCases) { r in
                        Chip(label: r.label, on: t.repeatRule == r) { t.repeatRule = r }
                    }
                }
            }

            field("Colour") { SwatchRow(selection: $t.color) }

            HStack {
                if !state.isNew {
                    Button("Delete", role: .destructive) {
                        if state.task.repeatRule == .never {
                            model.delete(state.task, day: state.day, scope: .one)
                            dismiss()
                        } else {
                            askDelete = true
                        }
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(PillStyle(primary: true))
            }
        }
        .padding(24)
        .frame(width: 480)
        .confirmationDialog("“\(state.task.title)” repeats", isPresented: $askDelete) {
            Button("Delete this one only", role: .destructive) {
                model.delete(state.task, day: state.day, scope: .one)
                dismiss()
            }
            Button("Delete this and all future", role: .destructive) {
                model.delete(state.task, day: state.day, scope: .future)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func save() {
        model.save(t)
        dismiss()
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(T.sub)
            content()
        }
    }
}

// MARK: - Subtasks (click a task to open)

struct SubtaskPanel: View {
    let occ: Occurrence
    let model: AppModel
    @State private var draft = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    /// Always read live from the model, so edits from Claude show up too.
    private var task: TaskItem { model.tasks.first { $0.id == occ.task.id } ?? occ.task }
    private var subs: [Subtask] { task.subtasks ?? [] }

    var body: some View {
        let c = Palette.color(task.color)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                CheckBox(done: task.isDone(on: occ.day), color: c, size: 16) { model.toggle(occ) }
                Text(task.title)
                    .font(.system(size: 14, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let p = task.subtaskProgress {
                    Text(p).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.sub).monospacedDigit()
                }
            }

            if !subs.isEmpty {
                List {
                    ForEach(subs) { s in
                        HStack(spacing: 8) {
                            CheckBox(done: s.done, color: c, size: 14) { update(s.id) { $0.done.toggle() } }
                            TextField("Subtask", text: Binding(
                                get: { s.title },
                                set: { v in update(s.id) { $0.title = v } }
                            ))
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .strikethrough(s.done)
                            .foregroundStyle(s.done ? T.sub : T.text)
                            Button { model.setSubtasks(task.id, subs.filter { $0.id != s.id }) } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(T.mute)
                            }
                            .buttonStyle(.plain)
                            .help("Delete subtask")
                        }
                    }
                    .onMove { from, to in
                        var s = subs
                        s.move(fromOffsets: from, toOffset: to)
                        model.setSubtasks(task.id, s)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .frame(height: min(CGFloat(subs.count) * 28 + 8, 320))
            }

            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(c)
                TextField("Add a subtask", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($focused)
                    .onSubmit(add)
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8).strokeBorder(T.line, lineWidth: 1))

            HStack {
                Text("Drag to reorder · Enter to add")
                    .font(.system(size: 11)).foregroundStyle(T.mute)
                Spacer()
                Button("Edit task…") { dismiss(); model.edit(occ) }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
        }
        .padding(16)
        .frame(width: 340)
        .onAppear { focused = subs.isEmpty }
    }

    private func add() {
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        model.setSubtasks(task.id, subs + [Subtask(title: t)])
        draft = ""
        focused = true
    }

    private func update(_ id: UUID, _ change: (inout Subtask) -> Void) {
        var s = subs
        guard let i = s.firstIndex(where: { $0.id == id }) else { return }
        change(&s[i])
        model.setSubtasks(task.id, s)
    }
}

// MARK: - Quick add

struct QuickAddView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        let d = QuickParse.parse(text, base: model.today)
        let c = Palette.color(d.color ?? "blue")
        VStack(alignment: .leading, spacing: 14) {
            Text("Quick add").font(.system(size: 18, weight: .bold))
            TextField("Gym tomorrow 7am 1h green daily", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .medium))
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 12).strokeBorder(T.ink, lineWidth: 1.5))
                .onSubmit(add)
            if !d.title.isEmpty {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(c, lineWidth: 1.6)
                        .frame(width: 16, height: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.title).font(.system(size: 14, weight: .bold))
                        Text(QuickParse.summary(d)).font(.system(size: 12)).foregroundStyle(T.sub)
                    }
                    Spacer()
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(c.opacity(0.14)))
            }
            Text("Day, time, length, colour and repeat are picked out of what you type.")
                .font(.system(size: 12))
                .foregroundStyle(T.sub)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add") { add() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(PillStyle(primary: true))
                    .disabled(d.title.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 500)
    }

    private func add() {
        guard !QuickParse.parse(text, base: model.today).title.isEmpty else { return }
        model.quickAdd(text)
        dismiss()
    }
}

// MARK: - Menu bar

struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var draft = ""

    var body: some View {
        let occ = model.occurrences(on: model.today)
        let done = occ.filter(\.done).count
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Today").font(.system(size: 15, weight: .bold))
                    Text(Day.format(model.today, "EEEE d MMMM")).font(.system(size: 12)).foregroundStyle(T.sub)
                }
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "square.grid.2x2.fill").font(.system(size: 11))
                    Text("\(model.streak.current)").font(.system(size: 13, weight: .bold))
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(T.fill))
                .help("Day streak")
            }

            TextField("Add a task… e.g. Gym 6pm 1h", text: $draft)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    model.quickAdd(draft)
                    draft = ""
                }

            ProgressBar(value: occ.isEmpty ? 0 : Double(done) / Double(occ.count), height: 5)

            NowCard(occ: occ)

            if occ.isEmpty {
                Text("Nothing planned today.")
                    .font(.system(size: 13))
                    .foregroundStyle(T.sub)
                    .padding(.vertical, 8)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(occ) { o in row(o) }
                    }
                }
                .frame(maxHeight: 320)
            }

            Divider()
            HStack {
                Button("Open Tick") {
                    AppDelegate.showMainWindow { openWindow(id: "main") }
                }
                .buttonStyle(.plain)
                Spacer()
                Button("Quit Tick") {
                    AppDelegate.reallyQuit = true
                    NSApp.terminate(nil)
                }
                    .buttonStyle(.plain)
                    .foregroundStyle(T.sub)
            }
            .font(.system(size: 12, weight: .semibold))
        }
        .padding(14)
        .frame(width: 340)
    }

    private func row(_ o: Occurrence) -> some View {
        let c = Palette.color(o.task.color)
        return HStack(spacing: 10) {
            CheckBox(done: o.done, color: c, size: 15) { model.toggle(o) }
            Text(o.task.title)
                .font(.system(size: 13, weight: .semibold))
                .strikethrough(o.done)
                .lineLimit(1)
            Spacer()
            Text(o.start.map { Fmt.time($0) } ?? "Anytime")
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(T.sub)
        }
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 8).fill(c.opacity(0.1)))
        .opacity(o.done ? 0.5 : 1)
    }
}

// MARK: - Settings (⌘,)

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("theme") private var theme = "system"
    @AppStorage("clock", store: SharedDefaults.store) private var clock = "system"
    @AppStorage("defaultDuration") private var defaultDuration = 60
    @AppStorage("notifyBefore") private var notifyBefore = true
    @AppStorage("leadMinutes") private var leadMinutes = 10
    @AppStorage("notifyAfter") private var notifyAfter = true
    @AppStorage("notifyEvening") private var notifyEvening = true
    @AppStorage("eveningHour") private var eveningHour = 20
    @AppStorage("notifyAllDone") private var notifyAllDone = true
    @AppStorage("keepInMenuBar") private var keepInMenuBar = true
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            openAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                Toggle("Keep running in the menu bar when quit (⌘Q)", isOn: $keepInMenuBar)
                Text("Widgets and notifications work even when Tick isn't running. The menu bar item needs Tick running.")
                    .font(.caption)
                    .foregroundStyle(T.sub)
            }
            Section("Appearance") {
                Picker("Theme", selection: $theme) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)
                Picker("Time", selection: $clock) {
                    Text("System").tag("system")
                    Text("24-hour").tag("24h")
                    Text("12-hour").tag("12h")
                }
                .pickerStyle(.segmented)
            }
            Section("Tasks") {
                Picker("Default length", selection: $defaultDuration) {
                    ForEach([15, 30, 45, 60, 90], id: \.self) { m in Text(Fmt.duration(m)).tag(m) }
                }
            }
            Section("Notifications") {
                Toggle("Before a task starts", isOn: $notifyBefore)
                Picker("Heads-up", selection: $leadMinutes) {
                    ForEach([5, 10, 15, 30], id: \.self) { m in Text("\(m) min before").tag(m) }
                }
                .disabled(!notifyBefore)
                Toggle("When a task ends, ask “Did you finish?”", isOn: $notifyAfter)
                Toggle("Evening check-in if tasks are left", isOn: $notifyEvening)
                Picker("Check-in time", selection: $eveningHour) {
                    ForEach(17...22, id: \.self) { h in Text(String(format: "%d:00", h)).tag(h) }
                }
                .disabled(!notifyEvening)
                Toggle("“All done” when the day is complete", isOn: $notifyAllDone)
            }
            Section("Data") {
                LabeledContent("Saved in") {
                    Text(TaskStore.shared.url.path)
                        .font(.caption)
                        .textSelection(.enabled)
                        .lineLimit(3)
                }
                Button("Add a sample week") { model.addSampleWeek() }
            }
            MCPSettingsSection()
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 760)
        .onChange(of: [notifyBefore, notifyAfter, notifyEvening, notifyAllDone]) { _, _ in
            Notifier.reschedule(model.tasks)
        }
        .onChange(of: [leadMinutes, eveningHour]) { _, _ in
            Notifier.reschedule(model.tasks)
        }
        .onChange(of: clock) { _, _ in
            Notifier.reschedule(model.tasks)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

// MARK: - MCP (any AI client)

private enum MCPClientFormat: String, CaseIterable, Identifiable {
    case standardJSON = "Standard JSON"
    case vscode = "VS Code"
    case claudeCode = "Claude Code"
    case codex = "Codex CLI"
    case gemini = "Gemini CLI"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .standardJSON: return "Claude Desktop, Cursor, Windsurf, Antigravity, etc."
        case .vscode: return "VS Code / GitHub Copilot mcp.json"
        case .claudeCode: return "Run in Terminal"
        case .codex: return "Run in Terminal"
        case .gemini: return "Run in Terminal"
        }
    }

    func snippet(binaryPath: String) -> String {
        switch self {
        case .standardJSON:
            return """
            {
              "mcpServers": {
                "tick": {
                  "command": "\(binaryPath)"
                }
              }
            }
            """
        case .vscode:
            return """
            {
              "servers": {
                "tick": {
                  "type": "stdio",
                  "command": "\(binaryPath)"
                }
              }
            }
            """
        case .claudeCode:
            return "claude mcp add --scope user tick -- \"\(binaryPath)\""
        case .codex:
            return "codex mcp add tick -- \"\(binaryPath)\""
        case .gemini:
            return "gemini mcp add -s user tick \"\(binaryPath)\""
        }
    }

    var buttonTitle: String {
        switch self {
        case .standardJSON, .vscode: return "Copy JSON"
        case .claudeCode, .codex, .gemini: return "Copy command"
        }
    }
}

struct MCPSettingsSection: View {
    @State private var format: MCPClientFormat = .standardJSON
    @State private var status: String? = nil

    private var helperPath: String {
        if let dir = Bundle.main.executableURL?.deletingLastPathComponent() {
            return dir.appendingPathComponent("tick-mcp").path
        }
        return "/Applications/Tick.app/Contents/MacOS/tick-mcp"
    }

    private var helperExists: Bool {
        FileManager.default.isExecutableFile(atPath: helperPath)
    }

    var body: some View {
        Section("AI Assistants (MCP)") {
            LabeledContent("Helper binary") {
                HStack(spacing: 6) {
                    Circle()
                        .fill(helperExists ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(helperPath)
                        .font(.caption)
                        .textSelection(.enabled)
                        .lineLimit(2)
                }
            }

            Picker("Client", selection: $format) {
                ForEach(MCPClientFormat.allCases) { f in
                    Text(f.rawValue).tag(f)
                }
            }

            Text(format.subtitle)
                .font(.caption)
                .foregroundStyle(T.sub)

            Text(format.snippet(binaryPath: helperPath))
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(T.fill))

            HStack {
                Button(format.buttonTitle) {
                    copy(format.snippet(binaryPath: helperPath))
                    status = "Copied \(format.rawValue) snippet."
                }
                Button("Copy path") {
                    copy(helperPath)
                    status = "Copied helper path."
                }
                Button("Add to JSON config…") {
                    addToConfigFile()
                }
            }

            if let status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(T.sub)
            } else {
                Text("Keep Tick open (menu bar is enough) so MCP clients can reach localhost:\(LocalServer.port).")
                    .font(.caption)
                    .foregroundStyle(T.mute)
            }
        }
    }

    private func copy(_ value: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(value, forType: .string)
    }

    private func addToConfigFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.prompt = "Add Tick"
        panel.message = "Choose your MCP config JSON file (e.g. claude_desktop_config.json, mcp.json)."
        let claudeDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude")
        if FileManager.default.fileExists(atPath: claudeDir.path) {
            panel.directoryURL = claudeDir
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            var root: [String: Any] = [:]
            if let existing = try? Data(contentsOf: url), !existing.isEmpty {
                guard let parsed = try JSONSerialization.jsonObject(with: existing) as? [String: Any] else {
                    status = "Config file isn't a valid JSON object."
                    return
                }
                root = parsed
                let bak = url.appendingPathExtension("bak")
                try? FileManager.default.removeItem(at: bak)
                try? existing.write(to: bak)
            }

            if format == .vscode || (root["servers"] != nil && root["mcpServers"] == nil) {
                var servers = (root["servers"] as? [String: Any]) ?? [:]
                servers["tick"] = ["type": "stdio", "command": helperPath]
                root["servers"] = servers
            } else {
                var servers = (root["mcpServers"] as? [String: Any]) ?? [:]
                servers["tick"] = ["command": helperPath]
                root["mcpServers"] = servers
            }

            let out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try out.write(to: url, options: .atomic)
            status = "Added \"tick\" to \(url.lastPathComponent). Restart your client to load it."
        } catch {
            status = "Could not update file: \(error.localizedDescription)"
        }
    }
}

// MARK: - "Now" card (menu bar)

struct NowCard: View {
    let occ: [Occurrence]
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = Day.nowMinutes
            let current = occ.first { o in
                guard let s = o.start, !o.done else { return false }
                return now >= s && now < s + o.task.duration
            }
            let next = occ.first { o in
                guard let s = o.start, !o.done else { return false }
                return s > now
            }
            if let c = current, let s = c.start {
                let color = Palette.color(c.task.color)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("NOW").font(.system(size: 10, weight: .bold)).tracking(0.8).foregroundStyle(T.red)
                        Text(c.task.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                        Spacer()
                        Text("\(Fmt.duration(s + c.task.duration - now)) left")
                            .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(color.opacity(0.2))
                            Capsule().fill(color)
                                .frame(width: g.size.width * CGFloat(now - s) / CGFloat(max(c.task.duration, 1)))
                        }
                    }
                    .frame(height: 5)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).strokeBorder(color, lineWidth: 1.5))
            } else if let n = next, let s = n.start {
                HStack {
                    Text("Free until \(Fmt.time(s))").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("next: \(n.task.title)").font(.system(size: 12)).foregroundStyle(T.sub).lineLimit(1)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(T.fill))
            }
        }
    }
}
