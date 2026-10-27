# Multi-engagement Step 1 (Log AMI) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let one TimeTracker app log time against several clients, each stored in its own `timetracking/` folder, so AMI time can be logged alongside FareAudit.

**Architecture:** A small app-level registry (`registry.json` in Application Support) lists client folders, the last-used client and the shared workstream list. The single running timer moves to Application Support and records which client folder it belongs to. All multi-client rules live in a new UI-free `Tracker` class in `TimeCore` (unit tested); `AppState` becomes a thin SwiftUI wrapper around it.

**Tech Stack:** Swift 5.9, SwiftPM, SwiftUI `MenuBarExtra`, XCTest, macOS 14.

**Spec:** `docs/superpowers/specs/2026-10-27-multi-engagement-design.md` — this plan covers **"Delivery in three steps → Step 1"** only.

**Status (2026-10-27):** Plan written; no tasks started. Execution moves to another machine. Before Task 1: confirm `swift test` passes there on the unmodified branch (needs Xcode for XCTest), and choose subagent-driven or native execution.

## Global Constraints

- macOS 14, Swift tools 5.9, no third-party dependencies.
- All new logic in `TimeCore` with XCTest coverage; `TimeTracker` target stays UI wiring only.
- Old `config.json`, `entries.json`, `running.json` must still decode. `workstreams` and `hourlyRate` become optional.
- No auto-created configs: a registered folder without `config.json` is an error for that client.
- Never move or delete a legacy per-folder `running.json`; warn only.
- Exactly one timer globally. Switching workstream restarts on the **running timer's client**. `lastUsedPath` never changes while a timer runs.
- A failed write for one client blocks writes for that client only; a corrupt `registry.json` blocks the whole app.
- Existing JSON encoding conventions: `JSONCoding.encoder()` / `decoder()`, atomic writes.
- Commit after each task; push only at the end of the step (Task 5), when Ted says so.
- **Build environment:** when the repo is on the SMB share (`/Volumes/user/...`), always pass `--scratch-path <local dir>` to `swift build/test/run` — building into `.build/` on the share fails with index-store "failed to rename … File exists" errors. Tests need XCTest, which ships with full Xcode, not the Command Line Tools alone.

## Review Focus

1. **Manual entry for another client while a timer runs, then Switch workstream** → the new timer stays on the running client, with that client's `currentPhase`. Test in Task 3.
2. **A registered folder is missing** (renamed, unmounted) → that client shows "missing" and can't be started or written; other clients work normally. Test in Task 3.
3. **Stopping a timer when the timer's client can't be written** (corrupt or failing `entries.json`) → the timer is kept, nothing is lost, the error is shown for that client. Test in Task 3.
4. **The same folder registered twice**, or with a trailing slash / `..` → it appears once. Test in Task 2.
5. **The running timer's folder was removed from `registry.json` by hand** → stopping still writes the entry into that timer's folder (the folder is the client), as long as the folder exists. Test in Task 3.

---

## File Structure

| File | Responsibility |
|---|---|
| `Sources/TimeCore/Models.swift` (modify) | `Config.workstreams` / `hourlyRate` optional |
| `Sources/TimeCore/Store.swift` (modify) | Missing `config.json` throws instead of writing a default |
| `Sources/TimeCore/ReportExport.swift` (modify) | Report with no rate shows hours only |
| `Sources/TimeCore/RunningTimer.swift` (modify) | `engagementPath`; per-folder timer becomes read-only legacy |
| `Sources/TimeCore/Registry.swift` (create) | `Registry` model, path normalisation, first-run builder |
| `Sources/TimeCore/ControlStore.swift` (create) | Reads/writes `registry.json` + global `running.json` |
| `Sources/TimeCore/Tracker.swift` (create) | Multi-client state and rules (start/stop/switch/manual/recency/errors) |
| `Sources/TimeTracker/AppPaths.swift` (modify) | Application Support dir (with env override), legacy folder |
| `Sources/TimeTracker/AppState.swift` (modify) | Thin `ObservableObject` wrapper over `Tracker` |
| `Sources/TimeTracker/{MenuContent,StopTimerView,ManualEntryView,EntriesView,Exporter,TimeTrackerApp}.swift` (modify) | UI for clients |
| `Tests/TimeCoreTests/Fixtures.swift` (create) | Real legacy FareAudit JSON + AMI config as string fixtures |
| `Tests/TimeCoreTests/RegistryTests.swift`, `TrackerTests.swift` (create) | New tests |

