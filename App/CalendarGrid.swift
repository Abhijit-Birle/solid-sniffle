import SwiftUI
import AppKit

let hourHeight: CGFloat = 52
let gutter: CGFloat = 64

struct CalendarArea: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = model.visibleDays
        VStack(spacing: 0) {
            DayHeaderRow(days: days)
            AnytimeRow(days: days)
            TimeGrid(days: days)
        }
    }
}

// MARK: - Header

struct DayHeaderRow: View {
    let days: [String]
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let isToday = day == model.today
                let isSel = day == model.selected && days.count > 1
                Button { model.selected = day } label: {
                    HStack(spacing: 8) {
                        Text(Day.format(day, "EEE").uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(T.sub)
                        Text("\(Day.dayNumber(day))")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(isToday ? Color.white : (isSel ? T.inkText : T.text))
                            .frame(minWidth: 30, minHeight: 30)
                            .background(Circle().fill(isToday ? T.red : (isSel ? T.ink : Color.clear)))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, gutter)
        .padding(.trailing, 16)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }
}

// MARK: - Tasks without a time

struct AnytimeRow: View {
    let days: [String]
    @Environment(AppModel.self) private var model

    var body: some View {
        let lists = days.map { d in model.occurrences(on: d).filter { $0.start == nil } }
        if lists.contains(where: { !$0.isEmpty }) {
            HStack(alignment: .top, spacing: 0) {
                Text("Anytime")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(T.mute)
                    .frame(width: gutter - 12, alignment: .trailing)
                    .padding(.trailing, 12)
                    .padding(.top, 10)
                ForEach(Array(days.enumerated()), id: \.offset) { idx, _ in
                    VStack(spacing: 4) {
                        ForEach(lists[idx]) { occ in AnytimeChip(occ: occ) }
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            .padding(.trailing, 16)
            .padding(.vertical, 4)
            .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
        }
    }
}

struct AnytimeChip: View {
    let occ: Occurrence
    @Environment(AppModel.self) private var model
    @State private var showSubs = false

    var body: some View {
        let c = Palette.color(occ.task.color)
        HStack(spacing: 6) {
            CheckBox(done: occ.done, color: c, size: 14) { model.toggle(occ) }
            Text(occ.task.title)
                .font(.system(size: 12, weight: .semibold))
                .strikethrough(occ.done)
                .lineLimit(1)
            Spacer(minLength: 0)
            SubtaskBadge(task: occ.task)
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 7).fill(c.opacity(0.15)))
        .opacity(occ.done ? 0.5 : 1)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.edit(occ) }
        .onTapGesture { showSubs = true }
        .popover(isPresented: $showSubs, arrowEdge: .bottom) { SubtaskPanel(occ: occ, model: model) }
        .contextMenu { TaskMenu(occ: occ, model: model) }
    }
}

/// "2/5" on a card when the task has a checklist.
struct SubtaskBadge: View {
    let task: TaskItem
    var body: some View {
        if let p = task.subtaskProgress {
            HStack(spacing: 2) {
                Image(systemName: "checklist").font(.system(size: 9, weight: .bold))
                Text(p).font(.system(size: 10, weight: .semibold)).monospacedDigit()
            }
            .foregroundStyle(T.sub)
            .fixedSize()
        }
    }
}

struct TaskMenu: View {
    let occ: Occurrence
    let model: AppModel

