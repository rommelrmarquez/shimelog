import AppKit
import SwiftUI

/// A panel that can take keyboard focus when clicked, without activating the whole app.
private final class PromptNSPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    /// Esc closes the panel, which counts as Skip.
    override func cancelOperation(_ sender: Any?) { close() }
}

/// Hosts `PromptView` in a floating panel and reports exactly one result.
@MainActor
final class PromptPanelController: NSObject, NSWindowDelegate {
    private let panel: NSPanel
    private var onFinish: ((PromptResult) -> Void)?

    init(
        task: String,
        minutes: Int,
        recentTasks: [String],
        onFinish: @escaping (PromptResult) -> Void
    ) {
        self.onFinish = onFinish
        panel = PromptNSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 90),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        let view = PromptView(
            task: task,
            minutes: minutes,
            recentTasks: recentTasks
        ) { [weak self] result in
            self?.finish(result)
        }
        panel.contentViewController = NSHostingController(rootView: view)
        panel.title = "ShimeLog"
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        panel.center()
    }

    func show(activate: Bool) {
        if activate {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    private func finish(_ result: PromptResult) {
        guard let callback = onFinish else { return }
        onFinish = nil
        panel.close()
        callback(result)
    }

    /// Closing with the red button counts as Skip.
    func windowWillClose(_ notification: Notification) {
        guard let callback = onFinish else { return }
        onFinish = nil
        callback(.skip)
    }
}
