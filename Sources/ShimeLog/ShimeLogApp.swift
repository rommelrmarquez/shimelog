import AppKit
import SwiftUI

@main
struct ShimeLogApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(scheduler: .shared)
        } label: {
            Image(systemName: ReminderScheduler.shared.isPaused ? "pause.circle" : "checklist")
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // No Dock icon, even when run as a bare executable via `swift run`.
        NSApp.setActivationPolicy(.accessory)
        LegacyMigration.run()
        ReminderScheduler.shared.start()
        HotKeyCenter.shared.start()
    }
}

struct MenuContent: View {
    let scheduler: ReminderScheduler

    var body: some View {
        Text(statusText)
        Divider()
        Button("Log Now…") { scheduler.showPrompt(activate: true) }
            .keyboardShortcut("l")
        // The global shortcut works from any app, so it's shown in the title rather than as
        // a menu key equivalent (which would also fire while the menu is open).
        Button(pauseTitle) { scheduler.togglePause() }
        Divider()
        Button("Summary…") { WindowManager.shared.showSummary(scheduler: scheduler) }
            .keyboardShortcut("s")
        Button("Settings…") { WindowManager.shared.showSettings(scheduler: scheduler) }
            .keyboardShortcut(",")
        Divider()
        Button("Quit ShimeLog") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var pauseTitle: String {
        let title = scheduler.isPaused ? "Resume Reminders" : "Pause Reminders"
        guard let hotKey = HotKeyCenter.shared.pauseHotKey else { return title }
        return "\(title)   \(hotKey.displayString)"
    }

    private var statusText: String {
        if scheduler.isPaused { return "Reminders paused" }
        if scheduler.isPrompting { return "Waiting for your answer" }
        if scheduler.isAway { return "Away (timer stopped)" }
        if let next = scheduler.nextFire {
            return "Next check-in at \(next.formatted(date: .omitted, time: .shortened))"
        }
        return "Idle"
    }
}

/// Opens the summary and settings windows (plain AppKit windows, so a menu bar app can show them reliably).
@MainActor
final class WindowManager {
    static let shared = WindowManager()
    private var windows: [String: NSWindow] = [:]

    func showSummary(scheduler: ReminderScheduler) {
        show(id: "summary", title: "ShimeLog Summary", resizable: true) {
            SummaryView(scheduler: scheduler)
        }
    }

    func showSettings(scheduler: ReminderScheduler) {
        show(id: "settings", title: "ShimeLog Settings", resizable: false) {
            SettingsView(scheduler: scheduler)
        }
    }

    private func show<V: View>(id: String, title: String, resizable: Bool, @ViewBuilder content: () -> V) {
        // Recreate the content each time so the view starts fresh (e.g. summary opens on today).
        let controller = NSHostingController(rootView: content())
        let window: NSWindow
        if let existing = windows[id] {
            window = existing
            window.contentViewController = controller
        } else {
            window = NSWindow(contentViewController: controller)
            window.title = title
            window.isReleasedWhenClosed = false
            if !resizable { window.styleMask.remove(.resizable) }
            window.center()
            windows[id] = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
