import Foundation

/// Time logged against one task on one day.
public struct TaskSummary: Equatable, Sendable, Identifiable {
    public var task: String
    public var minutes: Int
    /// The task's entries, oldest first.
    public var entries: [Entry]
    public var id: String { task }

    public var hoursText: String { Summary.decimalHours(minutes) }
    public var durationText: String { Summary.hoursMinutes(minutes) }
}

public struct Summary: Equatable, Sendable {
    public var day: Date
    /// Sorted by time spent, largest first; ties by task name.
    public var tasks: [TaskSummary]
    public var totalMinutes: Int { tasks.reduce(0) { $0 + $1.minutes } }

    public init(day: Date, entries: [Entry]) {
        self.day = day
        let grouped = Dictionary(grouping: entries, by: \.task)
        self.tasks = grouped.map { task, items in
            TaskSummary(
                task: task,
                minutes: items.reduce(0) { $0 + $1.minutes },
                entries: items.sorted { $0.end < $1.end }
            )
        }
        .sorted { ($0.minutes, $1.task) > ($1.minutes, $0.task) }
    }

    /// "1.75h"
    public static func decimalHours(_ minutes: Int) -> String {
        String(format: "%.2fh", Double(minutes) / 60.0)
    }

    /// "1h 45m", "45m", "2h"
    public static func hoursMinutes(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m)m"
        case (_, 0): return "\(h)h"
        default: return "\(h)h \(m)m"
        }
    }

    /// Plain text for pasting into a timesheet.
    public func plainText(calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        let date = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        var lines = ["\(date) — \(Summary.decimalHours(totalMinutes))"]
        let width = tasks.map(\.task.count).max() ?? 0
        for t in tasks {
            let padded = t.task.padding(toLength: width, withPad: " ", startingAt: 0)
            lines.append("\(padded)  \(t.hoursText)")
            for e in t.entries where !e.note.isEmpty {
                // Keep multi-line notes on one bullet.
                let note = e.note.split(whereSeparator: \.isNewline).joined(separator: " / ")
                lines.append("  - \(note)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
