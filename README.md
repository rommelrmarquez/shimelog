# ShimeLog

A small macOS menu bar app that checks in every few minutes (15 by default) and asks
**"What did you do in the past N minutes?"**. Each answer is saved with a task or ticket tag.
The summary adds up each day's hours per task, ready to paste into a timesheet.

## Use it

- **Check-in popup:** it floats above your windows *without* taking your keyboard focus, so
  you can't type into it by accident. Click it to answer.
  It's compact: a question line with the minutes (the check-in interval, which you can change),
  then two fields side by side.
  - **Task:** starts empty (placeholder `TASK-1234`) and has focus when the popup opens.
    If you leave it empty, the entry goes under "Untagged".
  - **Activity:** what you did.
  - **Tab** moves to the next field, **↩** saves, and **Esc** or closing the popup skips
    (logs nothing).
- **Menu bar menu:** next check-in time, Log Now (⌘L), Pause/Resume (with the global shortcut
  shown next to it), Summary (⌘S), Settings (⌘,), Quit.
- **Global Pause/Resume shortcut:** **⌃⌥P** by default. It works from any app and needs no
  extra permissions. A short "Reminders paused / resumed" banner confirms it, and the menu bar
  icon changes while paused.
  - To change it, open Settings, click the shortcut box and press the new keys. The keys must
    include ⌘, ⌥ or ⌃. Esc cancels, Delete or the ⓧ removes the shortcut.
  - If another app already uses the combination, Settings says so and keeps the old one.
- **Summary:** pick a day to see the hours per task with each note. Each entry's **task**,
  **minutes** and **activity** can be edited in place. Click a field and type; Tab moves
  within the row. ↩ or clicking outside the row saves, Esc undoes. Changing the task moves the
  entry to that task, changing the minutes moves its start time, and an empty task becomes
  "Untagged". The trash button deletes a wrong entry. **Copy** puts plain text like this on the clipboard:

  ```
  2026-12-11 — 2.75h
  FCX-123   2.50h
    - fixed login redirect
    - code review
  Untagged  0.25h
    - standup
  ```
- **Time away:** sleep, screen lock or the display turning off stop the timer.
  - Back within 5 minutes: the countdown carries on.
  - Back after longer: you're asked about the work you did *before* you left. The time away
    is not counted.
- **Settings:** check-in interval (1–240 min), Pause/Resume shortcut, launch at login, open the
  data folder.

## Data

There is one JSON-lines file per day in `~/Library/Application Support/ShimeLog/YYYY-MM-DD.jsonl`:

```json
{"end":"2026-12-11T09:15:00Z","id":"…","minutes":15,"note":"fixed login redirect","start":"2026-12-11T09:00:00Z","task":"FCX-123"}
```

## Build

Requires macOS 14+ and Swift 6 (the Command Line Tools are enough).

```bash
./scripts/build-app.sh          # → build/ShimeLog.app
open build/ShimeLog.app
cp -R build/ShimeLog.app /Applications/   # optional; needed for "Launch at login"
./scripts/test.sh               # unit tests (store + summary)
swift run ShimeLog                 # quick dev run without bundling
open --env SHIMELOG_DATA_DIR=/tmp/shimelog-test build/ShimeLog.app   # try it on throwaway data
```

## Layout

- `Sources/ShimeLogCore`: the `Entry` model, `EntryStore` (JSON-lines files), `Summary`
  (grouping, totals, plain-text export) and `HotKey` (the shortcut and its saved setting). It has no UI and is unit tested.
- `Sources/ShimeLog`: the app.
  - `ShimeLogApp.swift`: the menu and windows.
  - `HotKeyCenter.swift` and `Banner.swift`: the global Pause/Resume shortcut and its banner.
  - `ReminderScheduler.swift`: the timer and sleep/lock handling.
  - `PromptPanel.swift` and `PromptView.swift`: the check-in popup.
  - `SummaryView.swift` and `SettingsView.swift`.
