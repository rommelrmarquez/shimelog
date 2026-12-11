import Foundation
import ShimeLogCore

/// The app used to be called Nippo. Carry its data folder and interval setting over once.
@MainActor
enum LegacyMigration {
    private static let oldBundleID = "app.nippo.Nippo"

    static func run() {
        let fm = FileManager.default
        let newDir = EntryStore.defaultDirectory
        let oldDir = newDir.deletingLastPathComponent().appendingPathComponent("Nippo", isDirectory: true)
        if fm.fileExists(atPath: oldDir.path), !fm.fileExists(atPath: newDir.path) {
            try? fm.moveItem(at: oldDir, to: newDir)
        }

        let key = ReminderScheduler.intervalKey
        let ownDomain = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }
        if ownDomain?[key] == nil,
           let old = UserDefaults.standard.persistentDomain(forName: oldBundleID)?[key] as? Int {
            UserDefaults.standard.set(old, forKey: key)
        }
    }
}
