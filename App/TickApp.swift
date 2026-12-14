import SwiftUI
import AppKit
import UserNotifications
import ServiceManagement

@main
struct TickApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared
    @AppStorage("theme") private var theme = "system"

    private var scheme: ColorScheme? {
        switch theme {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup("Tick", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 960, minHeight: 620)
                .preferredColorScheme(scheme)
                .modifier(MainWindowOpener())
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
        .commands { TickCommands(model: model) }

        MenuBarExtra {
            MenuBarView()
                .environment(model)
                .preferredColorScheme(scheme)
        } label: {
            Image(systemName: "square.grid.2x2.fill")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
                .preferredColorScheme(scheme)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Set by "Quit Tick" in the menu bar panel; ⌘Q otherwise just hides Tick to the menu bar.
    static var reallyQuit = false

    /// Captured from SwiftUI's `openWindow` so AppKit callbacks (widget/Dock clicks) can reopen the main window.
    static var openMainWindow: (() -> Void)?

    static var keepInMenuBar: Bool {
        UserDefaults.standard.object(forKey: "keepInMenuBar") as? Bool ?? true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        Notifier.setUp()
        Notifier.reschedule(AppModel.shared.tasks)
        LocalServer.shared.start() // for the Claude connector (MCP)

        // First launch: start at login so the menu bar item is always there.
        if !UserDefaults.standard.bool(forKey: "didSetUpLogin") {
            UserDefaults.standard.set(true, forKey: "didSetUpLogin")
            try? SMAppService.mainApp.register()
        }

        // Never block logout, restart or shutdown.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main) { _ in
            AppDelegate.reallyQuit = true
        }

        // When the last window closes, drop the Dock icon but keep running in the menu bar.
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                let anyOpen = NSApp.windows.contains { $0.isVisible && $0.canBecomeMain }
                if !anyOpen && AppDelegate.keepInMenuBar { NSApp.setActivationPolicy(.accessory) }
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if AppDelegate.reallyQuit || !AppDelegate.keepInMenuBar { return .terminateNow }
        if let ev = NSAppleEventManager.shared().currentAppleEvent,
           ev.attributeDescriptor(forKeyword: AEKeyword(0x7768_793F) /* keyAEQuitReason "why?" */) != nil {
            return .terminateNow // system is logging out / restarting
        }
        for w in NSApp.windows where w.isVisible && w.canBecomeMain { w.close() }
        NSApp.setActivationPolicy(.accessory)
        return .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Self.showMainWindow { Self.openMainWindow?() }
        return Self.openMainWindow == nil
    }

    func application(_ application: NSApplication, continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([NSUserActivityRestoring]) -> Void) -> Bool {
        Self.showMainWindow { Self.openMainWindow?() }
        return true
    }

    /// Bring the main window back (from the menu bar, Dock, or widget).
    static func showMainWindow(_ open: () -> Void) {
        NSApp.setActivationPolicy(.regular)
        if let w = NSApp.windows.first(where: { $0.canBecomeMain && $0.identifier?.rawValue.hasPrefix("main") == true }) {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
        } else {
            open()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppModel.shared.reloadIfChanged()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let content = response.notification.request.content
        let info = content.userInfo
        let action = response.actionIdentifier
        if let idString = info["id"] as? String, let id = UUID(uuidString: idString), let day = info["day"] as? String {
            DispatchQueue.main.async {
                if action == Notifier.doneAction { AppModel.shared.markDone(id, day: day) }
                if action == Notifier.snoozeAction { Notifier.snooze(content) }
            }
        }
        completionHandler()
    }
}

private struct MainWindowOpener: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            AppDelegate.openMainWindow = { openWindow(id: "main") }
        }
    }
}

struct TickCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Task") { model.newTask() }
                .keyboardShortcut("n")
            Button("Quick Add…") { model.quickAddOpen = true }
                .keyboardShortcut("k")
        }
        CommandMenu("Go") {
            Button("Today") { model.goToday() }
                .keyboardShortcut("t")
            Button("Previous") { model.step(-1) }
                .keyboardShortcut(.leftArrow)
            Button("Next") { model.step(1) }
                .keyboardShortcut(.rightArrow)
            Divider()
            Button("Day") { model.mode = .day }
                .keyboardShortcut("1")
            Button("3 Days") { model.mode = .three }
                .keyboardShortcut("3")
            Button("Week") { model.mode = .week }
                .keyboardShortcut("7")
            Divider()
            Button("Weekly Summary…") { model.weeklySummaryOpen = true }
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
    }
}