---

### Task 1: Optional config fields, no auto-created config, rate-less report

**Files:**
- Modify: `Sources/TimeCore/Models.swift:78-101`, `Sources/TimeCore/Store.swift:33-37`, `Sources/TimeCore/StoreError` (same file), `Sources/TimeCore/ReportExport.swift:39-50`
- Modify (compile only): `Sources/TimeTracker/*.swift` call sites of `config.workstreams` → `config.workstreams ?? []` (replaced properly in Task 4)
- Create: `Tests/TimeCoreTests/Fixtures.swift`
- Test: `Tests/TimeCoreTests/ModelsTests.swift`, `StoreTests.swift`, `ReportExportTests.swift`

**Interfaces:**
- Produces: `Config.workstreams: [String]?`, `Config.hourlyRate: Double?`; `StoreError.missingConfig(URL)`; `Store.loadConfig() throws -> Config` (throws `.missingConfig` when absent); `Fixtures.fareAuditConfig`, `Fixtures.fareAuditEntries`, `Fixtures.amiConfig: String`.

- [ ] **Step 1: Add fixtures.** `Fixtures.fareAuditConfig` = the exact current contents of `../timetracking/config.json` (7 workstreams, `currentPhase` 0, `hourlyRate` 275, no `projectName`). `Fixtures.fareAuditEntries` = a one-entry array in the same shape as `../timetracking/entries.json` (copy the structure, replace the note with `"fixture"`). `Fixtures.amiConfig` = the AMI config from the spec (`projectName` "AMI", `currency` "EUR", `currentPhase` 0, `phases` array, **no** `hourlyRate`, **no** `workstreams`).

- [ ] **Step 2: Write failing tests**

```swift
// ModelsTests
func testAMIConfigDecodesWithoutRateOrWorkstreams() throws {
    let c = try JSONCoding.decoder().decode(Config.self, from: Data(Fixtures.amiConfig.utf8))
    XCTAssertEqual(c.projectName, "AMI")
    XCTAssertNil(c.hourlyRate)
    XCTAssertNil(c.workstreams)
    XCTAssertEqual(c.currentPhase, 0)
}
func testRealFareAuditConfigStillDecodes() throws {
    let c = try JSONCoding.decoder().decode(Config.self, from: Data(Fixtures.fareAuditConfig.utf8))
    XCTAssertEqual(c.workstreams?.count, 7)
    XCTAssertEqual(c.hourlyRate, 275)
}
// StoreTests
func testMissingConfigThrowsAndWritesNothing() {
    // empty temp dir
    XCTAssertThrowsError(try store.loadConfig()) { XCTAssertEqual(($0 as? StoreError)?.isMissingConfig, true) }
    XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("config.json").path))
}
// ReportExportTests
func testNoRateShowsHoursOnly() {
    var config = Config.default; config.hourlyRate = nil
    let rollup = Rollups.rollup(month: "2026-08", entries: [entry("2026-08-03", 4, phase: 1)])
    let html = ReportHTML.html(for: rollup, config: config)
    XCTAssertTrue(html.contains("4.0"))
    XCTAssertFalse(html.contains("$"))
    XCTAssertFalse(html.contains("Amount due"))
}
```

Note: `phases`/`currency` in the AMI fixture are unknown keys to today's `Config`; synthesized `Decodable` ignores them. That's intended for Step 1.

- [ ] **Step 3: Run** `swift test --filter "ModelsTests|StoreTests|ReportExportTests"` — Expected: the four new tests FAIL (compile error on optional access / missing case).

- [ ] **Step 4: Implement.** Make the two fields optional (init defaults stay as today for `Config.default`). Add `StoreError.missingConfig(URL)` with message `"<file> is missing. Create it (see the design doc), then relaunch."` and a `public var isMissingConfig: Bool`. `loadConfig` throws it instead of writing `Config.default`. In `ReportHTML`, the "Hourly hours / Amount due" rows render only when `config.hourlyRate != nil`; the hourly-hours row itself still shows. Patch UI call sites with `?? []` so the app compiles.

- [ ] **Step 5: Run** `swift test` — Expected: all tests PASS (update `testConfigDefaults` to `c.workstreams?.count`).

- [ ] **Step 6: Commit** `git commit -m "Make workstreams/rate optional and stop auto-creating config.json"`

---

### Task 2: Registry, control store, global running timer

