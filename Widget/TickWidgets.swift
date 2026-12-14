import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Timeline

struct TickEntry: TimelineEntry {
    let date: Date
    let tasks: [TaskItem]

    var today: String { Day.key(date) }
    var todayOcc: [Occurrence] { TaskOps.occurrences(tasks, on: today) }
    var doneCount: Int { todayOcc.filter(\.done).count }
    var streak: StreakInfo { Streak.compute(tasks, today: today) }
}

struct TickProvider: TimelineProvider {
    func placeholder(in context: Context) -> TickEntry {
        TickEntry(date: Date(), tasks: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (TickEntry) -> Void) {
        completion(TickEntry(date: Date(), tasks: TaskStore.shared.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TickEntry>) -> Void) {
        let now = Date()
        let tasks = TaskStore.shared.load()
        // Two entries 15 min apart, then re-read the file after 30 min (safety net if an app reload was missed).
        let midnight = Day.cal.startOfDay(for: now.addingTimeInterval(86_400))
        var entries = [TickEntry(date: now, tasks: tasks)]
        let quarter = now.addingTimeInterval(15 * 60)
        if quarter < midnight { entries.append(TickEntry(date: quarter, tasks: tasks)) }
        let next = min(now.addingTimeInterval(30 * 60), midnight)
        completion(Timeline(entries: entries, policy: .after(next)))
    }
}

// MARK: - Widgets

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TickToday", provider: TickProvider()) { e in
            TodaySmallView(e: e).containerBackground(T.card, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Date, next task and today's progress.")
        .supportedFamilies([.systemSmall])
    }
}

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TickStreak", provider: TickProvider()) { e in
            StreakView(e: e).containerBackground(T.card, for: .widget)
        }
        .configurationDisplayName("Streak")
        .description("Days in a row with every task ticked.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TickTasks", provider: TickProvider()) { e in
            TasksView(e: e).containerBackground(T.card, for: .widget)
        }
        .configurationDisplayName("Today's tasks")
        .description("Tick tasks right from the desktop.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct TickWidgetBundle: WidgetBundle {
    var body: some Widget {
        NowWidget()
        TodayWidget()
        StreakWidget()
        TasksWidget()
    }
}

// MARK: - Views

private func label(_ s: String, _ color: Color = T.sub) -> some View {
    Text(s).font(.system(size: 11, weight: .bold)).tracking(0.8).foregroundStyle(color)
}

struct TodaySmallView: View {
    let e: TickEntry

