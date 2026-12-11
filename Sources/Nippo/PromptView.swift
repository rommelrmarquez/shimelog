import SwiftUI

struct PromptView: View {
    let question: String
    let recentTasks: [String]
    let onFinish: (PromptResult) -> Void

    @State private var task: String
    @State private var note = ""
    @State private var minutes: Int
    @FocusState private var focus: Field?

    private enum Field { case task, note }

    init(
        question: String,
        task: String,
        minutes: Int,
        recentTasks: [String],
        onFinish: @escaping (PromptResult) -> Void
    ) {
        self.question = question
        self.recentTasks = recentTasks
        self.onFinish = onFinish
        _task = State(initialValue: task)
        _minutes = State(initialValue: minutes)
    }

    private var canSave: Bool {
        !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(question)
                .font(.headline)

            HStack(spacing: 6) {
                TextField("Task / ticket, e.g. FCX-123", text: $task)
                    .textFieldStyle(.roundedBorder)
                    .focused($focus, equals: .task)
                Menu {
                    ForEach(recentTasks, id: \.self) { recent in
                        Button(recent) { task = recent }
                    }
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(recentTasks.isEmpty)
                .help("Recent tasks")
            }

            TextEditor(text: $note)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .overlay(alignment: .topLeading) {
                    if note.isEmpty {
                        Text("What did you work on?")
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .allowsHitTesting(false)
                    }
                }
                .frame(height: 96)
                .focused($focus, equals: .note)

            HStack(spacing: 6) {
                Text("Minutes")
                TextField("", value: $minutes, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 52)
                Stepper("", value: $minutes, in: 1...480, step: 5)
                    .labelsHidden()
                Spacer()
                Button("Skip") { onFinish(.skip) }
                    .keyboardShortcut(.cancelAction)
                Button("Snooze 5 min") { onFinish(.snooze) }
                Button("Save") { save() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
            }

            Text("⌘↩ to save · Esc to skip")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 460)
        .onAppear { focus = task.isEmpty ? .task : .note }
    }

    private func save() {
        guard canSave else { return }
        onFinish(.save(task: task, note: note, minutes: min(max(minutes, 1), 480)))
    }
}
