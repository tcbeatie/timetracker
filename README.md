# TimeTracker

A lightweight macOS menu-bar app for logging billable/work hours, tagged by
workstream and project phase, with monthly CSV/PDF export.

This README explains what the app does, how it's built, and how to work on
the code — including a suggested reading path if you're new to the codebase.

## What it does

TimeTracker lives in the macOS **menu bar** (not the Dock — no window, just a
menu bar icon). From its menu you can:

- Start/stop a timer for the work you're doing right now, or add a manual
  entry for time after the fact.
- Tag each entry with a **workstream** (a free-form category you define, e.g.
  "Build", "Meetings", "Admin" — see the shared list in `registry.json` below).
  Each entry also carries a **phase** (0–3), taken from the client's
  `config.json` rather than picked in the menu; see "Phases and billing".
- Review and edit this month's entries for the most recently used client.
- Export a month's entries as a CSV (for spreadsheets) and a PDF (a clean,
  invoice-style report) in one action.
- Track several clients from the one menu. Each client's records live in that
  client's own folder; only one timer runs at a time.

## Tech stack

- **Swift** + **Swift Package Manager** — no Xcode project file needed, the
  whole thing is described by `Package.swift`.
- **SwiftUI**, run as a `MenuBarExtra` scene.
- Two targets:
  - `TimeCore` — a plain Swift library with no UI dependencies: the data
    model (`TimeEntry`, `Config`), per-client JSON persistence (`Store`), the
    client registry and app-level files (`Registry`, `ControlStore`), timer
    logic (`RunningTimer`), the multi-client rules (`Tracker`: which client a
    timer or entry belongs to, error isolation), rounding/validation rules,
    and CSV/PDF export. This is the part that's unit tested.
  - `TimeTracker` — the executable app target: SwiftUI views (menu content,
    manual entry form, entries list, stop-timer dialog), app-level state (a
    thin wrapper around `Tracker`), and file-path resolution.
- `TimeCoreTests` — XCTest unit tests for `TimeCore` (rounding, rollups,
  CSV/PDF formatting, validation, the running timer, the registry, and the
  multi-client rules in `Tracker`).

If you're used to web dev: think of `TimeCore` as a framework-free
"backend"/business-logic layer, and `TimeTracker` as the "frontend" that
binds that logic to UI. Splitting them like this is what lets
`TimeCoreTests` test the logic without booting any UI.

## Prerequisites

- macOS 14 (Sonoma) or later (set by `platforms: [.macOS(.v14)]` in
  `Package.swift`).
- Xcode or the Xcode Command Line Tools (for the Swift toolchain). Check with
  `xcode-select -p`; if that fails, run `xcode-select --install`.

## Getting started

1. Build and install the app:

       Scripts/make-app.sh        # builds and installs ~/Applications/TimeTracker.app

2. Launch it. The first launch creates an empty `registry.json` and the menu
   says "No clients registered".
3. Register a client folder (see "Adding a client" below), then relaunch.
4. Enable "Launch at Login" from the menu if you want it to start
   automatically.

The app is ad-hoc signed, not notarized. A build made on the Mac that runs it
opens normally. A copy brought over from another Mac may be blocked by
Gatekeeper the first time: on macOS 15 or later, allow it under System Settings →
Privacy & Security → "Open Anyway"; on macOS 14, right-click the app → Open.

## Development

    swift test                 # TimeCore unit tests
    swift run                  # run the menu-bar app from source

If you fork the project, set your own bundle ID in `Scripts/make-app.sh`.

## Data

All data is plain JSON, stored **outside of git**. Each client has its own
`timetracking/` folder next to its project files:

| File            | Contents                                              |
|------------------|--------------------------------------------------------|
| `entries.json`   | every logged time entry (date, hours, phase, workstream, note) |
| `config.json`    | the current phase, plus optional `hourlyRate` (without it reports show hours only) and `projectName` / `preparedBy` for the report title and byline. You create this file by hand; the app never writes it |

Monthly exports are written into the client's folder as
`<displayName>-Time-YYYY-MM.csv` and `.pdf`, where the display name is the
config's `projectName`, falling back to the name of the folder that contains
`timetracking/`.

The app itself keeps two files in
`~/Library/Application Support/TimeTracker/` (override with the
`TIMETRACKER_SUPPORT_DIR` environment variable):

| File             | Contents                                              |
|-------------------|--------------------------------------------------------|
| `registry.json`   | the registered client folders, the last-used client, and the shared workstream list used by the menu |
| `running.json`    | the single in-flight timer, if one is running (only one timer exists across all clients) |

See `Sources/TimeTracker/AppPaths.swift` for how these locations are
resolved. The registry is created on first launch with no clients and a
starter workstream list (Design, Build, Meetings, Admin). To change the list,
quit the app and edit `workstreams` in `registry.json`. Entries store the
workstream name as text, so editing the list never changes past entries.

## Adding a client

There is no in-app "add client" yet. To register one:

1. **Quit the app first** (menu → Quit). It rewrites the whole of
   `registry.json` when you start or stop a timer or add a manual entry, so
   an edit made while it runs is silently lost.

2. Create `<project>/timetracking/config.json`. For example:

   ```json
   {
     "projectName": "Acme",
     "currentPhase": 1,
     "hourlyRate": 150,
     "preparedBy": "Jane Doe · Consulting"
   }
   ```

   Only `currentPhase` is required. `projectName` is the display name and the
   export filename prefix, `preparedBy` is the report byline, and with no
   `hourlyRate` reports show hours only. Unknown keys are ignored.

