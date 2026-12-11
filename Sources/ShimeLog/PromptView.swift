import SwiftUI

/// Compact check-in: a question line, then task + activity side by side.
/// Tab moves between the fields, Return saves, Esc (or closing the window) skips.
struct PromptView: View {
    let onFinish: (PromptResult) -> Void

    @State private var task: String
    @State private var activity = ""
    @State private var minutes: Int
    @FocusState private var focus: Field?

    private enum Field { case task, activity, minutes }

    init(task: String, minutes: Int, onFinish: @escaping (PromptResult) -> Void) {
        self.onFinish = onFinish
        _task = State(initialValue: task)
        _minutes = State(initialValue: minutes)
    }

    private var canSave: Bool {
        !activity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("What did you do in the past")
                TextField("", value: $minutes, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.center)
                    .frame(width: 40)
                    .focused($focus, equals: .minutes)
                    .onSubmit(save)
                Text("min?")
                Spacer()
                Text("Tab next · ↩ save · Esc skip")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                TextField("TASK-1234", text: $task)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 140)
                    .focused($focus, equals: .task)
                    .onSubmit(save)
                TextField("What did you work on?", text: $activity)
                    .textFieldStyle(.roundedBorder)
                    .focused($focus, equals: .activity)
                    .onSubmit(save)
            }
        }
        .padding(12)
        .frame(width: 520)
        .onExitCommand { onFinish(.skip) }
        .task {
            // The panel becomes key just after the view appears; focusing earlier is ignored.
            try? await Task.sleep(for: .milliseconds(100))
            focus = task.isEmpty ? .task : .activity
        }
    }

    private func save() {
        guard canSave else { return }
        onFinish(.save(task: task, note: activity, minutes: min(max(minutes, 1), 480)))
    }
}