**Files:**
- Create: `Sources/TimeCore/Registry.swift`, `Sources/TimeCore/ControlStore.swift`
- Modify: `Sources/TimeCore/RunningTimer.swift`
- Test: `Tests/TimeCoreTests/RegistryTests.swift`, `Tests/TimeCoreTests/RunningTimerTests.swift`

**Interfaces:**
- Consumes: `Config` (Task 1).
- Produces:
  - `public struct RegisteredFolder: Codable, Equatable { public var path: String }`
  - `public struct Registry: Codable, Equatable { public var engagements: [RegisteredFolder]; public var lastUsedPath: String?; public var workstreams: [String] }`
  - `Registry.normalize(_ path: String) -> String` — standardized absolute path, no trailing slash.
  - `Registry.uniquePaths: [String]` — normalized, de-duplicated, in file order.
  - `Registry.initial(legacyFolder: URL, fileManager: FileManager = .default) -> Registry` — registers `legacyFolder` only if `legacyFolder/entries.json` exists; `workstreams` = that folder's `config.json` workstreams if decodable, else `Config.default.workstreams!`; `lastUsedPath` = the folder or nil.
  - `public final class ControlStore { init(directory: URL); loadRegistry() throws -> Registry?; saveRegistry(_:) throws; loadRunningTimer() -> RunningTimer?; saveRunningTimer(_:) throws; clearRunningTimer() }` — files `registry.json`, `running.json`; corrupt registry throws `StoreError.corruptFile`.
  - `RunningTimer.engagementPath: String?` (new init parameter, default nil).
  - `Store.legacyRunningTimer() -> RunningTimer?` — read-only; replaces `Store.loadRunningTimer/saveRunningTimer/clearRunningTimer`.

- [ ] **Step 1: Write failing tests**

```swift
func testInitialRegistersLegacyFolderOnlyWhenEntriesExist()       // temp dir with/without entries.json
func testInitialSeedsWorkstreamsFromLegacyConfig()                // write Fixtures.fareAuditConfig → 7, "Architecture & design" first
func testInitialFallsBackToDefaultWorkstreamsWithoutConfig()
func testDuplicateAndUnnormalizedPathsCollapse() {
    let r = Registry(engagements: [.init(path: "/a/b/timetracking"), .init(path: "/a/b/timetracking/"),
                                   .init(path: "/a/x/../b/timetracking")], lastUsedPath: nil, workstreams: [])
    XCTAssertEqual(r.uniquePaths, ["/a/b/timetracking"])
}
func testControlStoreRoundTripsRegistryAndTimer()
func testCorruptRegistryThrows()
func testLegacyRunningJSONWithoutEngagementPathDecodes()          // engagementPath == nil
func testStoreLegacyTimerIsReadOnly()                             // file still present after read
```

- [ ] **Step 2: Run** `swift test --filter "RegistryTests|RunningTimerTests"` — Expected: FAIL (types undefined).

- [ ] **Step 3: Implement** the interfaces above. `ControlStore` reuses the same atomic-write approach as `Store.atomicWrite` (extract a shared internal helper if it keeps both short). Update existing `RunningTimerTests` that used `store.saveRunningTimer` to use `ControlStore`.

- [ ] **Step 4: Run** `swift test` — Expected: PASS (UI target may need `AppState` to call `Store.legacyRunningTimer()` temporarily to compile; Task 4 replaces it).

- [ ] **Step 5: Commit** `git commit -m "Add client registry and global running timer store"`

---

### Task 3: `Tracker` — multi-client rules

**Files:**
- Create: `Sources/TimeCore/Tracker.swift`
- Test: `Tests/TimeCoreTests/TrackerTests.swift`

**Interfaces:**
- Consumes: `Registry`, `ControlStore`, `Store`, `Config`, `RunningTimer`, `Validation`, `Rollups`.
- Produces:

