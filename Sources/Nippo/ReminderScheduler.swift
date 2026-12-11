import AppKit
import NippoCore
import Observation
import os

private let log = Logger(subsystem: "app.nippo.Nippo", category: "scheduler")

enum PromptResult {
    case save(task: String, note: String, minutes: Int)
    case snooze
    case skip
}

/// Decides when to ask "what did you do?", and records the answers.
///
/// A *period* is the stretch of work not yet logged. It starts at launch, after each answer
/// (save or skip), on resume, and after a long time away.
@MainActor
@Observable
final class ReminderScheduler {
    static let shared = ReminderScheduler()

    static let intervalKey = "intervalMinutes"
    static let defaultInterval = 15
    static let intervalRange = 1...240
    static let snoozeMinutes = 5
    /// Being away (sleep, lock, display off) for less than this just pauses the countdown.
    static let shortAwayMinutes = 5

    let store = EntryStore()

    private(set) var isPaused = false
    private(set) var isPrompting = false
    private(set) var nextFire: Date?
    /// Bumped whenever entries change, so views reload.
    private(set) var revision = 0
    var isAway: Bool { !awayReasons.isEmpty }

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var periodStart = Date()
    @ObservationIgnored private var snoozedMinutes = 0
    @ObservationIgnored private var awaySince: Date?
    @ObservationIgnored private var remainingWhenAway: TimeInterval?
    private var awayReasons: Set<String> = []
    @ObservationIgnored private var panel: PromptPanelController?
    @ObservationIgnored private var started = false

    var intervalMinutes: Int {
        let value = UserDefaults.standard.integer(forKey: Self.intervalKey)
        return min(max(value, Self.intervalRange.lowerBound), Self.intervalRange.upperBound)
    }

    private init() {
        UserDefaults.standard.register(defaults: [Self.intervalKey: Self.defaultInterval])
    }

    func start() {
        guard !started else { return }
        started = true
        observeSystem()
        startNewPeriod()
    }

    // MARK: - Timer

