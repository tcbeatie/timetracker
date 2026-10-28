# Multi-engagement TimeTracker — Design

Date: 2026-10-27 · Branch: `multi-engagement`

## Intent

TimeTracker was built for one engagement (FareAudit). Ted now has a second
client, AMI (21materials), running alongside it, and wants to log both from the
same menu-bar app instead of running two copies. Each client has its own rate,
currency and billing structure, but the same kinds of work. Pre-engagement
hours for AMI need to be logged starting now, even though the commercial terms are still TBD.

## Goals

- One app, one menu-bar icon, any number of engagements ("clients").
- The menu defaults to the **most recently used** client; any other client is
  one submenu away.
- Each client's data lives in that client's own project folder, next to its
  engagement documents.
- **One shared workstream list** across all clients, with a quick way to add
  a new workstream from the menu.
- Per-client settings: phases (each with a billing basis and optional
  discount), hourly rate, currency, report title and byline.
- Existing FareAudit data and config keep working with no manual migration.
- Monthly CSV/PDF export per client, written into that client's folder.

## Non-goals

- Two timers running at once. Exactly one timer exists across all clients.
- Switching client mid-timer. Changing client is always Stop → Start.
  (Switching *workstream* within the running client stays as today.)
- An in-app editor for client settings (rate, phases). Config is edited by
  hand in `config.json`.
- Renaming or deleting workstreams in the app. Entries store the workstream
  name as text, so hand-editing the list never changes past entries.
- Not-to-exceed caps, invoices spanning a custom date range, invoice numbering.
  Reports stay monthly; Ted attaches several monthly reports to one invoice
  when needed.

## Anti-goals

- Losing or silently misattributing billable time: an entry written to the
  wrong client's folder, or a running timer orphaned by a restart.
- A corrupt file in one client's folder blocking time logging for the others.
- Pricing frozen into entries. Entries never store a rate or billing basis;
  those come from config at export time, so terms decided later apply to
  hours already logged.

## Constraints

- Swift / SwiftPM / SwiftUI `MenuBarExtra`, macOS 14. Keep the `TimeCore`
  (logic, unit tested) vs `TimeTracker` (UI) split; all new logic goes in
  `TimeCore` with XCTest coverage.
- On-disk formats must stay backward compatible: old `config.json`,
  `entries.json` and `running.json` must decode. New fields are optional with
  defaults, and `workstreams` and `hourlyRate` (required today,
  `Models.swift`) become optional too, so a config without them loads.
- Registry, first-run migration, and "which client does this write go to" are
  pure functions in `TimeCore`, unit tested. Tests include fixtures copied
  from the real legacy FareAudit `config.json` / `entries.json` /
  `running.json` and the AMI config below.

## Approaches considered

**A. One shared data store, each entry tagged with an engagement ID.**
Simplest storage, cross-client overlap detection for free. Rejected by Ted:
he wants each client's records physically in that client's folder.

**B. One data folder per client; the app keeps a registry of folders.
(Chosen.)** Each client keeps a `timetracking/` folder in today's format. The
main cost of B — writes to two stores in one action — disappears because Ted
never switches client mid-timer: a cross-client change is a stop (write to
client X) followed later by a start. Cross-client overlap detection is
retained by loading every registered client's entries.

**C. Separate app copies per client.** Rejected: Ted wants one app.

## Design

### Storage layout

```
~/Library/Application Support/TimeTracker/
  registry.json     # registered client folders + last-used client
  running.json      # the single in-flight timer (moved from per-client folder)

<client project folder>/timetracking/
  config.json       # that client's settings (format extended, below)
  entries.json      # unchanged format
  <Project>-Time-YYYY-MM.csv / .pdf   # exports
```

`registry.json`:

```json
{
  "engagements": [
    { "path": "/Users/ted/Projects/LaunchBridge/FareAudit/timetracking" },
    { "path": "/Users/ted/Projects/21materials/timetracking" }
  ],
  "lastUsedPath": "/Users/ted/Projects/21materials/timetracking",
  "workstreams": [
    "Architecture & design", "Build (hands-on)", "Data & schema",
    "Partner/client calls", "Team direction", "Legal & consent", "Admin"
  ]
}
```

- The client's identity is its folder path. Entries carry no client field —
  the folder they live in is the client.
- Display name = `projectName` from that folder's `config.json`, falling back
  to the parent folder's name (e.g. `21materials`).
- **First run / migration:** if `registry.json` doesn't exist, create it with
  the folder `AppPaths` resolves today (FareAudit) as the sole entry — **only
  if that folder already contains `entries.json`**. Otherwise create an empty
  registry and show a menu message naming `registry.json` so Ted can add
  folders (step 1: by hand; step 3: via "Add client folder…").
