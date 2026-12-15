import Carbon.HIToolbox
import Foundation

/// A global keyboard shortcut: a virtual key code plus Carbon modifier flags.
public struct HotKey: Codable, Equatable, Sendable {
    /// Virtual key code (`kVK_…`).
    public var keyCode: UInt32
    /// Carbon modifier mask: `cmdKey`, `optionKey`, `controlKey`, `shiftKey`.
    public var modifiers: UInt32
    /// What the key is called on screen, e.g. "P", "F5", "Space".
    public var keyLabel: String

    public init(keyCode: UInt32, modifiers: UInt32, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    /// ⌃⌥P: unused by macOS, the common window managers (Rectangle, Magnet) and editors.
    public static let defaultPause = HotKey(
        keyCode: UInt32(kVK_ANSI_P),
        modifiers: UInt32(controlKey | optionKey),
        keyLabel: "P"
    )

    /// A global shortcut needs at least one of ⌘, ⌥ or ⌃, so plain typing never triggers it.
    public static func isAllowed(modifiers: UInt32) -> Bool {
        modifiers & UInt32(cmdKey | optionKey | controlKey) != 0
    }

    /// "⌃⌥⇧⌘P", in the order macOS menus use.
    public var displayString: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + keyLabel
    }

    /// Names for keys that don't type a visible character.
    public static func specialLabel(for keyCode: Int) -> String? {
        let names: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "⎋",
            kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
            kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17",
            kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
        ]
        return names[keyCode]
    }
}

/// Where the Pause/Resume shortcut is kept. No value saved means the default (⌃⌥P);
/// a saved `nil` means the user removed the shortcut.
public enum PauseHotKeySetting {
    public static let defaultsKey = "pauseHotKey"

    private struct Stored: Codable {
        var hotKey: HotKey?
    }

    public static func load(from defaults: UserDefaults = .standard) -> HotKey? {
        guard let data = defaults.data(forKey: defaultsKey),
              let stored = try? JSONDecoder().decode(Stored.self, from: data)
        else { return HotKey.defaultPause }
        return stored.hotKey
    }

    public static func save(_ hotKey: HotKey?, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(Stored(hotKey: hotKey)) {
            defaults.set(data, forKey: defaultsKey)
        }
    }
}