```swift
public struct Client: Identifiable {
    public let path: String                 // normalized; also the id
    public var config: Config?
    public var entries: [TimeEntry]
    public var error: String?               // load or write failure, or "Folder not found"
    public var displayName: String          // non-empty projectName, else name of folder containing timetracking/
    public var canWrite: Bool               // error == nil && config != nil
    public var id: String { path }
}
public enum TrackerError: LocalizedError { case clientUnavailable(String), timerAlreadyRunning, noTimer, writeFailed(String) }

public final class Tracker {
    public init(control: ControlStore, legacyFolder: URL, makeStore: (URL) -> Store = Store.init(directory:))
    public private(set) var clients: [Client]
    public private(set) var running: RunningTimer?
    public private(set) var globalError: String?            // corrupt registry: all writes refused
    public private(set) var legacyTimerWarnings: [String]   // one line per folder with a legacy running.json
    public var workstreams: [String]
    public var defaultClient: Client?                       // lastUsedPath if registered, else first writable, else first
    public func client(_ path: String) -> Client?
    public func start(workstream: String, clientPath: String, now: Date) throws
    public func stop(end: Date, note: String) throws
    public func switchWorkstream(to workstream: String, end: Date, note: String) throws
    public func discard()
    public func addManualEntry(clientPath: String, date: String, hours: Double,
                               workstream: String, note: String, today: String) throws
    public func updateEntry(_ entry: TimeEntry, clientPath: String) throws
    public func deleteEntry(id: UUID, clientPath: String) throws
    public func monthHours(month: String) -> [(name: String, hours: Double)]   // registered clients with config, in registry order
}
```

Rules the tests pin:
- `init`: load registry (or build `Registry.initial` and save it); corrupt registry → `globalError`, no clients. Each folder loads independently (missing folder → `error = "Folder not found"`). Legacy warning text: `"<displayName>: an old running timer from <start, abbreviated date + short time> (<workstream>) was found in running.json. Log it as a manual entry, then delete that file."`
- `start`: refuses if a timer runs or the client can't write; phase = that client's `currentPhase`; sets `lastUsedPath` to the client and saves the registry.
- `stop`: target folder = `running.engagementPath` — use the registered client if present, else load a `Store` for that folder directly (Review Focus 5). Entry appended via that client's store; on write failure set that client's `error`, keep the timer, throw `.writeFailed`. On success clear timer, set `lastUsedPath` to that client.
- `switchWorkstream`: `stop` then `start(workstream:, clientPath: <the stopped timer's path>, now: end)`.
- `addManualEntry`: validates via `Validation.validateManualEntry`; phase = client's `currentPhase`; updates `lastUsedPath` **only if no timer is running**.
- `updateEntry` / `deleteEntry`: write to that client's store only; don't touch `lastUsedPath`.

- [ ] **Step 1: Write failing tests** (each builds temp client folders with `Fixtures` + a temp `ControlStore` dir):

```swift
func testFirstRunRegistersFareAuditAndSeedsWorkstreams()
func testCorruptRegistryRefusesAllWrites()
func testOneCorruptClientDoesNotBlockOthers()            // FA entries.json = "{", AMI still startable
func testMissingFolderIsUnavailable()                    // Review Focus 2: start throws .clientUnavailable; others fine
func testMissingConfigIsUnavailable()
func testStartUsesClientPhaseAndRecordsPath()            // AMI currentPhase 0, FA set to 2 → timer phase per client
func testOnlyOneTimerAcrossClients()                     // start FA then start AMI throws .timerAlreadyRunning
func testStopWritesToTimerClientNotDefault()
func testSwitchStaysOnRunningClientAfterManualEntryElsewhere() {   // Review Focus 1
    try t.start(workstream: "Admin", clientPath: fa, now: t0)
    try t.addManualEntry(clientPath: ami, date: "2026-10-27", hours: 1, workstream: "Admin", note: "", today: "2026-10-27")
    XCTAssertEqual(t.defaultClient?.path, fa)
    try t.switchWorkstream(to: "Build (hands-on)", end: t0.addingTimeInterval(1800), note: "")
    XCTAssertEqual(t.running?.engagementPath, fa)
    XCTAssertEqual(t.running?.phase, faConfig.currentPhase)
}
func testManualEntryUpdatesLastUsedOnlyWhenIdle()
func testStopKeepsTimerWhenClientWriteFails()            // Review Focus 3: make FA entries.json a directory → write fails
func testStopWritesToUnregisteredTimerFolder()           // Review Focus 5
func testLegacyRunningTimerProducesWarningAndIsLeftInPlace()
func testRegistryStateSurvivesReload()                   // new Tracker on same dirs sees timer + lastUsedPath
func testMonthHoursPerClient()
```

- [ ] **Step 2: Run** `swift test --filter TrackerTests` — Expected: FAIL (`Tracker` undefined).

- [ ] **Step 3: Implement** `Tracker` per the interface and rules above.

- [ ] **Step 4: Run** `swift test` — Expected: all PASS.