- **In-flight timer at upgrade:** Ted stops any running timer before
  installing the new build, so no timer is moved. If a legacy `running.json`
  is still found in a client folder, the app leaves it untouched and shows a
  menu warning with its start time and workstream so Ted can log it as a
  manual entry. Nothing is auto-moved or deleted.
- **Shared workstreams:** `registry.json` holds the one workstream list. On
  first run it is seeded from FareAudit's existing `config.json`
  `workstreams`. Per-client `workstreams` fields are then ignored (left in
  place, never written).
- **Add workstream…** (menu item) prompts for a name, appends it to the shared
  list, and saves `registry.json`. Blank or duplicate names (case-insensitive)
  are rejected.

### Per-client config (`config.json`)

Existing fields stay: `currentPhase`, `hourlyRate` (now optional),
`projectName`, `preparedBy`. `workstreams` becomes optional and legacy (read
once for seeding, see above).

**No auto-created configs.** Today `Store.loadConfig` writes FareAudit's
`Config.default` (USD 275) when `config.json` is missing. That stops: a
registered folder with no `config.json` is an error for that client, shown in
the menu. A brand-new client's config is created with **no rate**, no
workstreams, `currency` unset (USD) and the default phases, for Ted to edit.

New optional fields:

```json
{
  "currency": "EUR",
  "phases": [
    { "number": 0, "name": "Pre-engagement", "basis": "hourly", "discountPercent": 100 }
  ]
}
```

- `currency`: ISO code, default `"USD"`. Drives money formatting in reports
  (replaces the hardcoded `en_US` dollar formatter).
- `hourlyRate`: becomes optional. When absent, reports show hours only — no
  amounts, no credits.
- `phases`: each has `number`, `name`, `basis` (`"fixed"` | `"hourly"`) and
  `discountPercent` (default 0). When `phases` is absent (legacy FareAudit
  config), use the current behaviour: `0 = "Phase 0", fixed`;
  `1–3 = "Phase N", hourly`, no discounts — and FareAudit's report wording
  ("Phase 0 (fixed fee) hours — no hourly billing", "Hourly hours (Phases
  1–3)") must render exactly as today, so past months re-export identically.
- Phase pickers in the UI list the client's phases by name instead of the
  hardcoded `0...3`.
- An entry whose phase number isn't in the client's phase list (config edited
  after logging) is **not** silently billed. The entries window flags it, and
  export for that month fails with a message naming the phase number, until
  Ted fixes the config or the entry.

AMI's initial config:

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

No rate until terms are signed, so reports show hours only and no unsigned
price ever reaches a PDF. When terms are agreed, Ted adds `hourlyRate` and the
preliminary-review / assessment phases; the pre-engagement value and 100%
credit then appear on reports.

### Billing in rollups and reports

Rollups group hours by phase and compute, per phase:

- **fixed** → hours only; "fixed fee — no hourly billing" (today's Phase 0 text,
  using the phase name).
- **hourly** → hours × rate = value; if `discountPercent > 0`, a credit line
  "<Phase name> credit (N%)" of −value × N/100.

Summary: total hours, then (only if a rate is set and any hourly phase has
hours) the hourly value, credits, and **net amount due**. A month that is
entirely 100%-discounted shows a net of 0.00 in the client's currency — the
point is that the client sees the full value of the time given.

Because pricing is applied at export time, re-exporting a past month after a
config change can change its amounts. Export therefore asks for confirmation
before overwriting an existing `<Project>-Time-YYYY-MM.pdf`; the PDF already
sent to the client is the record.

### Running timer

`RunningTimer` gains `engagementPath` (optional when decoding). Only one timer
exists globally. The stop dialog writes the entry into that timer's client
folder, regardless of which client the menu currently defaults to.

