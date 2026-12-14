import SwiftUI
import AppKit

// MARK: - Data

struct WeeklySummary {
    struct DayStat: Identifiable {
        let day: String
        var id: String { day }
        let occurrences: [Occurrence]
        var total: Int { occurrences.count }
        var done: Int { occurrences.filter(\.done).count }
        var rate: Double { total == 0 ? 0 : Double(done) / Double(total) }
        var isPerfect: Bool { total > 0 && done == total }
        var plannedMinutes: Int { occurrences.reduce(0) { $0 + $1.task.duration } }
        var doneMinutes: Int { occurrences.filter(\.done).reduce(0) { $0 + $1.task.duration } }
    }

    struct ColorStat: Identifiable {
        let color: String
        var id: String { color }
        let total: Int
        let done: Int
        let plannedMinutes: Int
        let doneMinutes: Int
        var rate: Double { total == 0 ? 0 : Double(done) / Double(total) }
    }

    let weekStart: String
    let days: [DayStat]
    let colorStats: [ColorStat]
    let prevWeekRate: Double?
    let remaining: [Occurrence]

    var weekEnd: String { Day.add(weekStart, 6) }
    var total: Int { days.reduce(0) { $0 + $1.total } }
    var done: Int { days.reduce(0) { $0 + $1.done } }
    var rate: Double { total == 0 ? 0 : Double(done) / Double(total) }
    var percent: Int { Int((rate * 100).rounded()) }
    var plannedMinutes: Int { days.reduce(0) { $0 + $1.plannedMinutes } }
    var doneMinutes: Int { days.reduce(0) { $0 + $1.doneMinutes } }
    var activeDays: Int { days.filter { $0.total > 0 }.count }
    var perfectDays: Int { days.filter(\.isPerfect).count }

    var rateDelta: Int? {
        guard total > 0, let prev = prevWeekRate else { return nil }
        return percent - Int((prev * 100).rounded())
    }

    var dateRangeTitle: String {
        let startMonth = Day.format(weekStart, "MMM")
        let endMonth = Day.format(weekEnd, "MMM")
        if startMonth == endMonth {
            return "\(Day.dayNumber(weekStart))–\(Day.dayNumber(weekEnd)) \(endMonth)"
        }
        return "\(Day.format(weekStart, "d MMM")) – \(Day.format(weekEnd, "d MMM"))"
    }

    var bestDay: DayStat? {
        days.filter { $0.done > 0 }.max { a, b in
            if a.done != b.done { return a.done < b.done }
            return a.doneMinutes < b.doneMinutes
        }
    }

    static func compute(_ tasks: [TaskItem], weekStart: String, today: String = Day.today) -> WeeklySummary {
        let start = Day.startOfWeek(weekStart)
        let days = (0..<7).map { i -> DayStat in
            let d = Day.add(start, i)
            return DayStat(day: d, occurrences: TaskOps.occurrences(tasks, on: d))
        }

        var grouped: [String: (total: Int, done: Int, planned: Int, doneMin: Int)] = [:]
        var remaining: [Occurrence] = []
        for stat in days {
            for o in stat.occurrences {
                var entry = grouped[o.task.color] ?? (0, 0, 0, 0)
                entry.total += 1
                entry.planned += o.task.duration
                if o.done {
                    entry.done += 1
                    entry.doneMin += o.task.duration
                } else {
                    remaining.append(o)
                }
                grouped[o.task.color] = entry
            }
        }

        let colorStats = grouped.map { key, v in
            ColorStat(color: key, total: v.total, done: v.done, plannedMinutes: v.planned, doneMinutes: v.doneMin)
        }.sorted { a, b in
            if a.doneMinutes != b.doneMinutes { return a.doneMinutes > b.doneMinutes }
            return a.total > b.total
        }

        let prevStart = Day.add(start, -7)
        let prevOccs = (0..<7).flatMap { TaskOps.occurrences(tasks, on: Day.add(prevStart, $0)) }
        let prevRate: Double? = prevOccs.isEmpty ? nil : Double(prevOccs.filter(\.done).count) / Double(prevOccs.count)

        return WeeklySummary(
            weekStart: start,
            days: days,
            colorStats: colorStats,
            prevWeekRate: prevRate,
            remaining: remaining
        )
    }