    var body: some View {
        Button(occ.done ? "Mark not done" : "Mark done") { model.toggle(occ) }
        Button("Edit…") { model.edit(occ) }
        Button("Move to tomorrow") { model.moveToTomorrow(occ) }
        Divider()
        Button("Delete", role: .destructive) { model.delete(occ.task, day: occ.day, scope: .one) }
    }
}

// MARK: - Time grid

struct TimeGrid: View {
    let days: [String]
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        ForEach(0..<24, id: \.self) { h in
                            Text(Fmt.time(h * 60))
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(T.mute)
                                .offset(y: -7)
                                .frame(width: gutter - 12, height: hourHeight, alignment: .topTrailing)
                                .padding(.trailing, 12)
                                .id(h)
                        }
                    }
                    GeometryReader { g in
                        let colW = g.size.width / CGFloat(max(days.count, 1))
                        ZStack(alignment: .topLeading) {
                            ForEach(0..<24, id: \.self) { h in
                                Rectangle().fill(T.line).frame(height: 1)
                                    .offset(y: CGFloat(h) * hourHeight)
                            }
                            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                                DayColumn(day: day, width: colW, isFirst: i == 0)
                                    .offset(x: CGFloat(i) * colW)
                            }
                        }
                    }
                    .frame(height: hourHeight * 24)
                }
                .padding(.top, 10)
                .padding(.trailing, 16)
                .padding(.bottom, 24)
            }
            .onAppear { proxy.scrollTo(7, anchor: .top) }
        }
    }
}

/// Side-by-side layout for overlapping tasks.
struct Placed {
    let occ: Occurrence
    let col: Int
    let cols: Int
}

enum GridLayout {
    static func place(_ occs: [Occurrence]) -> [Placed] {
        let timed = occs.filter { $0.start != nil }.sorted {
            let a = $0.start ?? 0, b = $1.start ?? 0
            return a == b ? $0.task.duration > $1.task.duration : a < b
        }
        var result: [Placed] = []
        var cluster: [(Occurrence, Int)] = []
        var colEnds: [Int] = []
        var clusterEnd = -1

        func flush() {
            let n = max(colEnds.count, 1)
            for (o, c) in cluster { result.append(Placed(occ: o, col: c, cols: n)) }
            cluster = []
            colEnds = []
            clusterEnd = -1
        }

        for o in timed {
            let s = o.start ?? 0, e = s + o.task.duration
            if !cluster.isEmpty && s >= clusterEnd { flush() }
            if let free = colEnds.firstIndex(where: { $0 <= s }) {
                colEnds[free] = e
                cluster.append((o, free))
            } else {
                colEnds.append(e)
                cluster.append((o, colEnds.count - 1))
            }
            clusterEnd = max(clusterEnd, e)
        }
        flush()
        return result
    }
}

struct DayColumn: View {
    let day: String
    let width: CGFloat
    let isFirst: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let placed = GridLayout.place(model.occurrences(on: day))
        let highlight = day == model.selected && model.mode != .day
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(highlight ? T.fill.opacity(0.45) : Color.white.opacity(0.001))
                .gesture(SpatialTapGesture(count: 2).onEnded { v in
                    let m = Int(v.location.y / hourHeight * 4) * 15
                    model.newTask(day: day, start: max(0, min(23 * 60 + 45, m)))
                })
            if !isFirst {
                Rectangle().fill(T.line).frame(width: 1)
            }
            ForEach(placed, id: \.occ.id) { p in
                let inner = width - 6
                let w = inner / CGFloat(p.cols) - (p.cols > 1 ? 2 : 0)
                let x = 3 + CGFloat(p.col) * inner / CGFloat(p.cols)
                TaskBlock(occ: p.occ, width: w, colWidth: width)
                    .offset(x: x, y: CGFloat(p.occ.start ?? 0) / 60 * hourHeight + 1)
            }
            if day == model.today {
                NowLine()
            }
        }
        .frame(width: width, height: hourHeight * 24, alignment: .topLeading)
    }
}

