import AppKit
import ShimeLogCore
import SwiftUI

struct SummaryView: View {
    let scheduler: ReminderScheduler

    @State private var day = Date()
    @State private var copied = false

    private var summary: Summary {
        _ = scheduler.revision // reload when entries change
        return Summary(day: day, entries: scheduler.store.entries(on: day))
    }

    var body: some View {
        let summary = summary
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button { shiftDay(-1) } label: { Image(systemName: "chevron.left") }
                DatePicker("", selection: $day, displayedComponents: .date)
                    .labelsHidden()
                    .fixedSize()
                Button { shiftDay(1) } label: { Image(systemName: "chevron.right") }
                Button("Today") { day = Date() }
                    .disabled(Calendar.current.isDateInToday(day))
                Spacer()
                Button {
                    copy(summary)
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .disabled(summary.tasks.isEmpty)
            }
            .padding(12)

            Divider()

            if summary.tasks.isEmpty {
                ContentUnavailableView(
                    "Nothing logged",
                    systemImage: "tray",
                    description: Text("Entries you save from the check-in popup show up here.")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(summary.tasks) { task in
                        Section {
                            ForEach(task.entries) { entry in
                                EntryRow(entry: entry,
                                         onEdit: { scheduler.update($0) },
                                         onDelete: { scheduler.delete(entry) })
                            }
                        } header: {
                            HStack {
                                Text(task.task).font(.headline)
                                Spacer()
                                Text("\(task.durationText)  ·  \(task.hoursText)")
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }

            Divider()

            HStack {
                Text("Total").font(.headline)
                Spacer()
                Text("\(Summary.hoursMinutes(summary.totalMinutes))  ·  \(Summary.decimalHours(summary.totalMinutes))")
                    .font(.headline)
                    .monospacedDigit()
            }
            .padding(12)
        }
        .frame(minWidth: 680, minHeight: 420)
    }

    private func shiftDay(_ days: Int) {
        day = Calendar.current.date(byAdding: .day, value: days, to: day) ?? day
    }

    private func copy(_ summary: Summary) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(summary.plainText(), forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

/// One entry. Task, minutes and activity are click-to-edit. They use bordered fields: in a
/// List, a plain field only takes clicks on its text, so an empty one was hard to click. Changes are saved when you press
/// Return or focus leaves the row (Tab between its own fields doesn't save yet, so an entry
/// doesn't jump to another task's section mid-edit). Esc undoes unsaved changes.
private struct EntryRow: View {
    let entry: Entry
    let onEdit: (Entry) -> Void
    let onDelete: () -> Void

    @State private var task: String
    @State private var minutes: String
    @State private var note: String
    @FocusState private var focus: Field?

    private enum Field { case task, minutes, note }

    init(entry: Entry, onEdit: @escaping (Entry) -> Void, onDelete: @escaping () -> Void) {
        self.entry = entry
        self.onEdit = onEdit
        self.onDelete = onDelete
        _task = State(initialValue: entry.task)
        _minutes = State(initialValue: String(entry.minutes))
        _note = State(initialValue: entry.note)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(entry.start.formatted(date: .omitted, time: .shortened))–\(entry.end.formatted(date: .omitted, time: .shortened))")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 130, alignment: .leading)
            TextField("TASK-1234", text: $task)
                .textFieldStyle(.roundedBorder)
                .focused($focus, equals: .task)
                .frame(width: 110, alignment: .leading)
                .help("Click to edit the task")
            HStack(spacing: 3) {
                TextField("15", text: $minutes)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 44)
                    .focused($focus, equals: .minutes)
                    .help("Click to edit the minutes")
                Text("m").foregroundStyle(.secondary)
            }
            .frame(width: 62, alignment: .trailing)
            TextField("Activity", text: $note)
                .textFieldStyle(.roundedBorder)
                .focused($focus, equals: .note)
                .help("Click to edit the activity")
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Delete this entry")
        }
        .onSubmit { focus = nil }
        .onExitCommand {
            resetDrafts()
            focus = nil
        }
        .onChange(of: focus) { _, newFocus in
            if newFocus == nil { commit() }
        }
        .onChange(of: entry) { _, _ in
            if focus == nil { resetDrafts() }
        }
    }

    private func resetDrafts() {
        task = entry.task
        minutes = String(entry.minutes)
        note = entry.note
    }

    private func commit() {
        let newMinutes = Int(minutes.trimmingCharacters(in: .whitespaces))
        let edited = entry.edited(
            task: task,
            note: note,
            minutes: newMinutes == entry.minutes ? nil : newMinutes
        )
        if edited != entry {
            onEdit(edited)
        }
        // Show the cleaned-up values (e.g. "Untagged", clamped or invalid minutes).
        task = edited.task
        minutes = String(edited.minutes)
        note = edited.note
    }
}
