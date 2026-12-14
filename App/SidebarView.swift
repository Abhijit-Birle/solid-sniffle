import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let streak = model.streak
        let todayOcc = model.occurrences(on: model.today)
        let done = todayOcc.filter(\.done).count

        VStack(alignment: .leading, spacing: 24) {
            MiniMonth()

            VStack(alignment: .leading, spacing: 10) {
                Text("STREAK")
                    .font(.system(size: 11, weight: .bold)).tracking(0.8)
                    .foregroundStyle(T.sub)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(streak.current)")
                        .font(.system(size: 36, weight: .bold))
                        .contentTransition(.numericText())
                    Text("days · best \(streak.best)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(T.sub)
                }
                HeatGrid(info: streak)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(T.card))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Today").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("\(done) of \(todayOcc.count)").font(.system(size: 12)).foregroundStyle(T.sub)
                }
                ProgressBar(value: todayOcc.isEmpty ? 0 : Double(done) / Double(todayOcc.count))
            }
            .padding(.horizontal, 4)

            WeeklySummaryCard()

            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.top, 44) // clear the window buttons
        .padding(.bottom, 16)
        .frame(width: 264)
        .frame(maxHeight: .infinity)
        .background(T.side)
    }
}

struct MiniMonth: View {
    @Environment(AppModel.self) private var model
    @State private var shown: String? = nil // first day of the month on display

    private var monthStart: String {
        let k = shown ?? model.selected
        return Day.add(k, 1 - Day.dayNumber(k))
    }

    var body: some View {
        let ms = monthStart
        let gridStart = Day.startOfWeek(ms)
        let monthPrefix = String(ms.prefix(7))
        let cols = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(Day.format(ms, "MMMM yyyy")).font(.system(size: 14, weight: .bold))
                Spacer()
                Button { shown = Day.add(ms, -1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel("Previous month")
                Button { shown = Day.add(ms, 32) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel("Next month")
            }
            .foregroundStyle(T.text)
            .padding(.horizontal, 4)

            LazyVGrid(columns: cols, spacing: 2) {
                ForEach(["M", "T", "W", "T", "F", "S", "S"].indices, id: \.self) { i in
                    Text(["M", "T", "W", "T", "F", "S", "S"][i])
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(T.mute)
                        .frame(height: 20)
                }
                ForEach(0..<42, id: \.self) { i in
                    let day = Day.add(gridStart, i)
                    let inMonth = day.hasPrefix(monthPrefix)
                    let isSel = day == model.selected
                    let isToday = day == model.today
                    let visible = model.visibleDays.contains(day)
                    let has = !model.occurrences(on: day).isEmpty
                    Button {
                        model.selected = day
                        shown = nil
                    } label: {
                        Text("\(Day.dayNumber(day))")
                            .font(.system(size: 12, weight: has ? .bold : .medium))
                            .foregroundStyle(isSel ? T.inkText : (isToday ? T.red : (inMonth ? T.text : T.mute)))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(isSel ? T.ink : (visible && model.mode != .day ? T.fill : Color.clear)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onChange(of: model.selected) { _, _ in shown = nil }
    }
}