struct NowLine: View {
    var body: some View {
        TimelineView(.everyMinute) { _ in
            let y = CGFloat(Day.nowMinutes) / 60 * hourHeight
            ZStack(alignment: .leading) {
                Rectangle().fill(T.red).frame(height: 1.5)
                Circle().fill(T.red).frame(width: 8, height: 8).offset(x: -4)
            }
            .frame(height: 8)
            .offset(y: y - 4)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Task block (drag to move, drag bottom edge to resize)

struct TaskBlock: View {
    let occ: Occurrence
    let width: CGFloat
    let colWidth: CGFloat
    @Environment(AppModel.self) private var model

    @State private var drag: CGSize = .zero
    @State private var resize: CGFloat = 0
    @State private var dragging = false
    @State private var showSubs = false

    private func snap(_ dy: CGFloat) -> Int { Int((dy / hourHeight * 4).rounded()) * 15 }

    /// "9:00 · 2h", or "9:00 · 1h 12m left" while the task is running.
    private func timeLabel(start: Int, duration: Int) -> String {
        let now = Day.nowMinutes
        if occ.day == model.today && !occ.done && now >= start && now < start + duration {
            return "\(Fmt.time(start)) · \(Fmt.duration(start + duration - now)) left"
        }
        return "\(Fmt.time(start)) · \(Fmt.duration(duration))"
    }

    var body: some View {
        let c = Palette.color(occ.task.color)
        let start = occ.start ?? 0
        let baseH = CGFloat(occ.task.duration) / 60 * hourHeight - 2
        let h = max(16, baseH + resize)
        let previewStart = max(0, min(24 * 60 - 15, start + snap(drag.height)))
        let previewDur = max(15, occ.task.duration + snap(resize))

        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8).fill(c.opacity(0.16))
            if occ.day == model.today && !occ.done {
                // Fills down to "now" while this task is running.
                TimelineView(.everyMinute) { _ in
                    let now = Day.nowMinutes
                    if now >= start && now < start + occ.task.duration {
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(c.opacity(0.22))
                                .frame(height: h * CGFloat(now - start) / CGFloat(occ.task.duration))
                            Spacer(minLength: 0)
                        }
                        RoundedRectangle(cornerRadius: 8).strokeBorder(c, lineWidth: 1.5)
                    }
                }
            }
            HStack(alignment: .top, spacing: 7) {
                CheckBox(done: occ.done, color: c, size: 15) { model.toggle(occ) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(occ.task.title)
                            .font(.system(size: 12, weight: .semibold))
                            .strikethrough(occ.done)
                            .lineLimit(h > 44 ? 2 : 1)
                        if occ.task.repeatRule != .never {
                            Image(systemName: "repeat")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(c)
                        }
                        SubtaskBadge(task: occ.task)
                    }
                    if h >= 36 {
                        TimelineView(.everyMinute) { _ in
                            Text(timeLabel(start: start, duration: previewDur))
                                .font(.system(size: 11))
                                .foregroundStyle(T.sub)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, h < 30 ? 3 : 6)

            // Bottom edge: drag to change length.
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Rectangle()
                    .fill(Color.white.opacity(0.001))
                    .frame(height: 7)
                    .onHover { inside in
                        if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { v in resize = v.translation.height }
                            .onEnded { v in
                                let newDur = occ.task.duration + snap(v.translation.height)
                                resize = 0
                                model.resize(occ, to: newDur)
                            }
                    )
            }
        }
        .frame(width: max(10, width), height: h, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .opacity(occ.done ? 0.5 : 1)
        .overlay(alignment: .topLeading) {
            if dragging {
                Text(Fmt.time(previewStart) + " – " + Fmt.time(previewStart + occ.task.duration))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(T.inkText)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Capsule().fill(T.ink))
                    .offset(y: -26)
                    .fixedSize()
            }
        }
        .shadow(color: .black.opacity(dragging ? 0.18 : 0), radius: 10, y: 6)
        .offset(drag)
        .zIndex(dragging ? 10 : 0)
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { v in
                    dragging = true
                    drag = v.translation
                }
                .onEnded { v in
                    let dm = snap(v.translation.height)
                    let dd = Int((v.translation.width / max(colWidth, 1)).rounded())
                    drag = .zero
                    dragging = false
                    model.move(occ, byMinutes: dm, byDays: dd)
                }
        )
        .onTapGesture(count: 2) { model.edit(occ) }
        .onTapGesture { showSubs = true }
        .popover(isPresented: $showSubs, arrowEdge: .trailing) { SubtaskPanel(occ: occ, model: model) }
        .contextMenu { TaskMenu(occ: occ, model: model) }
        .help("\(occ.task.title) · \(Fmt.time(start))–\(Fmt.time(start + occ.task.duration)) · click for subtasks, double-click to edit")
    }
}
