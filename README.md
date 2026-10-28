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
  "Build", "Client calls", "Admin" — see the shared list in `registry.json` below) and a
  **phase** (an integer, e.g. 0–3, for whatever project phases you're using).
- Review and edit past entries.
- Export a month's entries as a CSV (for spreadsheets) and a PDF (a clean,
  invoice-style report) in one action.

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

## Build & install

    Scripts/make-app.sh        # builds and installs ~/Applications/TimeTracker.app

Open the app once from Finder (right-click → Open, since it is ad-hoc signed
rather than notarized, so macOS Gatekeeper will otherwise refuse to open it),
then enable "Launch at Login" from its menu if you want it to start
automatically.

When upgrading, stop any running timer and quit the old app first. A timer
left running by a pre-multi-engagement build stays in that client's
`timetracking/running.json`; the new build never moves or deletes it, only
shows a menu warning so you can log it as a manual entry.

The app used to be called "FareAudit TimeTracker". If
`~/Applications/FareAudit TimeTracker.app` is still there, quit it, delete
it, and re-enable "Launch at Login" from the new app's menu (the login item
belongs to the old name). Data is unaffected: it lives in the client folders
and `~/Library/Application Support/TimeTracker/`, not in the app.

## Development

    swift test                 # TimeCore unit tests
    swift run                  # run the menu-bar app from source

## Data

All data is plain JSON, stored **outside of git**. Each client has its own
`timetracking/` folder next to its project files:

| File            | Contents                                              |
|------------------|--------------------------------------------------------|
| `entries.json`   | every logged time entry (date, hours, phase, workstream, note) |
| `config.json`    | the current phase, plus optional `hourlyRate` (without it reports show hours only) and `projectName` / `preparedBy` for the report title and byline. A `workstreams` list here is read only when `registry.json` is first created from the FareAudit folder; client folders registered later have their `workstreams` ignored (the menu uses the shared list in `registry.json`) |

Monthly exports are written into the client's folder as
`<displayName>-Time-YYYY-MM.csv` and `.pdf`, where the display name is the
config's `projectName`, falling back to the parent folder's name (so
FareAudit's stay `FareAudit-Time-YYYY-MM.*`).

The app itself keeps two files in
`~/Library/Application Support/TimeTracker/` (override with the
`TIMETRACKER_SUPPORT_DIR` environment variable):

| File             | Contents                                              |
|-------------------|--------------------------------------------------------|
| `registry.json`   | the registered client folders, the last-used client, and the shared workstream list used by the menu |
| `running.json`    | the single in-flight timer, if one is running (only one timer exists across all clients) |

See `Sources/TimeTracker/AppPaths.swift` for how these locations are
resolved. The registry is created automatically on first launch with the
existing FareAudit `timetracking/` folder (if it already has `entries.json`)
and its seven workstreams.

## In progress: multiple engagements

The `multi-engagement` branch is extending the app to track several clients
in parallel from one menu. **Step 1 is shipped on this branch**: one data
folder per client, a shared workstream list, and a menu that defaults to the
most recently used client with the others under "Start other client". Step 2
(billing: phases with billing basis and discount, currency, amounts in the
reports) and Step 3 (conveniences such as "Add workstream…" and "Add client
folder…" in the menu) remain. See
[`docs/superpowers/specs/2026-10-27-multi-engagement-design.md`](docs/superpowers/specs/2026-10-27-multi-engagement-design.md).

### Adding a client by hand

There is no in-app "add client" yet. To register one:

1. **Quit the app first** (menu → Quit). It rewrites the whole of
   `registry.json` when you start or stop a timer or add a manual entry, so
   an edit made while it runs is silently lost.

2. Create `<project>/timetracking/config.json`. For example, AMI (21materials):

   ```json
   {
     "projectName": "AMI",
     "currency": "EUR",
     "currentPhase": 0,
     "phases": [
       { "number": 0, "name": "Pre-engagement", "basis": "hourly", "discountPercent": 100 }
     ]
   }
   ```

   In Step 1, `currency` and `phases` are ignored; they take effect once
   Step 2 lands. Until then only `projectName` (display name and export
   filename) and `currentPhase` matter, and with no `hourlyRate` reports
   show hours only.

3. Add the folder to `engagements` in
   `~/Library/Application Support/TimeTracker/registry.json`, as an absolute
   path. Rather than hand-editing the JSON, back it up and append with the
   built-in `plutil`, one command at a time:

   ```sh
   cd ~/Library/Application\ Support/TimeTracker
   cp registry.json registry.json.bak
   plutil -insert engagements -json '{"path":"/Users/you/Projects/21materials/timetracking"}' -append registry.json
   cat registry.json
   ```

   `plutil` rewrites the file on one line with slashes escaped as `\/`; that
   is valid JSON and the app reads it. Check the new path is listed. To undo,
   `cp registry.json.bak registry.json`.

4. Launch the app. The client appears under "Start other client" and has its
   own "Export" submenu.

### Known gaps carried into Step 2

Found in review of Step 1 and judged safe to defer; none loses or
misattributes time in normal use:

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
- The export filename rule lives in `Exporter.swift`; move it to `TimeCore`
  with Step 2's filename work.
- An unreadable legacy per-folder `running.json` produces no warning (no test).
- `Registry.normalize` doesn't resolve symlinks, so one folder spelled two ways
  appears twice.
- Menu polish: `lastError` stays until the next action, and the Stop window
  headline reads " / workstream" for a timer with no client.

### Later: shareable with other users

The repo may be shared, so anyone should be able to install and configure it
for themselves without editing source. Today it assumes one user's setup:

- `Sources/TimeTracker/AppPaths.swift` hardcodes the first-run folder
  candidates (`~/Projects/LaunchBridge/FareAudit`, `~/Projects/FareAudit`).
  A new user should start with an empty registry and add their own client
  folders, which needs Step 3's "Add client folder…".
- `Config.default` (`Sources/TimeCore/Models.swift`) carries FareAudit's
  workstreams and rate, and seeds the shared workstream list.
- `Scripts/make-app.sh` uses the bundle ID `com.launchbridge.timetracker`;
  another user would want their own.
- README examples and the design doc use real client names and paths, and a
  code comment in `ControlStore.swift` names the author.

## Installing on another Mac

Log time on one Mac only. `registry.json` and the running timer live in that
Mac's Application Support folder, so a second Mac running the app against the
same project folders would keep its own client list and timer and could
overwrite entries. Other Macs can read the project folders freely.

To move the app to a different Mac, if both are the same architecture (e.g. both Intel, or both Apple
Silicon), a build made on one runs unmodified on the other:

1. **Copy the built app** — copy `~/Applications/TimeTracker.app` over via
   AirDrop or USB, then right-click → "Open" on first launch (same
   Gatekeeper prompt as above), or
2. **Clone and rebuild** — clone this repo on the second Mac and run
   `Scripts/make-app.sh` there (needs Xcode or the Command Line Tools).

## For a junior programmer: how to approach this codebase

If you're picking this up for the first time:

1. Start with `Sources/TimeCore/Models.swift` — it defines the two core data
   types, `TimeEntry` and `Config`, and is the smallest place to understand
   what a "time entry" actually is.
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
