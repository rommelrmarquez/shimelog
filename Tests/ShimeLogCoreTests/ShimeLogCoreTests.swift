import Carbon.HIToolbox
import Foundation
import Testing
@testable import ShimeLogCore

private func utcCalendar() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private func date(_ s: String) -> Date {
    ISO8601DateFormatter().date(from: s)!
}

private func tempStore() -> EntryStore {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("shimelog-tests-\(UUID().uuidString)", isDirectory: true)
    return EntryStore(directory: dir, calendar: utcCalendar())
}

private func entry(_ end: String, _ minutes: Int, _ task: String, _ note: String = "") -> Entry {
    let e = date(end)
    return Entry(start: e.addingTimeInterval(-Double(minutes) * 60), end: e, minutes: minutes, task: task, note: note)
}

@Suite struct EntryTests {
    @Test func emptyTaskBecomesUntagged() {
        #expect(entry("2026-12-11T09:15:00Z", 15, "   ").task == Entry.untagged)
    }

    @Test func editedKeepsEndAndMovesStart() {
        let e = entry("2026-12-11T09:30:00Z", 15, "FCX-1", "note")
        let m = e.edited(minutes: 45)
        #expect(m.id == e.id)
        #expect(m.minutes == 45)
        #expect(m.end == e.end)
        #expect(m.start == date("2026-12-11T08:45:00Z"))
        #expect(m.task == "FCX-1" && m.note == "note")
    }

    @Test func editedCleansUpTaskAndClampsMinutes() {
        let e = entry("2026-12-11T09:30:00Z", 15, "FCX-1", "note")
        #expect(e.edited(task: "  FCX-2 ").task == "FCX-2")
        #expect(e.edited(task: "   ").task == Entry.untagged)
        #expect(e.edited(task: "FCX-2").start == e.start)
        #expect(e.edited(minutes: 0).minutes == 1)
        #expect(e.edited(minutes: 99_999).minutes == Entry.maxMinutes)
    }

    @Test func trimsTaskAndNote() {
        let e = entry("2026-12-11T09:15:00Z", 15, " FCX-1 ", "  hi \n")
        #expect(e.task == "FCX-1")
        #expect(e.note == "hi")
    }
}

@Suite struct EntryStoreTests {
    @Test func roundTripsEntriesPerDay() throws {
        let store = tempStore()
        let a = entry("2026-12-11T09:15:00Z", 15, "FCX-1", "first")
        let b = entry("2026-12-11T09:30:00Z", 15, "FCX-2", "second")
        let c = entry("2026-12-12T09:15:00Z", 15, "FCX-1", "next day")
        try store.append(b)
        try store.append(a)
        try store.append(c)

        #expect(store.entries(on: date("2026-12-11T12:00:00Z")) == [a, b])
        #expect(store.entries(on: date("2026-12-12T12:00:00Z")) == [c])
        #expect(store.fileName(for: a.end) == "2026-12-11.jsonl")
    }

    @Test func deletesOneEntry() throws {
        let store = tempStore()
        let a = entry("2026-12-11T09:15:00Z", 15, "FCX-1")
        let b = entry("2026-12-11T09:30:00Z", 15, "FCX-2")
        try store.append(a)
        try store.append(b)
        try store.delete(id: a.id, on: a.end)
        #expect(store.entries(on: a.end) == [b])
        try store.delete(id: b.id, on: b.end)
        #expect(store.entries(on: b.end).isEmpty)
    }

    @Test func updatesOneEntry() throws {
        let store = tempStore()
        let a = entry("2026-12-11T09:15:00Z", 15, "FC-1", "old note")
        let b = entry("2026-12-11T09:30:00Z", 15, "FC-2", "other")
        try store.append(a)
        try store.append(b)
        var edited = a
        edited.note = "new note"
        try store.update(edited)
        #expect(store.entries(on: a.end) == [edited, b])
    }

