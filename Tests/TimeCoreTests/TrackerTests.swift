import XCTest
@testable import TimeCore

final class TrackerTests: XCTestCase {
    var root: URL!
    var controlDir: URL!
    var acme: String!     // Acme/timetracking
    var globex: String!   // globex-site/timetracking
    let t0 = Date(timeIntervalSince1970: 1_798_000_000)   // 2026-12-23
    let fm = FileManager.default

    /// Acme's fixture config with currentPhase 2, so phase mix-ups show.
    let acmePhase2Config = Fixtures.legacyConfig
        .replacingOccurrences(of: "\"currentPhase\" : 0", with: "\"currentPhase\" : 2")

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("tracker-tests-\(UUID().uuidString)")
        controlDir = root.appendingPathComponent("control")
        acme = Registry.normalize(root.appendingPathComponent("Acme/timetracking").path)
        globex = Registry.normalize(root.appendingPathComponent("globex-site/timetracking").path)
    }

    override func tearDownWithError() throws {
        try? fm.removeItem(at: root)
    }

    // MARK: Helpers

    private func write(_ text: String, _ name: String, in folder: String) throws {
        let dir = URL(fileURLWithPath: folder)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: dir.appendingPathComponent(name))
    }

    /// Acme (fixture config at phase 2, plus entries) and Globex (config, no entries).
    private func makeClients() throws {
        try write(acmePhase2Config, "config.json", in: acme)
        try write(Fixtures.sampleEntries, "entries.json", in: acme)
        try write(Fixtures.minimalConfig, "config.json", in: globex)
    }

    private func register(_ paths: [String], lastUsed: String? = nil) throws {
        try ControlStore(directory: controlDir).saveRegistry(
            Registry(engagements: paths.map(RegisteredFolder.init(path:)),
                     lastUsedPath: lastUsed, workstreams: ["Admin", "Build (coding)"]))
    }

    private func tracker() -> Tracker {
        Tracker(control: ControlStore(directory: controlDir))
    }

    private func entriesOnDisk(_ folder: String) throws -> [TimeEntry] {
        try Store(directory: URL(fileURLWithPath: folder)).loadEntries()
    }

    private func savedRegistry() throws -> Registry? {
        try ControlStore(directory: controlDir).loadRegistry()
    }

    private var runningFile: URL { controlDir.appendingPathComponent("running.json") }

    // MARK: Loading

    func testFirstRunCreatesEmptyRegistryWithDefaultWorkstreams() throws {
        try makeClients()   // folders on disk are never registered automatically
        // An old per-folder timer is only reported for registered folders.
        try JSONCoding.encoder().encode(RunningTimer(start: t0, phase: 0, workstream: "Admin"))
            .write(to: URL(fileURLWithPath: acme + "/running.json"))
        let t = tracker()

        XCTAssertNil(t.globalError)
        XCTAssertEqual(t.clients.count, 0)
        XCTAssertNil(t.defaultClient)
        XCTAssertEqual(t.workstreams, Defaults.workstreams)
        XCTAssertEqual(t.legacyTimerWarnings, [])

        let saved = try XCTUnwrap(try savedRegistry())
        XCTAssertEqual(saved.uniquePaths, [])
        XCTAssertNil(saved.lastUsedPath)
        XCTAssertEqual(saved.workstreams, Defaults.workstreams)
    }

    func testCorruptRegistryRefusesAllWrites() throws {
        try makeClients()
        try write("garbage", "registry.json", in: controlDir.path)
        let timer = RunningTimer(start: t0, phase: 2, workstream: "Admin", engagementPath: acme)
        try ControlStore(directory: controlDir).saveRunningTimer(timer)
        let t = tracker()

        XCTAssertNotNil(t.globalError)
        XCTAssertEqual(t.clients.count, 0)
        XCTAssertNil(t.defaultClient)
        XCTAssertEqual(t.running, timer)

        XCTAssertThrowsError(try t.stop(end: t0.addingTimeInterval(600), note: ""))
        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: globex, now: t0))
        XCTAssertThrowsError(try t.addManualEntry(clientPath: globex, date: "2026-10-27", hours: 1,
                                                  workstream: "Admin", note: "", today: "2026-10-27"))
        t.discard()
        t.workstreams.append("New")

        XCTAssertEqual(t.running, timer)
        XCTAssertTrue(fm.fileExists(atPath: runningFile.path))
        XCTAssertEqual(try entriesOnDisk(acme).count, 1)
        XCTAssertFalse(fm.fileExists(atPath: globex + "/entries.json"))
        let registryText = try String(contentsOf: controlDir.appendingPathComponent("registry.json"))
        XCTAssertEqual(registryText, "garbage")
    }

    func testOneCorruptClientDoesNotBlockOthers() throws {
        try makeClients()
        try write("{", "entries.json", in: acme)
        try register([acme, globex])
        let t = tracker()

        XCTAssertNotNil(t.client(acme)?.error)
        XCTAssertEqual(t.client(acme)?.canWrite, false)
        XCTAssertNil(t.client(globex)?.error)
        XCTAssertEqual(t.defaultClient?.path, globex)   // no lastUsedPath: first writable

        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: acme, now: t0)) { error in
            guard case TrackerError.clientUnavailable = error else { return XCTFail("wrong error \(error)") }
        }
        try t.start(workstream: "Admin", clientPath: globex, now: t0)
        XCTAssertEqual(t.running?.engagementPath, globex)
        XCTAssertEqual(try String(contentsOf: URL(fileURLWithPath: acme + "/entries.json")), "{")
    }

    func testMissingFolderIsUnavailable() throws {
        try makeClients()
        let gone = Registry.normalize(root.appendingPathComponent("Gone/timetracking").path)
        try register([gone, acme, globex], lastUsed: gone)
        let t = tracker()

        XCTAssertEqual(t.clients.map(\.path), [gone, acme, globex])
        XCTAssertEqual(t.client(gone)?.error, "Folder not found")
        XCTAssertEqual(t.client(gone)?.displayName, "Gone")
        XCTAssertEqual(t.defaultClient?.path, gone)   // lastUsedPath wins even when unavailable

        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: gone, now: t0)) { error in
            guard case TrackerError.clientUnavailable = error else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertThrowsError(try t.addManualEntry(clientPath: gone, date: "2026-10-27", hours: 1,
                                                  workstream: "Admin", note: "", today: "2026-10-27"))
        XCTAssertFalse(fm.fileExists(atPath: gone))

        try t.start(workstream: "Admin", clientPath: acme, now: t0)
        try t.stop(end: t0.addingTimeInterval(3600), note: "")
        try t.addManualEntry(clientPath: globex, date: "2026-10-27", hours: 1,
                             workstream: "Admin", note: "", today: "2026-10-27")
        XCTAssertEqual(try entriesOnDisk(acme).count, 2)
        XCTAssertEqual(try entriesOnDisk(globex).count, 1)
        XCTAssertEqual(try savedRegistry()?.uniquePaths, [gone, acme, globex])   // skipped, not removed
    }

    func testMissingConfigIsUnavailable() throws {
        try makeClients()
        try fm.removeItem(atPath: globex + "/config.json")
        try register([acme, globex])
        let t = tracker()

        XCTAssertNil(t.client(globex)?.config)
        XCTAssertNotNil(t.client(globex)?.error)
        XCTAssertEqual(t.client(globex)?.canWrite, false)
        XCTAssertEqual(t.client(globex)?.displayName, "globex-site")
        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: globex, now: t0))
        XCTAssertFalse(fm.fileExists(atPath: globex + "/config.json"))
        XCTAssertTrue(t.client(acme)?.canWrite ?? false)
    }

    // MARK: Timer

    func testStartUsesClientPhaseAndRecordsPath() throws {
        try makeClients()
        try register([acme, globex], lastUsed: acme)
        let t = tracker()

        try t.start(workstream: "Admin", clientPath: globex, now: t0)
        XCTAssertEqual(t.running, RunningTimer(start: t0, phase: 0, workstream: "Admin", engagementPath: globex))
        XCTAssertEqual(try ControlStore(directory: controlDir).loadRunningTimer(), t.running)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, globex)
        XCTAssertEqual(t.defaultClient?.path, globex)

        t.discard()
        XCTAssertNil(t.running)
        XCTAssertFalse(fm.fileExists(atPath: runningFile.path))

        try t.start(workstream: "Admin", clientPath: acme, now: t0)
        XCTAssertEqual(t.running?.phase, 2)
        XCTAssertEqual(t.running?.engagementPath, acme)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, acme)
    }

    func testOnlyOneTimerAcrossClients() throws {
        try makeClients()
        try register([acme, globex])
        let t = tracker()

        try t.start(workstream: "Admin", clientPath: acme, now: t0)
        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: globex, now: t0)) { error in
            guard case TrackerError.timerAlreadyRunning = error else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertEqual(t.running?.engagementPath, acme)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, acme)
    }

    func testStopWritesToTimerClientNotDefault() throws {
        try makeClients()
        try register([acme, globex], lastUsed: globex)
        try ControlStore(directory: controlDir).saveRunningTimer(
            RunningTimer(start: t0, phase: 2, workstream: "Admin", engagementPath: acme))
        let t = tracker()
        XCTAssertEqual(t.defaultClient?.path, globex)

        try t.stop(end: t0.addingTimeInterval(5400), note: "done")

        let acmeEntries = try entriesOnDisk(acme)
        XCTAssertEqual(acmeEntries.count, 2)
        XCTAssertEqual(acmeEntries.last?.hours, 1.5)
        XCTAssertEqual(acmeEntries.last?.phase, 2)
        XCTAssertEqual(acmeEntries.last?.note, "done")
        XCTAssertEqual(t.client(acme)?.entries, acmeEntries)
        XCTAssertFalse(fm.fileExists(atPath: globex + "/entries.json"))
        XCTAssertNil(t.running)
        XCTAssertFalse(fm.fileExists(atPath: runningFile.path))
        XCTAssertEqual(t.defaultClient?.path, acme)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, acme)

        XCTAssertThrowsError(try t.stop(end: t0, note: "")) { error in
            guard case TrackerError.noTimer = error else { return XCTFail("wrong error \(error)") }
        }
    }

    func testSwitchStaysOnRunningClientAfterManualEntryElsewhere() throws {
        try makeClients()
        try register([acme, globex], lastUsed: acme)
        let t = tracker()
        let acmeConfig = try XCTUnwrap(t.client(acme)?.config)

        try t.start(workstream: "Admin", clientPath: acme, now: t0)
        try t.addManualEntry(clientPath: globex, date: "2026-10-27", hours: 1, workstream: "Admin", note: "", today: "2026-10-27")
        XCTAssertEqual(t.defaultClient?.path, acme)
        try t.switchWorkstream(to: "Build (coding)", end: t0.addingTimeInterval(1800), note: "")
        XCTAssertEqual(t.running?.engagementPath, acme)
        XCTAssertEqual(t.running?.phase, acmeConfig.currentPhase)
        XCTAssertEqual(t.running?.workstream, "Build (coding)")
        XCTAssertEqual(t.running?.start, t0.addingTimeInterval(1800))

        XCTAssertEqual(try entriesOnDisk(acme).last?.hours, 0.5)
        XCTAssertEqual(try entriesOnDisk(acme).last?.workstream, "Admin")
        XCTAssertEqual(try entriesOnDisk(globex).count, 1)
    }

    func testManualEntryUpdatesLastUsedOnlyWhenIdle() throws {
        try makeClients()
        try register([acme, globex], lastUsed: acme)
        let t = tracker()

        try t.addManualEntry(clientPath: globex, date: "2026-10-26", hours: 1.234,
                             workstream: "Admin", note: "call", today: "2026-10-27")
        XCTAssertEqual(t.defaultClient?.path, globex)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, globex)
        let manual = try XCTUnwrap(try entriesOnDisk(globex).first)
        XCTAssertEqual(manual.hours, 1.23)
        XCTAssertEqual(manual.phase, 0)
        XCTAssertNil(manual.start)

        try t.start(workstream: "Admin", clientPath: acme, now: t0)
        try t.addManualEntry(clientPath: globex, date: "2026-10-27", hours: 2,
                             workstream: "Admin", note: "", today: "2026-10-27")
        XCTAssertEqual(t.defaultClient?.path, acme)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, acme)

        XCTAssertThrowsError(try t.addManualEntry(clientPath: globex, date: "2026-10-28", hours: 1,
                                                  workstream: "Admin", note: "", today: "2026-10-27")) { error in
            XCTAssertEqual(error as? ValidationError, .futureDate)
        }
        XCTAssertEqual(try entriesOnDisk(globex).count, 2)
    }

    func testStopKeepsTimerWhenClientWriteFails() throws {
        try makeClients()
        try register([acme, globex])
        let t = tracker()
        try t.start(workstream: "Admin", clientPath: acme, now: t0)

        // entries.json becomes a non-empty directory: the atomic rename onto it fails.
        let entriesPath = acme + "/entries.json"
        try fm.removeItem(atPath: entriesPath)
        try write("x", "blocker", in: entriesPath)

        XCTAssertThrowsError(try t.stop(end: t0.addingTimeInterval(3600), note: "")) { error in
            guard case TrackerError.writeFailed = error else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertEqual(t.running?.engagementPath, acme)
        XCTAssertEqual(try ControlStore(directory: controlDir).loadRunningTimer(), t.running)
        XCTAssertEqual(t.client(acme)?.error?.hasSuffix(" Relaunch to retry."), true)
        XCTAssertEqual(t.client(acme)?.canWrite, false)
        XCTAssertEqual(t.client(acme)?.entries.count, 1)
        XCTAssertTrue(t.client(globex)?.canWrite ?? false)

        // Retrying is refused (the client is now in error) and the timer still survives.
        XCTAssertThrowsError(try t.stop(end: t0.addingTimeInterval(3600), note: ""))
        XCTAssertNotNil(t.running)
    }

    func testStopWritesToUnregisteredTimerFolder() throws {
        try makeClients()
        try register([acme, globex])
        try tracker().start(workstream: "Admin", clientPath: acme, now: t0)
        try register([globex], lastUsed: acme)   // Acme removed from registry.json by hand

        let t = tracker()
        XCTAssertNil(t.client(acme))
        XCTAssertEqual(t.running?.engagementPath, acme)

        try t.stop(end: t0.addingTimeInterval(3600), note: "")
        XCTAssertEqual(try entriesOnDisk(acme).count, 2)
        XCTAssertFalse(fm.fileExists(atPath: globex + "/entries.json"))
        XCTAssertNil(t.running)
        XCTAssertEqual(t.clients.map(\.path), [globex])
    }

    func testLegacyRunningTimerProducesWarningAndIsLeftInPlace() throws {
        try makeClients()
        try register([acme, globex])
        let legacy = RunningTimer(start: t0, phase: 0, workstream: "Docs & testing")
        let legacyData = try JSONCoding.encoder().encode(legacy)
        let legacyURL = URL(fileURLWithPath: acme + "/running.json")
        try legacyData.write(to: legacyURL)

        let t = tracker()
        let when = t0.formatted(date: .abbreviated, time: .shortened)
        XCTAssertEqual(t.legacyTimerWarnings, [
            "Acme: an old running timer from \(when) (Docs & testing) was found in running.json. "
                + "Log it as a manual entry, then delete that file."
        ])
        XCTAssertNil(t.running)

        try t.start(workstream: "Admin", clientPath: acme, now: t0)
        try t.stop(end: t0.addingTimeInterval(600), note: "")
        XCTAssertEqual(try Data(contentsOf: legacyURL), legacyData)
    }

    func testRegistryStateSurvivesReload() throws {
        try makeClients()
        try register([acme, globex], lastUsed: acme)
        let first = tracker()
        try first.start(workstream: "Admin", clientPath: globex, now: t0)
        first.workstreams.append("Research")

        let second = tracker()
        XCTAssertEqual(second.running, first.running)
        XCTAssertEqual(second.defaultClient?.path, globex)
        XCTAssertEqual(second.workstreams, ["Admin", "Build (coding)", "Research"])
        XCTAssertEqual(second.clients.map(\.path), [acme, globex])
    }

    func testMonthHoursPerClient() throws {
        try makeClients()
        let gone = Registry.normalize(root.appendingPathComponent("Gone/timetracking").path)
        try register([acme, gone, globex])
        let t = tracker()
        try t.addManualEntry(clientPath: globex, date: "2026-07-10", hours: 1.5,
                             workstream: "Admin", note: "", today: "2026-10-27")
        try t.addManualEntry(clientPath: globex, date: "2026-08-01", hours: 4,
                             workstream: "Admin", note: "", today: "2026-10-27")

        let july = t.monthHours(month: "2026-07")
        XCTAssertEqual(july.map(\.name), ["Acme", "Globex"])
        XCTAssertEqual(july.map(\.hours), [0.08, 1.5])
        XCTAssertEqual(t.monthHours(month: "2026-09").map(\.hours), [0, 0])
    }

    func testUpdateAndDeleteWriteOnlyThatClient() throws {
        try makeClients()
        try register([acme, globex], lastUsed: globex)
        let t = tracker()
        var entry = try XCTUnwrap(t.client(acme)?.entries.first)
        entry.note = "edited"

        try t.updateEntry(entry, clientPath: acme)
        XCTAssertEqual(try entriesOnDisk(acme).map(\.note), ["edited"])
        XCTAssertEqual(t.client(acme)?.entries.first?.note, "edited")

        try t.deleteEntry(id: entry.id, clientPath: acme)
        XCTAssertEqual(try entriesOnDisk(acme), [])
        XCTAssertEqual(t.client(acme)?.entries, [])
        XCTAssertFalse(fm.fileExists(atPath: globex + "/entries.json"))
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, globex)
    }

    func testWritesRefusedWhenClientFolderMovedAway() throws {
        try makeClients()
        try register([acme, globex])
        let t = tracker()
        try t.start(workstream: "Admin", clientPath: acme, now: t0)

        // Both project folders are renamed while the app runs.
        try fm.moveItem(at: root.appendingPathComponent("globex-site"),
                        to: root.appendingPathComponent("globex-site-moved"))
        try fm.moveItem(at: root.appendingPathComponent("Acme"),
                        to: root.appendingPathComponent("Acme-moved"))

        XCTAssertThrowsError(try t.addManualEntry(clientPath: globex, date: "2026-10-27", hours: 1,
                                                  workstream: "Admin", note: "", today: "2026-10-27"))
        XCTAssertEqual(t.client(globex)?.error, "Folder not found")
        XCTAssertFalse(fm.fileExists(atPath: globex))

        XCTAssertThrowsError(try t.stop(end: t0.addingTimeInterval(3600), note: ""))
        XCTAssertEqual(t.client(acme)?.error, "Folder not found")
        XCTAssertFalse(fm.fileExists(atPath: acme))
        XCTAssertEqual(t.running?.engagementPath, acme)
        XCTAssertEqual(try ControlStore(directory: controlDir).loadRunningTimer(), t.running)
    }

    func testCorruptRunningTimerBlocksStartAndIsLeftUntouched() throws {
        try makeClients()
        try register([acme, globex])
        try write("garbage", "running.json", in: controlDir.path)
        let t = tracker()

        XCTAssertNil(t.running)
        let warning = try XCTUnwrap(t.timerFileError)
        XCTAssertTrue(warning.contains(runningFile.path))
        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: acme, now: t0))
        t.discard()
        XCTAssertNil(t.running)
        XCTAssertEqual(try String(contentsOf: runningFile), "garbage")

        // Other writes still work.
        try t.addManualEntry(clientPath: globex, date: "2026-10-27", hours: 1,
                             workstream: "Admin", note: "", today: "2026-10-27")
        XCTAssertEqual(try entriesOnDisk(globex).count, 1)
    }

    func testUpdateAndDeleteThrowWhenEntryNotInClient() throws {
        try makeClients()
        try register([acme, globex])
        let t = tracker()
        let stranger = TimeEntry(date: "2026-10-01", hours: 1, phase: 0, workstream: "Admin", note: "")

        XCTAssertThrowsError(try t.updateEntry(stranger, clientPath: acme))
        XCTAssertThrowsError(try t.deleteEntry(id: stranger.id, clientPath: acme))
        XCTAssertEqual(try entriesOnDisk(acme).count, 1)
        XCTAssertEqual(t.client(acme)?.entries.count, 1)
        XCTAssertTrue(t.client(acme)?.canWrite ?? false)   // a bad id is not a client problem
    }
}