    private func schedule(after seconds: TimeInterval) {
        timer?.invalidate()
        let fireDate = Date().addingTimeInterval(seconds)
        nextFire = fireDate
        log.info("schedule in \(Int(seconds))s")
        let t = Timer(fire: fireDate, interval: 0, repeats: false) { _ in
            Task { @MainActor in ReminderScheduler.shared.timerFired() }
        }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func cancelTimer() {
        timer?.invalidate()
        timer = nil
        nextFire = nil
    }

    private func timerFired() {
        timer = nil
        nextFire = nil
        log.info("timer fired")
        guard !isPaused, !isAway else { return }
        NSSound(named: "Tink")?.play()
        showPrompt(activate: false)
    }

    private func startNewPeriod() {
        periodStart = Date()
        snoozedMinutes = 0
        if !isPaused, !isAway, !isPrompting {
            schedule(after: TimeInterval(intervalMinutes * 60))
        } else {
            cancelTimer()
        }
    }

    /// Called by Settings when the interval changes: keep the current period, move its deadline.
    func intervalDidChange() {
        log.info("interval changed to \(self.intervalMinutes)")
        guard timer != nil, snoozedMinutes == 0 else { return }
        let due = periodStart.addingTimeInterval(TimeInterval(intervalMinutes * 60))
        schedule(after: max(due.timeIntervalSinceNow, 5))
    }

    func togglePause() {
        log.info("toggle pause (was paused: \(self.isPaused))")
        if isPaused {
            isPaused = false
            startNewPeriod()
        } else {
            isPaused = true
            cancelTimer()
        }
    }

    // MARK: - Prompt

    /// - Parameters:
    ///   - activate: bring Nippo to the front and take keyboard focus (used for "Log Now").
    ///     Timed prompts float above other windows without stealing focus from what you are typing.
    ///   - periodEnd: when the work being asked about ended (defaults to now).
    func showPrompt(activate: Bool, periodEnd: Date? = nil) {
        if let panel {
            panel.show(activate: true)
            return
        }
        cancelTimer()
        isPrompting = true
        log.info("prompt shown (activate: \(activate))")

        // Default to the configured interval (plus any snoozes), so a check-in covers the whole
        // stretch it asks about. After a long time away, use only the time worked before leaving.
        let fullPeriod = intervalMinutes + snoozedMinutes
        let suggested: Int
        if let periodEnd {
            let worked = Int((periodEnd.timeIntervalSince(periodStart) / 60).rounded())
            suggested = min(max(worked, 1), fullPeriod)
        } else {
            suggested = fullPeriod
        }
        let recent = store.recentTasks()

        let controller = PromptPanelController(
            question: "What did you do in the past \(suggested) minute\(suggested == 1 ? "" : "s")?",
            task: recent.first ?? "",
            minutes: suggested,
            recentTasks: recent
        ) { [weak self] result in
            self?.finishPrompt(result)
        }
        panel = controller
        controller.show(activate: activate)
    }

    private func finishPrompt(_ result: PromptResult) {
        panel = nil
        isPrompting = false
        log.info("prompt result: \(String(describing: result), privacy: .private)")
        switch result {
        case let .save(task, note, minutes):
            let now = Date()
            let entry = Entry(
                start: now.addingTimeInterval(-TimeInterval(minutes * 60)),
                end: now,
                minutes: minutes,
                task: task,
                note: note
            )
            do {
                try store.append(entry)
                revision += 1
            } catch {
                showError("Could not save the entry: \(error.localizedDescription)")
            }
            startNewPeriod()
        case .skip:
            startNewPeriod()
        case .snooze:
            snoozedMinutes += Self.snoozeMinutes
            if !isPaused, !isAway {
                schedule(after: TimeInterval(Self.snoozeMinutes * 60))
            }
        }
    }

    func delete(_ entry: Entry) {
        do {
            try store.delete(id: entry.id, on: entry.end)
            revision += 1
        } catch {
            showError("Could not delete the entry: \(error.localizedDescription)")
        }
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Nippo"
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: - Sleep / lock

    private func observeSystem() {
        let ws = NSWorkspace.shared.notificationCenter
        let dist = DistributedNotificationCenter.default()
        let pairs: [(NotificationCenter, Notification.Name, String, Bool)] = [
            (ws, NSWorkspace.willSleepNotification, "sleep", true),
            (ws, NSWorkspace.didWakeNotification, "sleep", false),
            (ws, NSWorkspace.screensDidSleepNotification, "display", true),
            (ws, NSWorkspace.screensDidWakeNotification, "display", false),
            (dist, Notification.Name("com.apple.screenIsLocked"), "lock", true),
            (dist, Notification.Name("com.apple.screenIsUnlocked"), "lock", false),
        ]
        for (center, name, reason, away) in pairs {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    let s = ReminderScheduler.shared
                    away ? s.wentAway(reason) : s.cameBack(reason)
                }
            }
        }
    }

    private func wentAway(_ reason: String) {
        log.info("away: \(reason)")
        let wasAway = isAway
        awayReasons.insert(reason)
        guard !wasAway else { return }
        awaySince = Date()
        remainingWhenAway = nextFire.map { max($0.timeIntervalSinceNow, 0) }
        cancelTimer()
    }

    private func cameBack(_ reason: String) {
        log.info("back: \(reason)")
        awayReasons.remove(reason)
        guard !isAway, let since = awaySince else { return }
        awaySince = nil
        let remaining = remainingWhenAway
        remainingWhenAway = nil
        guard !isPaused, !isPrompting else { return }

        let away = Date().timeIntervalSince(since)
        if away < TimeInterval(Self.shortAwayMinutes * 60) {
            // Short break: carry on counting down where we left off.
            if let remaining {
                schedule(after: max(remaining, 5))
            } else {
                startNewPeriod()
            }
        } else if since.timeIntervalSince(periodStart) >= 60 {
            // Long break: ask about the work done before leaving; the time away is not counted.
            showPrompt(activate: false, periodEnd: since)
        } else {
            startNewPeriod()
        }
    }
}
