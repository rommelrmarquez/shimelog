import Foundation

/// Stores entries as JSON lines, one file per local calendar day: `YYYY-MM-DD.jsonl`.
public struct EntryStore: Sendable {
    public let directory: URL
    private let calendar: Calendar

    /// `SHIMELOG_DATA_DIR` overrides the folder, for testing the app without touching real data.
    public static var defaultDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["SHIMELOG_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("ShimeLog", isDirectory: true)
    }

    public init(directory: URL = EntryStore.defaultDirectory, calendar: Calendar = .current) {
        self.directory = directory
        self.calendar = calendar
    }

    // MARK: - Files

    public func fileName(for day: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d.jsonl", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public func fileURL(for day: Date) -> URL {
        directory.appendingPathComponent(fileName(for: day))
    }

    private static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    private static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    // MARK: - Read / write

    /// Appends an entry to the file of the day it ended on.
    public func append(_ entry: Entry) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var line = try Self.makeEncoder().encode(entry)
        line.append(0x0A) // newline
        let url = fileURL(for: entry.end)
        if FileManager.default.fileExists(atPath: url.path) {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
        } else {
            try line.write(to: url, options: .atomic)
        }
    }

    /// All entries saved on the given day, oldest first. Lines that fail to parse are skipped.
    public func entries(on day: Date) -> [Entry] {
        guard let data = try? Data(contentsOf: fileURL(for: day)) else { return [] }
        let decoder = Self.makeDecoder()
        return data.split(separator: 0x0A)
            .compactMap { try? decoder.decode(Entry.self, from: Data($0)) }
            .sorted { $0.end < $1.end }
    }

    /// Removes one entry from the given day's file.
    public func delete(id: UUID, on day: Date) throws {
        let remaining = entries(on: day).filter { $0.id != id }
        try rewrite(remaining, on: day)
    }

    /// Replaces the stored entry that has the same id (looked up in the file of the day it ended on).
    public func update(_ entry: Entry) throws {
        var all = entries(on: entry.end)
        guard let index = all.firstIndex(where: { $0.id == entry.id }) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        all[index] = entry
        try rewrite(all, on: entry.end)
    }

    private func rewrite(_ entries: [Entry], on day: Date) throws {
        let url = fileURL(for: day)
        if entries.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let encoder = Self.makeEncoder()
        var data = Data()
        for entry in entries {
            data.append(try encoder.encode(entry))
            data.append(0x0A)
        }
        try data.write(to: url, options: .atomic)
    }

    /// Distinct task names used recently, most recent first, excluding "Untagged".
    public func recentTasks(days: Int = 14, limit: Int = 15, now: Date = Date()) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            for entry in entries(on: day).reversed() where entry.task != Entry.untagged {
                if seen.insert(entry.task).inserted {
                    result.append(entry.task)
                    if result.count >= limit { return result }
                }
            }
        }
        return result
    }
}
