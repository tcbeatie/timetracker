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
  "Build", "Client calls", "Admin" — see `config.json` below) and a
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
    model (`TimeEntry`, `Config`), JSON persistence (`Store`), timer logic
    (`RunningTimer`), rounding/validation rules, and CSV/PDF export. This is
    the part that's unit tested.
  - `TimeTracker` — the executable app target: SwiftUI views (menu content,
    manual entry form, entries list, stop-timer dialog), app-level state, and
    file-path resolution.
- `TimeCoreTests` — XCTest unit tests for `TimeCore` (rounding, rollups,
  CSV/PDF formatting, validation, the running timer).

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

    Scripts/make-app.sh        # builds and installs ~/Applications/FareAudit TimeTracker.app

Open the app once from Finder (right-click → Open, since it is ad-hoc signed
rather than notarized, so macOS Gatekeeper will otherwise refuse to open it),
then enable "Launch at Login" from its menu if you want it to start
automatically.

## Development

    swift test                 # TimeCore unit tests
    swift run                  # run the menu-bar app from source

## Data

All data is plain JSON, stored **outside of git**, in a `timetracking/`
folder next to wherever you keep this project:

| File            | Contents                                              |
|------------------|--------------------------------------------------------|
| `entries.json`   | every logged time entry (date, hours, phase, workstream, note) |
| `config.json`    | the list of workstreams, the current phase, the hourly rate, and optional `projectName` / `preparedBy` for the report title and byline |
| `running.json`   | the in-flight timer, if one is currently running       |

Monthly exports are written alongside them as `FareAudit-Time-YYYY-MM.csv`
and `FareAudit-Time-YYYY-MM.pdf`. The app creates the folder automatically on first run —
you don't need to create it by hand.

See `Sources/TimeTracker/AppPaths.swift` for exactly how the data directory
is located; by default it looks for a couple of candidate project folders
and falls back to the first one for a fresh setup. Adjust those candidates
to match your own folder layout if you're reusing this app for a different
project.

## In progress: multiple engagements

The `multi-engagement` branch is extending the app to track several clients
in parallel from one menu: one data folder per client, a shared workstream
list, per-client phases/rate/currency, and a menu that defaults to the most
recently used client. See
[`docs/superpowers/specs/2026-10-27-multi-engagement-design.md`](docs/superpowers/specs/2026-10-27-multi-engagement-design.md).
The sections above describe the app as it works today; they'll be rewritten
when that work lands.

## Installing on another Mac

If both Macs are the same architecture (e.g. both Intel, or both Apple
Silicon), a build made on one runs unmodified on the other:

1. **Copy the built app** — copy `~/Applications/FareAudit TimeTracker.app` over via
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
   `RunningTimer.swift` (how the start/stop timer works).
3. Run `swift test` and read a test file or two, e.g.
   `Tests/TimeCoreTests/ModelsTests.swift` — the tests double as executable
   documentation of the expected behavior (rounding rules, validation, etc).
4. Once the core logic makes sense, move to `Sources/TimeTracker/` to see how
   SwiftUI wires that logic up to the actual menu-bar UI, starting with
   `TimeTrackerApp.swift` (the app entry point) and `MenuContent.swift` (what
   you see when you click the menu bar icon).