3. Add the folder to `engagements` in
   `~/Library/Application Support/TimeTracker/registry.json`, as an absolute
   path. Rather than hand-editing the JSON, back it up and append with the
   built-in `plutil`, one command at a time:

   ```sh
   cd ~/Library/Application\ Support/TimeTracker
   cp registry.json registry.json.bak
   plutil -insert engagements -json '{"path":"/Users/you/Projects/acme/timetracking"}' -append registry.json
   cat registry.json
   ```

   `plutil` rewrites the file on one line with slashes escaped as `\/`; that
   is valid JSON and the app reads it. Check the new path is listed. To undo,
   `cp registry.json.bak registry.json`.

4. Launch the app. The menu starts timers for the most recently used client;
   other clients appear under "Start other client", and each has its own
   "Export" submenu.

## Phases and billing

Each entry takes the client's `currentPhase`: a manual entry when it is saved,
a timer entry when the timer starts. You can change an entry's phase
afterwards in the entries window, which offers phases 0–3. Reports treat the
phase as the billing basis:

- **Phase 0** is fixed fee: its hours are listed but never billed by the hour.
- **Phases 1–3** are hourly: with an `hourlyRate`, the report shows the amount
  due in US dollars; without one, hours only.

To move a client to its next phase, quit the app and edit `currentPhase` in
that client's `config.json`. Keep it between 0 and 3: the app does not check
it, and reports misplace other values (see "Known gaps").

The rate is per client: each `config.json` carries its own `hourlyRate`, and
there is no app-wide default. Settings that are the same for every client
(the phase rule above, the starter workstreams, the 6-hour long-timer guard,
the 24-hour limit on a manual entry) are constants in
`Sources/TimeCore/Defaults.swift`.

## Roadmap

- Billing: named phases with their own basis (fixed or hourly) and optional
  discount, a currency per client, and a confirmation before an export
  overwrites an earlier one.
- Conveniences: "Add workstream…" and "Add client folder…" in the menu, and a
  client picker in the entries window.

## Known gaps

None of these loses or misattributes time in normal use:

- `ControlStore.clearRunningTimer` ignores errors. If an entry is saved but
  `running.json` can't be deleted, the next launch restores the timer and
  stopping it again would log the time twice. Make it throw and say so.
- Registry saves after start/stop are best-effort (`try?` in `Tracker`), so a
  failed write silently loses the last-used client.
- `switchWorkstream` can half-succeed (entry saved, new timer not started);
  the menu shows the true state but the message could say so.
- A timer can be started on a client folder moved away since launch; the stop
  is then refused (timer kept) with "Folder not found", which doesn't say to
  relaunch.
- "This month" shows a client whose `entries.json` can't be read as 0.0h.
- The export filename rule lives in `Exporter.swift`, outside the unit-tested
  `TimeCore`.
- `currentPhase` is not validated. An entry with a phase above 3 is billed in
  the report row labelled "Phases 1–3"; one with a negative phase counts in
  the total but in neither the fixed-fee nor the hourly row.
- A `running.json` inside a client folder is a leftover from an early version
  that kept the timer there. The app never uses or deletes it; the menu shows
  a warning so you can log that time by hand and remove the file. If the file
  is unreadable there is no warning.
- `Registry.normalize` doesn't resolve symlinks, so one folder spelled two ways
  appears twice.
- Menu polish: `lastError` stays until the next action, and the Stop window
  headline reads " / workstream" for a timer with no client.

## Installing on another Mac

Log time on one Mac only. `registry.json` and the running timer live in that
Mac's Application Support folder, so a second Mac running the app against the
same project folders would keep its own client list and timer and could
overwrite entries. Other Macs can read the project folders freely.

To move the app to a different Mac, if both are the same architecture (e.g. both Intel, or both Apple
Silicon), a build made on one runs unmodified on the other:

1. **Copy the built app** — copy `~/Applications/TimeTracker.app` over via
   AirDrop or USB, then allow it on first launch (see the Gatekeeper note
   under "Getting started"), or
2. **Clone and rebuild** — clone this repo on the second Mac and run
   `Scripts/make-app.sh` there (needs Xcode or the Command Line Tools).

## For a junior programmer: how to approach this codebase

If you're picking this up for the first time:

1. Start with `Sources/TimeCore/Models.swift` — it defines the two core data
   types, `TimeEntry` and `Config`, and is the smallest place to understand
   what a "time entry" actually is. `Defaults.swift` next to it lists the
   settings that are fixed in code.
2. Then look at `Store.swift` (how entries get read from/written to JSON) and
   `RunningTimer.swift` (how the start/stop timer works), then `Tracker.swift`
   (how several clients share one menu and one timer).
3. Run `swift test` and read a test file or two, e.g.
   `Tests/TimeCoreTests/ModelsTests.swift` — the tests double as executable
   documentation of the expected behavior (rounding rules, validation, etc).
4. Once the core logic makes sense, move to `Sources/TimeTracker/` to see how
   SwiftUI wires that logic up to the actual menu-bar UI, starting with
   `TimeTrackerApp.swift` (the app entry point) and `MenuContent.swift` (what
   you see when you click the menu bar icon).

## License

MIT. See [LICENSE](LICENSE).
