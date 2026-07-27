# TimeTracker

A lightweight macOS menu-bar app for logging billable/work hours, tagged by
workstream and project phase, with monthly CSV/PDF export.

## Build & install

    Scripts/make-app.sh        # builds and installs ~/Applications/FareAudit TimeTracker.app

Open the app once from Finder (right-click → Open, since it is ad-hoc signed),
then enable "Launch at Login" from its menu.

## Development

    swift test                 # TimeCore unit tests
    swift run                  # run the menu-bar app from source

## Data

All data is plain JSON in `~/Projects/LaunchBridge/FareAudit/timetracking/`:
`entries.json` (time records), `config.json` (workstreams, current phase, rate),
`running.json` (in-flight timer). Monthly exports (`FareAudit-Time-YYYY-MM.csv`
and `.pdf`) are written to the same folder.

When Phase 1 starts, edit `currentPhase` in `config.json` to `1`.

## Installing on the other Mac (MacBookPro)

Both Macs are Intel, so the same build runs on either. Either:

1. Copy `~/Applications/FareAudit TimeTracker.app` over (AirDrop/USB), then
   right-click → Open on first launch (the app is ad-hoc signed, not
   notarized, so macOS warns once), or
2. Clone this repo there and run `Scripts/make-app.sh` (needs Xcode or
   Command Line Tools).

The app finds its data folder automatically: it uses
`~/Projects/LaunchBridge/FareAudit/timetracking` if that project path exists,
otherwise `~/Projects/FareAudit/timetracking` (the MacBookPro layout).
