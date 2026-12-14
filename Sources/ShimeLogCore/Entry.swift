import Foundation

/// One answer to "what did you do in the past N minutes?".
public struct Entry: Codable, Identifiable, Equatable, Sendable {
    public static let untagged = "Untagged"

    public var id: UUID
    /// When the logged period started.
    public var start: Date
    /// When the entry was saved (end of the logged period).
    public var end: Date
    /// Minutes credited to the task. May differ from `end - start` if the user edited it.
    public var minutes: Int
    public var task: String
    public var note: String

    public init(id: UUID = UUID(), start: Date, end: Date, minutes: Int, task: String, note: String) {
        self.id = id
        self.start = start
        self.end = end
        self.minutes = max(0, minutes)
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
        self.task = trimmed.isEmpty ? Entry.untagged : trimmed
        self.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Longest time one entry can be edited to.
    public static let maxMinutes = 24 * 60

    /// A copy with the given fields changed, cleaned up the same way as `init`
    /// (trimmed, empty task → "Untagged"). Edited minutes are kept within 1...`maxMinutes`,
    /// and `start` moves so the entry still ends at `end`.
    public func edited(task: String? = nil, note: String? = nil, minutes: Int? = nil) -> Entry {
        var newStart = start
        var newMinutes = self.minutes
        if let minutes {
            newMinutes = min(max(minutes, 1), Entry.maxMinutes)
            newStart = end.addingTimeInterval(-TimeInterval(newMinutes * 60))
        }
        return Entry(
            id: id,
            start: newStart,
            end: end,
            minutes: newMinutes,
            task: task ?? self.task,
            note: note ?? self.note
        )
    }
}