**Switch workstream restarts on the running timer's client**, using that
client's `currentPhase` — never the menu's default client. (Today "Save &
switch" calls `startTimer(workstream:)`, which would pick up the default.)
Covered by a unit test: timer on FareAudit, manual AMI entry saved, switch
workstream → new timer is on FareAudit.

### Most recent client

`lastUsedPath` updates when a timer starts, a timer stops, or a manual entry is
saved — **except that it never changes while a timer is running** (a manual
entry for another client mid-timer leaves it alone). It does not update on
viewing entries or exporting.

### Menu

```
Start: <workstream>          ← one per shared workstream, for the most-recent client
…
Start other client ▸  AMI ▸  <workstream> …
                      …
─────────
This month: FareAudit 12.5h · AMI 3h
─────────
Add manual entry…
View entries…
Export ▸  FareAudit ▸ Current month / Previous month
          AMI       ▸ …
─────────
Add workstream…
Add client folder…
Launch at Login / Quit
```

While running: `Stop…`, `Switch workstream ▸` (stays on the running client),
`Discard timer`. "Start other client" is hidden while a timer runs.

Menu bar title: `▶ 0:42 · AMI/Architecture & design` (client display name + short
workstream). Idle stays `⏱`.

"Add client folder…" opens a folder picker. If the chosen folder isn't itself
named `timetracking`, use `<chosen>/timetracking`. Create it if missing and,
only if it has no `config.json`, write a new-client config (no rate, see
above) for Ted to edit. Add it to the registry; it
becomes the most recent client. With only one client registered, the
"Start other client" submenu is hidden.

### Forms and windows

- Manual entry: client picker first (default most recent), then workstream
  (shared list) and phase (that client's `currentPhase` default).
- Edit entry: the client is fixed (moving entries between clients is out of
  scope); workstream picker uses the shared list; phase picker uses that client's
  phases. An entry whose workstream is no longer in the list still shows it.
- Entries window: client picker at top (default most recent); title
  "<Client> Entries" instead of "FareAudit Entries". Overlap warnings consider
  timed entries from **all** clients.

### Errors

Each client loads independently. A corrupt `entries.json`/`config.json` blocks
writes for that client only and shows the error in the menu under that
client's name. A corrupt or unreadable `registry.json` blocks the whole app
(it's the list of where billing data lives). A registered folder that no
longer exists is shown as "missing" and skipped, not removed.

### Exports

Written into the client's own `timetracking/` folder as
`<projectName>-Time-YYYY-MM.{csv,pdf}` (fallback: folder display name).
Replaces the hardcoded `FareAudit-Time-` prefix. CSV gains a `phase_name`
column after `phase`.

### Housekeeping

- Rename the bundle to "TimeTracker", ID `com.launchbridge.timetracker`, in
  `Scripts/make-app.sh`. Ted removes the old "FareAudit TimeTracker.app" and
  re-enables Launch at Login once.
- `AppPaths` keeps its candidate list only for the first-run migration; remove
  the personal comment.
- README: rewrite the Data section (registry, per-client folders, filenames)
  and drop the "In progress" section once the work lands. The bundle rename
  and `<projectName>-` export prefix change names the README currently
  documents, so update those in the same step as each change.

## Decided by Ted

- Approach B (per-client folders).
- No mid-timer client switching; switching is stop then start.
- Per-client rate and phase structure; **workstreams shared** across clients,
  with an easy way to add one. The starting list is FareAudit's existing
  seven, unchanged; AMI's research and writing go under Architecture & design
  or Build, and "Partner/client calls" includes call prep.
- Pre-engagement time is shown at full value and credited 100%.
- Reports stay monthly.
- Time is logged on one Mac only (the laptop). Other machines may read the
  project folders but never run the app against them, so the registry and
  running timer being local to that Mac is correct, and no multi-writer
  protection is needed.

## Delivery in three steps

Each step is committed and pushed on `multi-engagement` before the next.

**Step 1 — Log AMI (first use).** Registry (hand-edited to add AMI); one
`Store` per client; config fields optional and no auto-created configs;
first-run registration guard; legacy `running.json` warning; global timer with
`engagementPath`; switch-workstream fix; `lastUsedPath` rules; "Start other
client" menu; client name in the menu-bar title; client picker on manual
entry; per-client error isolation; "This month" per client. Shared workstream
list (seeded from FareAudit). Exports keep today's behaviour per client.

**Step 2 — Billing (before AMI's first month-end).** Phases with basis and
discount; unknown-phase handling; currency; value / credit / net amount due;
unchanged FareAudit wording; per-client export filenames and Export submenu;
confirm before overwriting an export; CSV `phase_name` column; phase pickers
by name.

**Step 3 — Conveniences.** "Add workstream…", "Add client folder…", entries
window client picker and title, cross-client overlap warnings, bundle rename,
`AppPaths` cleanup, README rewrite.

## Builder's calls

Registry location and format, first-run migration and its guard, legacy
timer handling, menu layout, phase schema field names, unknown-phase handling,
error isolation, CSV column, bundle rename, when "most recent" updates, where
the shared workstream list lives and how it's seeded, Add-workstream
validation, confirm-before-overwrite on export. Several of these came from an
engineering-manager review of the first draft.