    var body: some View {
        let occ = e.todayOcc
        let next = occ.first(where: { !$0.done && $0.start != nil }) ?? occ.first(where: { !$0.done })
        VStack(alignment: .leading, spacing: 0) {
            label(Day.format(e.today, "EEEE").uppercased(), T.red)
            Text("\(Day.dayNumber(e.today))")
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(T.text)
            Spacer(minLength: 0)
            if let n = next {
                HStack(spacing: 6) {
                    Circle().fill(Palette.color(n.task.color)).frame(width: 8, height: 8)
                    Text(n.task.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    if let s = n.start {
                        Text(Fmt.time(s)).font(.system(size: 12)).foregroundStyle(T.sub)
                    }
                }
                .foregroundStyle(T.text)
                .padding(.bottom, 8)
            } else if !occ.isEmpty {
                Text("All done").font(.system(size: 12, weight: .semibold)).foregroundStyle(T.text).padding(.bottom, 8)
            }
            ProgressBar(value: occ.isEmpty ? 0 : Double(e.doneCount) / Double(occ.count), height: 6)
            Text(occ.isEmpty ? "Nothing planned" : "\(e.doneCount) of \(occ.count) done")
                .font(.system(size: 11))
                .foregroundStyle(T.sub)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StreakView: View {
    let e: TickEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let info = e.streak
        if family == .systemSmall {
            VStack(alignment: .leading, spacing: 0) {
                label("STREAK")
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(info.current)").font(.system(size: 44, weight: .bold))
                    Text("days").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.sub)
                }
                .foregroundStyle(T.text)
                Spacer(minLength: 0)
                // Last 14 days, two rows of seven.
                let start = Day.add(Day.startOfWeek(e.today), -7)
                VStack(spacing: 4) {
                    ForEach(0..<2, id: \.self) { r in
                        HStack(spacing: 4) {
                            ForEach(0..<7, id: \.self) { c in
                                let day = Day.add(start, r * 7 + c)
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(day > e.today ? Color.clear : T.heatColor(info.level(day)))
                                    .aspectRatio(1, contentMode: .fit)
                            }
                        }
                    }
                }
            }
        } else {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    label("STREAK")
                    Text("\(info.current)").font(.system(size: 44, weight: .bold)).foregroundStyle(T.text)
                    Text("days in a row").font(.system(size: 12, weight: .semibold)).foregroundStyle(T.sub)
                    Spacer(minLength: 0)
                    Text("Best \(info.best)").font(.system(size: 11)).foregroundStyle(T.sub)
                }
                .frame(width: 90, alignment: .leading)
                HeatGridSmall(info: info, today: e.today)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// Widget copy of the 13-week grid (the app's HeatGrid lives in the app target).
struct HeatGridSmall: View {
    let info: StreakInfo
    let today: String

    var body: some View {
        let start = Day.add(Day.startOfWeek(today), -12 * 7)
        HStack(spacing: 3) {
            ForEach(0..<13, id: \.self) { w in
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { d in
                        let day = Day.add(start, w * 7 + d)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(day > today ? Color.clear : T.heatColor(info.level(day)))
                            .frame(width: 11, height: 11)
                    }
                }
            }
        }
    }
}

struct TasksView: View {
    let e: TickEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let large = family == .systemLarge
        let occ = e.todayOcc
        let list = large ? Array(occ.prefix(7)) : Array(occ.filter { !$0.done }.prefix(3))
        VStack(alignment: .leading, spacing: large ? 8 : 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(large ? Day.format(e.today, "EEEE d") : "Up next")
                    .font(.system(size: large ? 20 : 13, weight: .bold))
                Spacer()
                Text("\(e.doneCount)/\(occ.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(T.sub)
            }
            .foregroundStyle(T.text)
            if large {
                ProgressBar(value: occ.isEmpty ? 0 : Double(e.doneCount) / Double(occ.count), height: 6)
                    .padding(.bottom, 2)
            }
            if list.isEmpty {
                Spacer(minLength: 0)
                Text(occ.isEmpty ? "Nothing planned today." : "All done today.")
                    .font(.system(size: 13))
                    .foregroundStyle(T.sub)
                Spacer(minLength: 0)
            } else {
                ForEach(list) { o in
                    let c = Palette.color(o.task.color)
                    HStack(spacing: 10) {
                        Button(intent: ToggleTaskIntent(taskID: o.task.id.uuidString, day: o.day)) {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(o.done ? c : Color.clear)
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(c, lineWidth: 1.6))
                                .overlay {
                                    if o.done {
                                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(T.card)
                                    }
                                }
                                .frame(width: 16, height: 16)
                        }
                        .buttonStyle(.plain)
                        Text(o.task.title)
                            .font(.system(size: 13, weight: .semibold))
                            .strikethrough(o.done)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(o.start.map { Fmt.time($0) } ?? "Anytime")
                            .font(.system(size: 12))
                            .foregroundStyle(T.sub)
                    }
                    .foregroundStyle(T.text)
                    .padding(.horizontal, 10)
                    .frame(height: large ? 34 : 28)
                    .background(RoundedRectangle(cornerRadius: 9).fill(c.opacity(0.13)))
                    .opacity(o.done ? 0.5 : 1)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Widget copy of the progress bar.
struct ProgressBar: View {
    let value: Double
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(T.fill)
                Capsule().fill(T.ink).frame(width: max(0, min(1, value)) * g.size.width)
            }
        }
        .frame(height: height)
    }
}

// MARK: - "Now" widget: what's running, how long is left, and a live timeline

struct NowProvider: TimelineProvider {
    func placeholder(in context: Context) -> TickEntry { TickEntry(date: Date(), tasks: []) }

    func getSnapshot(in context: Context, completion: @escaping (TickEntry) -> Void) {
        completion(TickEntry(date: Date(), tasks: TaskStore.shared.load()))
    }

    /// Entries every 5 minutes for 15 minutes, then re-read the file. The countdown and progress bar
    /// animate on their own; re-reading often means a missed app reload costs at most ~15 minutes.
    func getTimeline(in context: Context, completion: @escaping (Timeline<TickEntry>) -> Void) {
        let tasks = TaskStore.shared.load()
        let now = Date()
        let start = Day.cal.dateInterval(of: .minute, for: now)?.start ?? now
        let entries = (0..<3).map { i in
            TickEntry(date: start.addingTimeInterval(TimeInterval(i * 300)), tasks: tasks)
        }
        completion(Timeline(entries: entries, policy: .after(start.addingTimeInterval(15 * 60))))
    }
}

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TickNow", provider: NowProvider()) { e in
            NowView(e: e).containerBackground(T.card, for: .widget)
        }
        .configurationDisplayName("Now")
        .description("The task you're in, time left, and what's next.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// Current and next task at a moment in time.
struct NowState {
    let day: String
    let minutes: Int
    let current: Occurrence?
    let next: Occurrence?

    init(tasks: [TaskItem], at date: Date) {
        day = Day.key(date)
        let c = Day.cal.dateComponents([.hour, .minute], from: date)
        minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let m = minutes
        let timed = TaskOps.occurrences(tasks, on: day).filter { $0.start != nil }
        current = timed.first { o in !o.done && (o.start ?? 0) <= m && m < (o.end ?? 0) }
        next = timed.first { o in !o.done && (o.start ?? 0) > m }
    }

    func date(_ minutes: Int) -> Date { Day.date(day).addingTimeInterval(TimeInterval(minutes * 60)) }
}

struct NowView: View {
    let e: TickEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let st = NowState(tasks: e.tasks, at: e.date)
        if family == .systemSmall {
            NowSummary(st: st)
        } else {
            HStack(spacing: 14) {
                NowSummary(st: st).frame(width: 140)
                NowTimeline(tasks: e.tasks, st: st)
            }
        }
    }
}

struct NowSummary: View {
    let st: NowState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            label("NOW", T.red)
            if let c = st.current, let s = c.start, let en = c.end {
                let color = Palette.color(c.task.color)
                HStack(alignment: .top, spacing: 6) {
                    Button(intent: ToggleTaskIntent(taskID: c.task.id.uuidString, day: c.day)) {
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(color, lineWidth: 1.6)
                            .frame(width: 15, height: 15)
                    }
                    .buttonStyle(.plain)
                    Text(c.task.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                        .foregroundStyle(T.text)
                }
                Spacer(minLength: 0)
                Text(timerInterval: st.date(s)...st.date(en), countsDown: true)
                    .font(.system(size: 26, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(T.text)
                Text("left · ends \(Fmt.time(en))")
                    .font(.system(size: 11))
                    .foregroundStyle(T.sub)
                ProgressView(timerInterval: st.date(s)...st.date(en), countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(color)
            } else {
                Text("Free")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(T.text)
                Spacer(minLength: 0)
                if let n = st.next, let s = n.start {
                    HStack(spacing: 6) {
                        Circle().fill(Palette.color(n.task.color)).frame(width: 8, height: 8)
                        Text(n.task.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    }
                    .foregroundStyle(T.text)
                    (Text("at \(Fmt.time(s)) · in ") + Text(st.date(s), style: .relative))
                        .font(.system(size: 11))
                        .foregroundStyle(T.sub)
                } else {
                    Text("Nothing else today")
                        .font(.system(size: 12))
                        .foregroundStyle(T.sub)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Horizontal strip from 1 hour ago to 4 hours ahead, with the red "now" line.
struct NowTimeline: View {
    let tasks: [TaskItem]
    let st: NowState

    private let span = 300

    private var windowStart: Int { max(0, min(st.minutes - 60, 24 * 60 - span)) }

    private func x(_ m: Int, _ w: CGFloat) -> CGFloat {
        CGFloat(m - windowStart) / CGFloat(span) * w
    }

    var body: some View {
        let ws = windowStart
        let occ = TaskOps.occurrences(tasks, on: st.day).filter { o in
            guard let s = o.start, let en = o.end else { return false }
            return en > ws && s < ws + span
        }
        let lanes = Self.lanes(occ)
        let hours = Array(((ws + 59) / 60)...((ws + span) / 60))
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                ForEach(hours, id: \.self) { h in
                    Rectangle().fill(T.line)
                        .frame(width: 1, height: max(0, g.size.height - 16))
                        .offset(x: x(h * 60, w), y: 16)
                    Text(Fmt.time(h * 60))
                        .font(.system(size: 9))
                        .foregroundStyle(T.mute)
                        .offset(x: x(h * 60, w) + 3, y: 0)
                }
                ForEach(Array(occ.enumerated()), id: \.offset) { i, o in
                    let s = max(o.start ?? 0, ws)
                    let en = min(o.end ?? 0, ws + span)
                    let color = Palette.color(o.task.color)
                    RoundedRectangle(cornerRadius: 5)
                        .fill(color.opacity(o.done ? 0.12 : 0.2))
                        .overlay(alignment: .leading) {
                            Text(o.task.title)
                                .font(.system(size: 10, weight: .semibold))
                                .strikethrough(o.done)
                                .foregroundStyle(T.text)
                                .lineLimit(1)
                                .padding(.horizontal, 5)
                        }
                        .overlay(alignment: .leading) {
                            Rectangle().fill(color).frame(width: 2.5)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .frame(width: max(4, x(en, w) - x(s, w) - 2), height: 22)
                        .offset(x: x(s, w), y: 22 + CGFloat(lanes[i]) * 26)
                }
                Rectangle().fill(T.red)
                    .frame(width: 1.5, height: max(0, g.size.height - 12))
                    .offset(x: x(st.minutes, w), y: 12)
                Circle().fill(T.red)
                    .frame(width: 7, height: 7)
                    .offset(x: x(st.minutes, w) - 2.75, y: 9)
            }
        }
    }

    /// Up to three rows so overlapping tasks don't cover each other.
    static func lanes(_ occ: [Occurrence]) -> [Int] {
        var ends: [Int] = []
        var result: [Int] = []
        for o in occ {
            let s = o.start ?? 0, en = o.end ?? 0
            if let free = ends.firstIndex(where: { $0 <= s }) {
                ends[free] = en
                result.append(free)
            } else if ends.count < 3 {
                ends.append(en)
                result.append(ends.count - 1)
            } else {
                result.append(2)
            }
        }
        return result
    }
}
