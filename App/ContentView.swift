import SwiftUI
import AppKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("clock", store: SharedDefaults.store) private var clock = "system"

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            SidebarView()
            Rectangle().fill(T.line).frame(width: 1)
            VStack(spacing: 0) {
                ToolbarRow()
                if !model.carryOver.isEmpty { CarryBanner() }
                CalendarArea().id(clock)
            }
            .background(T.bg)
        }
        .ignoresSafeArea()
        .background(T.bg)
        .foregroundStyle(T.text)
        .overlay(alignment: .topTrailing) {
            if let t = model.toast {
                ToastView(toast: t)
                    .padding(.top, 76)
                    .padding(.trailing, 24)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(item: $model.editor) { e in
            TaskEditor(state: e).environment(model)
        }
        .sheet(isPresented: $model.quickAddOpen) {
            QuickAddView().environment(model)
        }
        .sheet(isPresented: $model.weeklySummaryOpen) {
            WeeklySummaryView().environment(model)
        }
    }
}

struct PillStyle: ButtonStyle {
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(height: 32)
            .foregroundStyle(primary ? T.inkText : T.text)
            .background(RoundedRectangle(cornerRadius: 9).fill(primary ? T.ink : T.fill))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}

struct ToolbarRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 14) {
            (Text(model.monthTitle.0 + " ").foregroundColor(T.text)
             + Text(model.monthTitle.1).foregroundColor(T.mute).fontWeight(.medium))
                .font(.system(size: 22, weight: .bold))

            HStack(spacing: 2) {
                arrow("chevron.left", "Previous") { model.step(-1) }
                arrow("chevron.right", "Next") { model.step(1) }
            }

            Button("Today") { model.goToday() }.buttonStyle(PillStyle())

            Spacer()

            Button { model.quickAddOpen = true } label: {
                Label("Quick add", systemImage: "text.cursor")
            }
            .buttonStyle(PillStyle())
            .help("Quick add (⌘K)")

            Segmented(options: ViewMode.allCases.map { ($0, $0.label) }, value: $model.mode)
                .frame(width: 240)

            Button { model.newTask() } label: {
                Label("New task", systemImage: "plus")
            }
            .buttonStyle(PillStyle(primary: true))
            .help("New task (⌘N)")
        }
        .padding(.horizontal, 24)
        .frame(height: 64)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    private func arrow(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(label)
    }
}

struct CarryBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.carryOver
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(items.count) unfinished from earlier")
                    .font(.system(size: 13, weight: .bold))
                Text(items.prefix(4).map(\.title).joined(separator: ", "))
                    .font(.system(size: 12))
                    .foregroundStyle(T.sub)
                    .lineLimit(1)
            }
            Spacer()
            Button("Skip") { model.dismissCarryOver() }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(T.sub)
            Button("Move to today") { model.moveCarryOverToToday() }
                .buttonStyle(PillStyle(primary: true))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(T.side))
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
    }
}

struct ToastView: View {
    let toast: Toast

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 20, weight: .semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text(toast.title).font(.system(size: 14, weight: .bold))
                Text(toast.body).font(.system(size: 12)).opacity(0.75)
            }
        }
        .foregroundStyle(T.inkText)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 300, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(T.ink))
        .shadow(color: .black.opacity(0.2), radius: 20, y: 10)
        .accessibilityElement(children: .combine)
    }
}