    func markdown() -> String {
        var lines: [String] = []
        lines.append("# Weekly Summary (\(dateRangeTitle))")
        lines.append("")
        lines.append("- **Completed:** \(done)/\(total) (\(percent)%)")
        lines.append("- **Time:** \(Fmt.duration(doneMinutes)) / \(Fmt.duration(plannedMinutes))")
        lines.append("- **Perfect days:** \(perfectDays)/\(activeDays)")
        if let best = bestDay {
            lines.append("- **Most productive day:** \(Day.format(best.day, "EEEE")) (\(best.done) done, \(Fmt.duration(best.doneMinutes)))")
        }
        lines.append("")
        lines.append("## Days")
        for d in days {
            let label = Day.format(d.day, "EEE d MMM")
            let status = d.total == 0 ? "no tasks" : "\(d.done)/\(d.total) (\(Fmt.duration(d.doneMinutes)))"
            lines.append("- \(label): \(status)")
        }
        if !remaining.isEmpty {
            lines.append("")
            lines.append("## Remaining")
            for o in remaining.prefix(15) {
                lines.append("- [ ] \(o.task.title) (\(Day.format(o.day, "EEE")))")
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Sidebar Card

struct WeeklySummaryCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let summary = model.weeklySummary(for: model.today)
        Button {
            model.weeklySummaryOpen = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("THIS WEEK")
                        .font(.system(size: 11, weight: .bold)).tracking(0.8)
                        .foregroundStyle(T.sub)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(T.mute)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(summary.total == 0 ? "—" : "\(summary.percent)%")
                        .font(.system(size: 24, weight: .bold))
                        .contentTransition(.numericText())
                    Text(summary.total == 0 ? "no tasks" : "\(summary.done)/\(summary.total) · \(Fmt.duration(summary.doneMinutes))")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(T.sub)
                        .lineLimit(1)
                }
                ProgressBar(value: summary.rate, height: 5)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(T.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open weekly summary")
    }
}

// MARK: - Sheet View

struct WeeklySummaryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var weekStart: String = Day.startOfWeek(Day.today)

    private var summary: WeeklySummary {
        WeeklySummary.compute(model.tasks, weekStart: weekStart, today: model.today)
    }

    private var isCurrentWeek: Bool {
        weekStart == Day.startOfWeek(model.today)
    }

    var body: some View {
        let s = summary
        VStack(spacing: 0) {
            header(s)
            Rectangle().fill(T.line).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    statsRow(s)
                    dailyChart(s)
                    if !s.colorStats.isEmpty {
                        byColorSection(s)
                    }
                    if !s.remaining.isEmpty {
                        remainingSection(s)
                    }
                }
                .padding(24)
            }

            Rectangle().fill(T.line).frame(height: 1)
            footer(s)
        }
        .frame(width: 600, height: 600)
        .background(T.bg)
        .foregroundStyle(T.text)
        .onAppear {
            weekStart = Day.startOfWeek(model.selected)
        }
    }

