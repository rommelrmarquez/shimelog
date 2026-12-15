import AppKit
import SwiftUI

/// A short "Reminders paused" message that fades out, like the volume HUD.
/// It never takes focus or clicks.
@MainActor
final class Banner {
    static let shared = Banner()

    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    func show(_ text: String, systemImage: String) {
        let content = HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
            Text(text)
                .font(.headline)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .padding(8) // room for the shadow

        // A fresh window each time, with its size fixed up front: re-filling one window with
        // a self-sizing hosting view caused an endless layout loop, which crashed the app.
        hideTask?.cancel()
        panel?.orderOut(nil)

        let hosting = NSHostingView(rootView: content)
        hosting.sizingOptions = []
        let size = hosting.fittingSize

        // Show it on the screen the pointer is on, in the lower part like the system HUDs.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        let frame = NSRect(
            x: visible.midX - size.width / 2,
            y: visible.minY + visible.height * 0.16,
            width: size.width,
            height: size.height
        )
        let panel = makePanel(frame: frame)
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        self.panel = panel

        panel.alphaValue = 1
        panel.orderFrontRegardless()

        hideTask = Task { [weak panel] in
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled, let panel else { return }
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.35
                panel.animator().alphaValue = 0
            }
            if !Task.isCancelled { panel.orderOut(nil) }
        }
    }

    private func makePanel(frame: NSRect) -> NSPanel {
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return panel
    }
}
