import AppKit
import Carbon.HIToolbox
import Observation
import ShimeLogCore
import os

private let log = Logger(subsystem: "app.shimelog.ShimeLog", category: "hotkey")

extension HotKey {
    /// The shortcut typed in `event`, or nil if it has no ⌘, ⌥ or ⌃.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: UInt32 = 0
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        guard HotKey.isAllowed(modifiers: mods) else { return nil }

        let label = HotKey.specialLabel(for: Int(event.keyCode))
            ?? event.charactersIgnoringModifiers?.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(
            keyCode: UInt32(event.keyCode),
            modifiers: mods,
            keyLabel: (label?.isEmpty == false ? label! : "Key \(event.keyCode)")
        )
    }
}

/// Owns the global Pause/Resume shortcut: registers it with macOS (Carbon hot keys work from
/// any app and need no Accessibility permission) and records a new one from Settings.
@MainActor
@Observable
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    /// nil = no shortcut.
    private(set) var pauseHotKey: HotKey?
    private(set) var isRecording = false
    /// Shown in Settings when the shortcut can't be used.
    private(set) var problem: String?

    @ObservationIgnored private var hotKeyRef: EventHotKeyRef?
    @ObservationIgnored private var handlerInstalled = false
    @ObservationIgnored private var recordMonitor: Any?
    @ObservationIgnored private var windowObservers: [NSObjectProtocol] = []
    @ObservationIgnored fileprivate weak var recordWindow: NSWindow?

    private static let signature: OSType = 0x5348_4C47 // 'SHLG'
    private static let pauseID: UInt32 = 1

    private init() {
        pauseHotKey = PauseHotKeySetting.load()
    }

    func start() {
        installHandler()
        register()
    }

    // MARK: - Registration

    @discardableResult
    private func register() -> Bool {
        unregister()
        problem = nil
        guard let hotKey = pauseHotKey else { return true }
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: Self.pauseID)
        let status = RegisterEventHotKey(hotKey.keyCode, hotKey.modifiers, id, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else {
            log.error("could not register \(hotKey.displayString, privacy: .public): \(status)")
            problem = "\(hotKey.displayString) is already used by another app. Pick another shortcut."
            return false
        }
        hotKeyRef = ref
        log.info("registered \(hotKey.displayString, privacy: .public)")
        return true
    }

    private func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            let err = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &id
            )
            if err == noErr, id.signature == HotKeyCenter.signature, id.id == HotKeyCenter.pauseID {
                // Carbon delivers hot keys on the main thread.
                MainActor.assumeIsolated { HotKeyCenter.shared.pausePressed() }
            }
            return noErr
        }, 1, &spec, nil, nil)
        handlerInstalled = status == noErr
        if status != noErr { log.error("could not install hot key handler: \(status)") }
    }

    private func pausePressed() {
        log.info("pause hot key pressed")
        let scheduler = ReminderScheduler.shared
        scheduler.togglePause()
        if scheduler.isPaused {
            Banner.shared.show("Reminders paused", systemImage: "pause.circle.fill")
        } else {
            Banner.shared.show("Reminders resumed", systemImage: "play.circle.fill")
        }
    }

    // MARK: - Changing the shortcut

    /// Saves and registers `hotKey` (nil removes the shortcut). If macOS refuses it, the old
    /// shortcut is kept and `problem` explains why.
    func set(_ hotKey: HotKey?) {
        let old = pauseHotKey
        pauseHotKey = hotKey
        if register() {
            PauseHotKeySetting.save(hotKey)
        } else {
            let message = problem
            pauseHotKey = old
            register()
            problem = message
        }
    }

    /// Listens for the next key combination typed in ShimeLog's own windows.
    /// Esc cancels; Delete removes the shortcut.
    func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        problem = nil
        unregister() // so pressing the current shortcut records it instead of pausing
        let window = NSApp.keyWindow
        recordWindow = window
        recordMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Only keys typed in the window that started recording (Settings) count;
            // e.g. the check-in popup keeps working normally.
            let handled = MainActor.assumeIsolated { () -> Bool in
                let center = HotKeyCenter.shared
                guard event.window === center.recordWindow else { return false }
                center.handleRecording(event)
                return true
            }
            return handled ? nil : event // swallow keys typed into Settings while recording
        }
        // Give up if Settings closes or you switch elsewhere, so the shortcut isn't left off.
        if let window {
            windowObservers = [NSWindow.willCloseNotification, NSWindow.didResignKeyNotification].map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { _ in
                    MainActor.assumeIsolated { HotKeyCenter.shared.stopRecording() }
                }
            }
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        if let recordMonitor { NSEvent.removeMonitor(recordMonitor) }
        recordMonitor = nil
        windowObservers.forEach { NotificationCenter.default.removeObserver($0) }
        windowObservers = []
        recordWindow = nil
        if hotKeyRef == nil { register() }
    }

    private func handleRecording(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        if mods.isEmpty, event.keyCode == UInt16(kVK_Escape) {
            stopRecording()
            return
        }
        if mods.isEmpty, event.keyCode == UInt16(kVK_Delete) || event.keyCode == UInt16(kVK_ForwardDelete) {
            stopRecording()
            set(nil)
            return
        }
        guard let hotKey = HotKey(event: event) else {
            problem = "Use at least one of ⌘, ⌥ or ⌃ in the shortcut."
            NSSound.beep()
            return
        }
        stopRecording()
        set(hotKey)
    }
}