    private func header(_ s: WeeklySummary) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Weekly Summary")
                    .font(.system(size: 18, weight: .bold))
                Text(s.dateRangeTitle)
                    .font(.system(size: 13))
                    .foregroundStyle(T.sub)
            }
            Spacer()
            if !isCurrentWeek {
                Button("This week") {
                    weekStart = Day.startOfWeek(model.today)
                }
                .buttonStyle(PillStyle())
            }
            HStack(spacing: 2) {
                Button { weekStart = Day.add(weekStart, -7) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel("Previous week")

                Button { weekStart = Day.add(weekStart, 7) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel("Next week")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private func statsRow(_ s: WeeklySummary) -> some View {
        HStack(spacing: 12) {
            statCard(
                label: "COMPLETED",
                value: s.total == 0 ? "—" : "\(s.percent)%",
                detail: s.total == 0 ? "No tasks planned" : "\(s.done) of \(s.total) tasks",
                badge: s.rateDelta.map { delta in
                    let sign = delta >= 0 ? "+" : ""
                    return "\(sign)\(delta)% vs last wk"
                }
            )
            statCard(
                label: "TIME DONE",
                value: Fmt.duration(s.doneMinutes),
                detail: "of \(Fmt.duration(s.plannedMinutes)) planned",
                badge: nil
            )
            statCard(
                label: "PERFECT DAYS",
                value: "\(s.perfectDays)",
                detail: s.activeDays == 0 ? "No active days" : "of \(s.activeDays) active days",
                badge: s.bestDay.map { "Best: \(Day.format($0.day, "EEE"))" }
            )
        }
    }

    private func statCard(label: String, value: String, detail: String, badge: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .bold)).tracking(0.8)
                .foregroundStyle(T.sub)
            Text(value)
                .font(.system(size: 28, weight: .bold))
                .contentTransition(.numericText())
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(T.sub)
                .lineLimit(1)
            if let badge {
                Text(badge)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(T.sub)
                    .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(T.side))
    }

    private func dailyChart(_ s: WeeklySummary) -> some View {
        let maxTotal = max(s.days.map(\.total).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Text("DAILY BREAKDOWN")
                .font(.system(size: 11, weight: .bold)).tracking(0.8)
                .foregroundStyle(T.sub)

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(s.days) { d in
                    let isToday = d.day == model.today
                    let barMaxHeight: CGFloat = 88
                    let plannedH = d.total == 0 ? 4 : max(8, CGFloat(d.total) / CGFloat(maxTotal) * barMaxHeight)
                    let doneH = d.total == 0 ? 0 : CGFloat(d.done) / CGFloat(d.total) * plannedH

                    VStack(spacing: 6) {
                        Text(d.total == 0 ? "—" : "\(d.done)/\(d.total)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(d.isPerfect ? T.text : T.sub)
                            .monospacedDigit()

                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(d.total == 0 ? T.line : T.fill)
                                .frame(height: plannedH)
                            if doneH > 0 {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(isToday ? T.red : T.ink)
                                    .frame(height: doneH)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: barMaxHeight, alignment: .bottom)

                        Text(Day.format(d.day, "EEE"))
                            .font(.system(size: 11, weight: isToday ? .bold : .semibold))
                            .foregroundStyle(isToday ? T.red : T.sub)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.selected = d.day
                        dismiss()
                    }
                    .help("Jump to \(Day.format(d.day, "EEEE d MMM"))")
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12).fill(T.side))
        }
    }

    private func byColorSection(_ s: WeeklySummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("BY CATEGORY")
                .font(.system(size: 11, weight: .bold)).tracking(0.8)
                .foregroundStyle(T.sub)

            VStack(spacing: 10) {
                ForEach(s.colorStats) { c in
                    let color = Palette.color(c.color)
                    VStack(spacing: 5) {
                        HStack(spacing: 8) {
                            Circle().fill(color).frame(width: 8, height: 8)
                            Text(Palette.name(c.color))
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Text("\(c.done)/\(c.total) · \(Fmt.duration(c.doneMinutes))")
                                .font(.system(size: 12))
                                .foregroundStyle(T.sub)
                                .monospacedDigit()
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(T.fill)
                                Capsule().fill(color)
                                    .frame(width: max(0, min(1, c.rate)) * g.size.width)
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12).fill(T.side))
        }
    }

    private func remainingSection(_ s: WeeklySummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("REMAINING")
                    .font(.system(size: 11, weight: .bold)).tracking(0.8)
                    .foregroundStyle(T.sub)
                Spacer()
                Text("\(s.remaining.count) left")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(T.mute)
            }

            VStack(spacing: 4) {
                ForEach(s.remaining.prefix(10)) { o in
                    let c = Palette.color(o.task.color)
                    HStack(spacing: 10) {
                        CheckBox(done: o.done, color: c, size: 15) {
                            model.toggle(o)
                        }
                        Text(o.task.title)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Spacer()
                        Text(Day.format(o.day, "EEE d"))
                            .font(.system(size: 12))
                            .foregroundStyle(T.sub)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: 8).fill(c.opacity(0.1)))
                }
                if s.remaining.count > 10 {
                    Text("+ \(s.remaining.count - 10) more unticked")
                        .font(.system(size: 12))
                        .foregroundStyle(T.mute)
                        .padding(.top, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func footer(_ s: WeeklySummary) -> some View {
        HStack {
            Button {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(s.markdown(), forType: .string)
                model.showToast(Toast(title: "Copied summary", body: s.dateRangeTitle))
            } label: {
                Label("Copy Markdown", systemImage: "doc.on.doc")
            }
            .buttonStyle(PillStyle())

            Spacer()

            Button("Done") { dismiss() }
                .buttonStyle(PillStyle(primary: true))
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }
}