- [ ] **Step 5: Commit** `git commit -m "Add Tracker with per-client stores and timer rules"`

---

### Task 4: Wire the UI to `Tracker`

**Files:**
- Modify: `Sources/TimeTracker/AppPaths.swift`, `AppState.swift`, `MenuContent.swift`, `StopTimerView.swift`, `ManualEntryView.swift`, `EntriesView.swift`, `Exporter.swift`, `TimeTrackerApp.swift`

**Interfaces:**
- Consumes: everything `Tracker` produces.
- Produces: `AppPaths.supportDirectory: URL` = `$TIMETRACKER_SUPPORT_DIR` if set, else `~/Library/Application Support/TimeTracker`; `AppPaths.legacyFolder` (today's candidate logic; drop the personal comment wording). `AppState` exposes `tracker` plus `@Published now`, `pendingSwitchWorkstream`, and forwards each mutating call with `objectWillChange.send()`; write errors surface as `lastError: String?`.

UI requirements (spec "Menu", "Forms and windows", Step 1 scope):
- Menu, idle: `Start: <workstream>` for `defaultClient` (shared workstreams), a header line `Client: <name>`; `Start other client ▸ <name> ▸ <workstream>` only when >1 client; unavailable clients listed disabled with their error.
- Menu, running: `Stop…`, `Switch workstream ▸`, `Discard timer`; no "Start other client".
- Errors: `globalError`, each client's `error`, each `legacyTimerWarnings` line, shown at the top as today.
- `This month: FareAudit 12.5h · AMI 3h` from `monthHours`.
- Menu-bar title: `▶ 0:42 · <client>/<short workstream>`.
- Stop window: "Save & switch" calls `tracker.switchWorkstream` (not stop + start).
- Manual entry: client `Picker` first, default `defaultClient`; workstream picker uses shared list.
- Entries window: shows `defaultClient`; window title `"<name> Entries"` via `.navigationTitle`; edits/deletes go to that client.
- Export: acts on `defaultClient`, menu labels include the client name; filename prefix `<displayName>-Time-` (FareAudit's display name falls back to the folder name "FareAudit", so its filenames are unchanged); written into that client's folder. (Small pull-forward from Step 2 so AMI exports aren't labelled FareAudit.)

- [ ] **Step 1: Implement** the above. Keep views' existing layout and idioms.

- [ ] **Step 2: Build** `swift build` — Expected: succeeds with no warnings introduced.

- [ ] **Step 3: Manual check against throwaway data** (never the real folders):

```bash
S=$(mktemp -d); mkdir -p $S/support $S/fa/timetracking $S/ami/timetracking
# write Fixtures.fareAuditConfig/Entries into fa, Fixtures.amiConfig into ami,
# and a registry.json in support listing both, lastUsedPath = fa
TIMETRACKER_SUPPORT_DIR=$S/support swift run
```

Expected: menu shows FareAudit's Start items and `Start other client ▸ AMI`; starting AMI shows `▶ 0:00 · AMI/…`; Stop writes into `$S/ami/timetracking/entries.json`; manual FA entry while AMI runs, then Switch → timer stays on AMI; `registry.json` `lastUsedPath` = AMI. Corrupting `$S/fa/timetracking/entries.json` disables only FareAudit.

- [ ] **Step 4: Run** `swift test` — Expected: all PASS.

- [ ] **Step 5: Commit** `git commit -m "Wire menu, forms and exports to multi-client Tracker"`

---

### Task 5: Set up AMI, install, document, push (with Ted)

**Files:**
- Modify: `README.md` ("In progress" section: Step 1 done; how to register a client folder by hand)

- [ ] **Step 1:** Update README "In progress" section: Step 1 shipped; to add a client, create `<project>/timetracking/config.json` (example: AMI config from the spec) and add its folder to `~/Library/Application Support/TimeTracker/registry.json`. Commit `git commit -m "Document hand registration of client folders"`.
- [ ] **Step 2 (Ted):** stop any running timer in the current app, then quit it.
- [ ] **Step 3:** `Scripts/make-app.sh`; launch. Expected: `registry.json` created with the FareAudit folder and seven workstreams; menu unchanged apart from client name.
- [ ] **Step 4 (with Ted's OK):** create `~/Projects/21materials/timetracking/config.json` from `Fixtures.amiConfig`, add that folder to `registry.json`, relaunch. Expected: `Start other client ▸ AMI` appears.
- [ ] **Step 5:** `git push` (Ted has asked for a push between steps).
