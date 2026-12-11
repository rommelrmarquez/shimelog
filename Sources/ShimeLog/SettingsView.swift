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
