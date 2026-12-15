import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let scheduler: ReminderScheduler

    @AppStorage(ReminderScheduler.intervalKey) private var interval = ReminderScheduler.defaultInterval
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Stepper(value: $interval, in: ReminderScheduler.intervalRange) {
                    HStack(spacing: 6) {
                        Text("Ask every")
                        TextField("", value: $interval, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 52)
                        Text("minutes")
                    }
                }
                .onChange(of: interval) { _, newValue in
                    let clamped = min(max(newValue, ReminderScheduler.intervalRange.lowerBound),
                                      ReminderScheduler.intervalRange.upperBound)
                    if clamped != newValue { interval = clamped }
                    scheduler.intervalDidChange()
                }
            } footer: {
                Text("Away for more than \(ReminderScheduler.shortAwayMinutes) minutes (sleep or screen lock) restarts the count, so time away is not logged.")
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Pause/Resume shortcut") {
                    ShortcutRecorder(center: .shared)
                }
                if let problem = HotKeyCenter.shared.problem {
                    Text(problem)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } footer: {
                Text("Works from any app. Click the box and press the new keys: Esc cancels, Delete removes the shortcut.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                if let loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                LabeledContent("Data folder") {
                    Button("Show in Finder") {
                        let dir = scheduler.store.directory
                        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        NSWorkspace.shared.activateFileViewerSelecting([dir])
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        let isEnabled = service.status == .enabled
        guard enabled != isEnabled else { return }
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Couldn't change this: \(error.localizedDescription). It only works from ShimeLog.app, not `swift run`."
            launchAtLogin = isEnabled
        }
    }
}

/// Shows the current shortcut; click it, then type a new one.
private struct ShortcutRecorder: View {
    let center: HotKeyCenter

    var body: some View {
        HStack(spacing: 6) {
            Button {
                center.isRecording ? center.stopRecording() : center.startRecording()
            } label: {
                Text(label)
                    .monospaced()
                    .frame(minWidth: 120)
                    .foregroundStyle(center.isRecording ? Color.accentColor : Color.primary)
            }
            .help(center.isRecording ? "Press the new shortcut (Esc cancels)" : "Click to change")
            .accessibilityValue(label)

            if center.pauseHotKey != nil, !center.isRecording {
                Button {
                    center.set(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Remove the shortcut")
            }
        }
        .onDisappear { center.stopRecording() }
    }

    private var label: String {
        if center.isRecording { return "Press keys…" }
        return center.pauseHotKey?.displayString ?? "None"
    }
}
