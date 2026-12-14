import SwiftUI

/// Rounded-square checkbox in the task's colour.
struct CheckBox: View {
    let done: Bool
    let color: Color
    var size: CGFloat = 16
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: size * 0.32)
                .fill(done ? color : T.bg)
                .overlay(RoundedRectangle(cornerRadius: size * 0.32).strokeBorder(color, lineWidth: 1.6))
                .overlay {
                    if done {
                        Image(systemName: "checkmark")
                            .font(.system(size: size * 0.6, weight: .heavy))
                            .foregroundStyle(T.bg)
                    }
                }
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? "Mark not done" : "Mark done")
    }
}

/// Pill used for duration / repeat options.
struct Chip: View {
    let label: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .foregroundStyle(on ? T.inkText : T.text)
                .background(Capsule().fill(on ? T.ink : Color.clear))
                .overlay(Capsule().strokeBorder(on ? Color.clear : T.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Grey-track segmented control matching the design.
struct Segmented<V: Hashable>: View {
    let options: [(V, String)]
    @Binding var value: V
    var height: CGFloat = 28

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { i in
                let opt = options[i]
                Button { value = opt.0 } label: {
                    Text(opt.1)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .foregroundStyle(value == opt.0 ? T.text : T.sub)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(value == opt.0 ? T.card : Color.clear)
                                .shadow(color: .black.opacity(value == opt.0 ? 0.08 : 0), radius: 1.5, y: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10).fill(T.fill))
    }
}

struct SwatchRow: View {
    @Binding var selection: String
    var size: CGFloat = 24

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Palette.keys, id: \.self) { k in
                Button { selection = k } label: {
                    Circle()
                        .fill(Palette.color(k))
                        .frame(width: size, height: size)
                        .padding(3)
                        .overlay(Circle().strokeBorder(selection == k ? Palette.color(k) : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .help(Palette.name(k))
                .accessibilityLabel(Palette.name(k))
            }
        }
    }
}

/// 13-week streak grid: columns are weeks, rows Monday → Sunday.
struct HeatGrid: View {
    let info: StreakInfo
    var cell: CGFloat = 11
    var gap: CGFloat = 3
    var weeks: Int = 13

    var body: some View {
        let today = Day.today
        let start = Day.add(Day.startOfWeek(today), -(weeks - 1) * 7)
        HStack(spacing: gap) {
            ForEach(0..<weeks, id: \.self) { w in
                VStack(spacing: gap) {
                    ForEach(0..<7, id: \.self) { d in
                        let day = Day.add(start, w * 7 + d)
                        RoundedRectangle(cornerRadius: cell * 0.27)
                            .fill(day > today ? Color.clear : T.heatColor(info.level(day)))
                            .overlay(
                                RoundedRectangle(cornerRadius: cell * 0.27)
                                    .strokeBorder(day == today ? T.red : .clear, lineWidth: 1.5)
                            )
                            .frame(width: cell, height: cell)
                            .help(day > today ? "" : "\(Day.format(day, "EEE d MMM")): \(levelName(info.level(day)))")
                    }
                }
            }
        }
    }

    private func levelName(_ l: Int) -> String {
        switch l {
        case 3: return "all done"
        case 2: return "most done"
        case 1: return "some done"
        case 0: return "none done"
        default: return "no tasks"
        }
    }
}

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