    @Test func recentTasksAreDistinctNewestFirst() throws {
        let store = tempStore()
        try store.append(entry("2026-12-10T09:00:00Z", 15, "OLD"))
        try store.append(entry("2026-12-11T09:00:00Z", 15, "FCX-1"))
        try store.append(entry("2026-12-11T09:15:00Z", 15, ""))
        try store.append(entry("2026-12-11T09:30:00Z", 15, "FCX-2"))
        try store.append(entry("2026-12-11T09:45:00Z", 15, "FCX-1"))
        let tasks = store.recentTasks(now: date("2026-12-11T18:00:00Z"))
        #expect(tasks == ["FCX-1", "FCX-2", "OLD"])
    }

    @Test func skipsCorruptLines() throws {
        let store = tempStore()
        let a = entry("2026-12-11T09:15:00Z", 15, "FCX-1")
        try store.append(a)
        let handle = try FileHandle(forWritingTo: store.fileURL(for: a.end))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("not json\n".utf8))
        try handle.close()
        #expect(store.entries(on: a.end) == [a])
    }
}

@Suite struct SummaryTests {
    @Test func groupsAndTotalsByTask() {
        let s = Summary(day: date("2026-12-11T00:00:00Z"), entries: [
            entry("2026-12-11T09:15:00Z", 15, "FCX-1", "a"),
            entry("2026-12-11T09:30:00Z", 15, "FCX-2", "b"),
            entry("2026-12-11T09:45:00Z", 30, "FCX-1", "c"),
        ])
        #expect(s.tasks.map(\.task) == ["FCX-1", "FCX-2"])
        #expect(s.tasks[0].minutes == 45)
        #expect(s.tasks[0].entries.map(\.note) == ["a", "c"])
        #expect(s.totalMinutes == 60)
    }

    @Test func formatsDurations() {
        #expect(Summary.decimalHours(105) == "1.75h")
        #expect(Summary.decimalHours(20) == "0.33h")
        #expect(Summary.hoursMinutes(105) == "1h 45m")
        #expect(Summary.hoursMinutes(45) == "45m")
        #expect(Summary.hoursMinutes(120) == "2h")
    }

    @Test func plainTextExport() {
        let s = Summary(day: date("2026-12-11T00:00:00Z"), entries: [
            entry("2026-12-11T09:15:00Z", 90, "FCX-123", "fixed login redirect"),
            entry("2026-12-11T10:45:00Z", 60, "FCX-123", "code review"),
            entry("2026-12-11T11:00:00Z", 15, "", "standup\nnotes"),
        ])
        let expected = """
        2026-12-11 — 2.75h
        FCX-123   2.50h
          - fixed login redirect
          - code review
        Untagged  0.25h
          - standup / notes
        """
        #expect(s.plainText(calendar: utcCalendar()) == expected)
    }
}

@Suite struct HotKeyTests {
    private func tempDefaults() -> UserDefaults {
        let name = "shimelog-tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func defaultIsControlOptionP() {
        #expect(HotKey.defaultPause.keyCode == UInt32(kVK_ANSI_P))
        #expect(HotKey.defaultPause.displayString == "⌃⌥P")
    }

    @Test func displayOrderMatchesMacMenus() {
        let all = HotKey(keyCode: 0, modifiers: UInt32(cmdKey | shiftKey | optionKey | controlKey), keyLabel: "A")
        #expect(all.displayString == "⌃⌥⇧⌘A")
        let f5 = HotKey(keyCode: UInt32(kVK_F5), modifiers: UInt32(cmdKey), keyLabel: HotKey.specialLabel(for: kVK_F5)!)
        #expect(f5.displayString == "⌘F5")
    }

    @Test func needsCommandOptionOrControl() {
        #expect(!HotKey.isAllowed(modifiers: 0))
        #expect(!HotKey.isAllowed(modifiers: UInt32(shiftKey)))
        #expect(HotKey.isAllowed(modifiers: UInt32(optionKey | shiftKey)))
    }

    @Test func settingDefaultsSavesAndClears() {
        let d = tempDefaults()
        #expect(PauseHotKeySetting.load(from: d) == HotKey.defaultPause)
        let custom = HotKey(keyCode: UInt32(kVK_ANSI_L), modifiers: UInt32(cmdKey | shiftKey), keyLabel: "L")
        PauseHotKeySetting.save(custom, to: d)
        #expect(PauseHotKeySetting.load(from: d) == custom)
        PauseHotKeySetting.save(nil, to: d)
        #expect(PauseHotKeySetting.load(from: d) == nil)
    }
}
