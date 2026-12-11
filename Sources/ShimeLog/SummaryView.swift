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
        .frame(minWidth: 520, minHeight: 420)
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

private struct EntryRow: View {
    let entry: Entry
    let onEdit: (Entry) -> Void
    let onDelete: () -> Void

    @State private var draft: String
    @FocusState private var editing: Bool

    init(entry: Entry, onEdit: @escaping (Entry) -> Void, onDelete: @escaping () -> Void) {
        self.entry = entry
        self.onEdit = onEdit
        self.onDelete = onDelete
        _draft = State(initialValue: entry.note)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(entry.start.formatted(date: .omitted, time: .shortened))–\(entry.end.formatted(date: .omitted, time: .shortened))")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 130, alignment: .leading)
            Text(Summary.hoursMinutes(entry.minutes))
                .monospacedDigit()
                .frame(width: 50, alignment: .trailing)
            // Click to edit the activity; Return or clicking away saves, Esc undoes.
            TextField("Activity", text: $draft)
                .textFieldStyle(.plain)
                .focused($editing)
                .onSubmit(commit)
                .onExitCommand {
                    draft = entry.note
                    editing = false
                }
                .onChange(of: editing) { _, isEditing in
                    if !isEditing { commit() }
                }
                .help("Click to edit")
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Delete this entry")
        }
        .onChange(of: entry.note) { _, newNote in
            if !editing { draft = newNote }
        }
    }

    private func commit() {
        let note = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard note != entry.note else { return }
        var edited = entry
        edited.note = note
        onEdit(edited)
    }
}
