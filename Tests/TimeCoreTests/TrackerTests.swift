import XCTest
@testable import TimeCore

final class TrackerTests: XCTestCase {
    var root: URL!
    var controlDir: URL!
    var fa: String!     // FareAudit/timetracking
    var ami: String!    // 21materials/timetracking
    let t0 = Date(timeIntervalSince1970: 1_798_000_000)   // 2026-12-23
    let fm = FileManager.default

    /// FareAudit's fixture config with currentPhase 2, so phase mix-ups show.
    let faPhase2Config = Fixtures.fareAuditConfig
        .replacingOccurrences(of: "\"currentPhase\" : 0", with: "\"currentPhase\" : 2")

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("tracker-tests-\(UUID().uuidString)")
        controlDir = root.appendingPathComponent("control")
        fa = Registry.normalize(root.appendingPathComponent("FareAudit/timetracking").path)
        ami = Registry.normalize(root.appendingPathComponent("21materials/timetracking").path)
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

    /// FareAudit (fixture config + entries, phase 2 unless overridden) and AMI (config, no entries).
    private func makeClients(faConfig: String? = nil) throws {
        try write(faConfig ?? faPhase2Config, "config.json", in: fa)
        try write(Fixtures.fareAuditEntries, "entries.json", in: fa)
        try write(Fixtures.amiConfig, "config.json", in: ami)
    }

    private func register(_ paths: [String], lastUsed: String? = nil) throws {
        try ControlStore(directory: controlDir).saveRegistry(
            Registry(engagements: paths.map(RegisteredFolder.init(path:)),
                     lastUsedPath: lastUsed, workstreams: ["Admin", "Build (hands-on)"]))
    }

    private func tracker() -> Tracker {
        Tracker(control: ControlStore(directory: controlDir),
                legacyFolder: URL(fileURLWithPath: fa))
    }

    private func entriesOnDisk(_ folder: String) throws -> [TimeEntry] {
        try Store(directory: URL(fileURLWithPath: folder)).loadEntries()
    }

    private func savedRegistry() throws -> Registry? {
        try ControlStore(directory: controlDir).loadRegistry()
    }

    private var runningFile: URL { controlDir.appendingPathComponent("running.json") }

    // MARK: Loading

    func testFirstRunRegistersFareAuditAndSeedsWorkstreams() throws {
        try makeClients(faConfig: Fixtures.fareAuditConfig)
        let t = tracker()

        XCTAssertNil(t.globalError)
        XCTAssertEqual(t.clients.map(\.path), [fa])
        XCTAssertEqual(t.clients.first?.displayName, "FareAudit")
        XCTAssertEqual(t.clients.first?.entries.count, 1)
        XCTAssertTrue(t.clients.first?.canWrite ?? false)
        XCTAssertEqual(t.workstreams, Config.default.workstreams)
        XCTAssertEqual(t.defaultClient?.path, fa)

        let saved = try XCTUnwrap(try savedRegistry())
        XCTAssertEqual(saved.uniquePaths, [fa])
        XCTAssertEqual(saved.lastUsedPath, fa)
        XCTAssertEqual(saved.workstreams.count, 7)
    }

    func testCorruptRegistryRefusesAllWrites() throws {
        try makeClients()
        try write("garbage", "registry.json", in: controlDir.path)
        let timer = RunningTimer(start: t0, phase: 2, workstream: "Admin", engagementPath: fa)
        try ControlStore(directory: controlDir).saveRunningTimer(timer)
        let t = tracker()

        XCTAssertNotNil(t.globalError)
        XCTAssertEqual(t.clients.count, 0)
        XCTAssertNil(t.defaultClient)
        XCTAssertEqual(t.running, timer)

        XCTAssertThrowsError(try t.stop(end: t0.addingTimeInterval(600), note: ""))
        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: ami, now: t0))
        XCTAssertThrowsError(try t.addManualEntry(clientPath: ami, date: "2026-10-27", hours: 1,
                                                  workstream: "Admin", note: "", today: "2026-10-27"))
        t.discard()
        t.workstreams.append("New")

        XCTAssertEqual(t.running, timer)
        XCTAssertTrue(fm.fileExists(atPath: runningFile.path))
        XCTAssertEqual(try entriesOnDisk(fa).count, 1)
        XCTAssertFalse(fm.fileExists(atPath: ami + "/entries.json"))
        let registryText = try String(contentsOf: controlDir.appendingPathComponent("registry.json"))
        XCTAssertEqual(registryText, "garbage")
    }

    func testOneCorruptClientDoesNotBlockOthers() throws {
        try makeClients()
        try write("{", "entries.json", in: fa)
        try register([fa, ami])
        let t = tracker()

        XCTAssertNotNil(t.client(fa)?.error)
        XCTAssertEqual(t.client(fa)?.canWrite, false)
        XCTAssertNil(t.client(ami)?.error)
        XCTAssertEqual(t.defaultClient?.path, ami)   // no lastUsedPath: first writable

        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: fa, now: t0)) { error in
            guard case TrackerError.clientUnavailable = error else { return XCTFail("wrong error \(error)") }
        }
        try t.start(workstream: "Admin", clientPath: ami, now: t0)
        XCTAssertEqual(t.running?.engagementPath, ami)
        XCTAssertEqual(try String(contentsOf: URL(fileURLWithPath: fa + "/entries.json")), "{")
    }

    func testMissingFolderIsUnavailable() throws {
        try makeClients()
        let gone = Registry.normalize(root.appendingPathComponent("Gone/timetracking").path)
        try register([gone, fa, ami], lastUsed: gone)
        let t = tracker()

        XCTAssertEqual(t.clients.map(\.path), [gone, fa, ami])
        XCTAssertEqual(t.client(gone)?.error, "Folder not found")
        XCTAssertEqual(t.client(gone)?.displayName, "Gone")
        XCTAssertEqual(t.defaultClient?.path, gone)   // lastUsedPath wins even when unavailable

        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: gone, now: t0)) { error in
            guard case TrackerError.clientUnavailable = error else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertThrowsError(try t.addManualEntry(clientPath: gone, date: "2026-10-27", hours: 1,
                                                  workstream: "Admin", note: "", today: "2026-10-27"))
        XCTAssertFalse(fm.fileExists(atPath: gone))

        try t.start(workstream: "Admin", clientPath: fa, now: t0)
        try t.stop(end: t0.addingTimeInterval(3600), note: "")
        try t.addManualEntry(clientPath: ami, date: "2026-10-27", hours: 1,
                             workstream: "Admin", note: "", today: "2026-10-27")
        XCTAssertEqual(try entriesOnDisk(fa).count, 2)
        XCTAssertEqual(try entriesOnDisk(ami).count, 1)
        XCTAssertEqual(try savedRegistry()?.uniquePaths, [gone, fa, ami])   // skipped, not removed
    }

    func testMissingConfigIsUnavailable() throws {
        try makeClients()
        try fm.removeItem(atPath: ami + "/config.json")
        try register([fa, ami])
        let t = tracker()

        XCTAssertNil(t.client(ami)?.config)
        XCTAssertNotNil(t.client(ami)?.error)
        XCTAssertEqual(t.client(ami)?.canWrite, false)
        XCTAssertEqual(t.client(ami)?.displayName, "21materials")
        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: ami, now: t0))
        XCTAssertFalse(fm.fileExists(atPath: ami + "/config.json"))
        XCTAssertTrue(t.client(fa)?.canWrite ?? false)
    }

    // MARK: Timer

    func testStartUsesClientPhaseAndRecordsPath() throws {
        try makeClients()
        try register([fa, ami], lastUsed: fa)
        let t = tracker()

        try t.start(workstream: "Admin", clientPath: ami, now: t0)
        XCTAssertEqual(t.running, RunningTimer(start: t0, phase: 0, workstream: "Admin", engagementPath: ami))
        XCTAssertEqual(try ControlStore(directory: controlDir).loadRunningTimer(), t.running)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, ami)
        XCTAssertEqual(t.defaultClient?.path, ami)

        t.discard()
        XCTAssertNil(t.running)
        XCTAssertFalse(fm.fileExists(atPath: runningFile.path))

        try t.start(workstream: "Admin", clientPath: fa, now: t0)
        XCTAssertEqual(t.running?.phase, 2)
        XCTAssertEqual(t.running?.engagementPath, fa)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, fa)
    }

    func testOnlyOneTimerAcrossClients() throws {
        try makeClients()
        try register([fa, ami])
        let t = tracker()

        try t.start(workstream: "Admin", clientPath: fa, now: t0)
        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: ami, now: t0)) { error in
            guard case TrackerError.timerAlreadyRunning = error else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertEqual(t.running?.engagementPath, fa)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, fa)
    }

    func testStopWritesToTimerClientNotDefault() throws {
        try makeClients()
        try register([fa, ami], lastUsed: ami)
        try ControlStore(directory: controlDir).saveRunningTimer(
            RunningTimer(start: t0, phase: 2, workstream: "Admin", engagementPath: fa))
        let t = tracker()
        XCTAssertEqual(t.defaultClient?.path, ami)

        try t.stop(end: t0.addingTimeInterval(5400), note: "done")

        let faEntries = try entriesOnDisk(fa)
        XCTAssertEqual(faEntries.count, 2)
        XCTAssertEqual(faEntries.last?.hours, 1.5)
        XCTAssertEqual(faEntries.last?.phase, 2)
        XCTAssertEqual(faEntries.last?.note, "done")
        XCTAssertEqual(t.client(fa)?.entries, faEntries)
        XCTAssertFalse(fm.fileExists(atPath: ami + "/entries.json"))
        XCTAssertNil(t.running)
        XCTAssertFalse(fm.fileExists(atPath: runningFile.path))
        XCTAssertEqual(t.defaultClient?.path, fa)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, fa)

        XCTAssertThrowsError(try t.stop(end: t0, note: "")) { error in
            guard case TrackerError.noTimer = error else { return XCTFail("wrong error \(error)") }
        }
    }

    func testSwitchStaysOnRunningClientAfterManualEntryElsewhere() throws {
        try makeClients()
        try register([fa, ami], lastUsed: fa)
        let t = tracker()
        let faConfig = try XCTUnwrap(t.client(fa)?.config)

        try t.start(workstream: "Admin", clientPath: fa, now: t0)
        try t.addManualEntry(clientPath: ami, date: "2026-10-27", hours: 1, workstream: "Admin", note: "", today: "2026-10-27")
        XCTAssertEqual(t.defaultClient?.path, fa)
        try t.switchWorkstream(to: "Build (hands-on)", end: t0.addingTimeInterval(1800), note: "")
        XCTAssertEqual(t.running?.engagementPath, fa)
        XCTAssertEqual(t.running?.phase, faConfig.currentPhase)
        XCTAssertEqual(t.running?.workstream, "Build (hands-on)")
        XCTAssertEqual(t.running?.start, t0.addingTimeInterval(1800))

        XCTAssertEqual(try entriesOnDisk(fa).last?.hours, 0.5)
        XCTAssertEqual(try entriesOnDisk(fa).last?.workstream, "Admin")
        XCTAssertEqual(try entriesOnDisk(ami).count, 1)
    }

    func testManualEntryUpdatesLastUsedOnlyWhenIdle() throws {
        try makeClients()
        try register([fa, ami], lastUsed: fa)
        let t = tracker()

        try t.addManualEntry(clientPath: ami, date: "2026-10-26", hours: 1.234,
                             workstream: "Admin", note: "call", today: "2026-10-27")
        XCTAssertEqual(t.defaultClient?.path, ami)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, ami)
        let manual = try XCTUnwrap(try entriesOnDisk(ami).first)
        XCTAssertEqual(manual.hours, 1.23)
        XCTAssertEqual(manual.phase, 0)
        XCTAssertNil(manual.start)

        try t.start(workstream: "Admin", clientPath: fa, now: t0)
        try t.addManualEntry(clientPath: ami, date: "2026-10-27", hours: 2,
                             workstream: "Admin", note: "", today: "2026-10-27")
        XCTAssertEqual(t.defaultClient?.path, fa)
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, fa)

        XCTAssertThrowsError(try t.addManualEntry(clientPath: ami, date: "2026-10-28", hours: 1,
                                                  workstream: "Admin", note: "", today: "2026-10-27")) { error in
            XCTAssertEqual(error as? ValidationError, .futureDate)
        }
        XCTAssertEqual(try entriesOnDisk(ami).count, 2)
    }

    func testStopKeepsTimerWhenClientWriteFails() throws {
        try makeClients()
        try register([fa, ami])
        let t = tracker()
        try t.start(workstream: "Admin", clientPath: fa, now: t0)

        // entries.json becomes a non-empty directory: the atomic rename onto it fails.
        let entriesPath = fa + "/entries.json"
        try fm.removeItem(atPath: entriesPath)
        try write("x", "blocker", in: entriesPath)

        XCTAssertThrowsError(try t.stop(end: t0.addingTimeInterval(3600), note: "")) { error in
            guard case TrackerError.writeFailed = error else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertEqual(t.running?.engagementPath, fa)
        XCTAssertEqual(try ControlStore(directory: controlDir).loadRunningTimer(), t.running)
        XCTAssertEqual(t.client(fa)?.error?.hasSuffix(" Relaunch to retry."), true)
        XCTAssertEqual(t.client(fa)?.canWrite, false)
        XCTAssertEqual(t.client(fa)?.entries.count, 1)
        XCTAssertTrue(t.client(ami)?.canWrite ?? false)

        // Retrying is refused (the client is now in error) and the timer still survives.
        XCTAssertThrowsError(try t.stop(end: t0.addingTimeInterval(3600), note: ""))
        XCTAssertNotNil(t.running)
    }

    func testStopWritesToUnregisteredTimerFolder() throws {
        try makeClients()
        try register([fa, ami])
        try tracker().start(workstream: "Admin", clientPath: fa, now: t0)
        try register([ami], lastUsed: fa)   // FareAudit removed from registry.json by hand

        let t = tracker()
        XCTAssertNil(t.client(fa))
        XCTAssertEqual(t.running?.engagementPath, fa)

        try t.stop(end: t0.addingTimeInterval(3600), note: "")
        XCTAssertEqual(try entriesOnDisk(fa).count, 2)
        XCTAssertFalse(fm.fileExists(atPath: ami + "/entries.json"))
        XCTAssertNil(t.running)
        XCTAssertEqual(t.clients.map(\.path), [ami])
    }

    func testLegacyRunningTimerProducesWarningAndIsLeftInPlace() throws {
        try makeClients()
        try register([fa, ami])
        let legacy = RunningTimer(start: t0, phase: 0, workstream: "Data & schema")
        let legacyData = try JSONCoding.encoder().encode(legacy)
        let legacyURL = URL(fileURLWithPath: fa + "/running.json")
        try legacyData.write(to: legacyURL)

        let t = tracker()
        let when = t0.formatted(date: .abbreviated, time: .shortened)
        XCTAssertEqual(t.legacyTimerWarnings, [
            "FareAudit: an old running timer from \(when) (Data & schema) was found in running.json. "
                + "Log it as a manual entry, then delete that file."
        ])
        XCTAssertNil(t.running)

        try t.start(workstream: "Admin", clientPath: fa, now: t0)
        try t.stop(end: t0.addingTimeInterval(600), note: "")
        XCTAssertEqual(try Data(contentsOf: legacyURL), legacyData)
    }

    func testRegistryStateSurvivesReload() throws {
        try makeClients()
        try register([fa, ami], lastUsed: fa)
        let first = tracker()
        try first.start(workstream: "Admin", clientPath: ami, now: t0)
        first.workstreams.append("Research")

        let second = tracker()
        XCTAssertEqual(second.running, first.running)
        XCTAssertEqual(second.defaultClient?.path, ami)
        XCTAssertEqual(second.workstreams, ["Admin", "Build (hands-on)", "Research"])
        XCTAssertEqual(second.clients.map(\.path), [fa, ami])
    }

    func testMonthHoursPerClient() throws {
        try makeClients()
        let gone = Registry.normalize(root.appendingPathComponent("Gone/timetracking").path)
        try register([fa, gone, ami])
        let t = tracker()
        try t.addManualEntry(clientPath: ami, date: "2026-07-10", hours: 1.5,
                             workstream: "Admin", note: "", today: "2026-10-27")
        try t.addManualEntry(clientPath: ami, date: "2026-08-01", hours: 4,
                             workstream: "Admin", note: "", today: "2026-10-27")

        let july = t.monthHours(month: "2026-07")
        XCTAssertEqual(july.map(\.name), ["FareAudit", "AMI"])
        XCTAssertEqual(july.map(\.hours), [0.08, 1.5])
        XCTAssertEqual(t.monthHours(month: "2026-09").map(\.hours), [0, 0])
    }

    func testUpdateAndDeleteWriteOnlyThatClient() throws {
        try makeClients()
        try register([fa, ami], lastUsed: ami)
        let t = tracker()
        var entry = try XCTUnwrap(t.client(fa)?.entries.first)
        entry.note = "edited"

        try t.updateEntry(entry, clientPath: fa)
        XCTAssertEqual(try entriesOnDisk(fa).map(\.note), ["edited"])
        XCTAssertEqual(t.client(fa)?.entries.first?.note, "edited")

        try t.deleteEntry(id: entry.id, clientPath: fa)
        XCTAssertEqual(try entriesOnDisk(fa), [])
        XCTAssertEqual(t.client(fa)?.entries, [])
        XCTAssertFalse(fm.fileExists(atPath: ami + "/entries.json"))
        XCTAssertEqual(try savedRegistry()?.lastUsedPath, ami)
    }

    func testWritesRefusedWhenClientFolderMovedAway() throws {
        try makeClients()
        try register([fa, ami])
        let t = tracker()
        try t.start(workstream: "Admin", clientPath: fa, now: t0)

        // Both project folders are renamed while the app runs.
        try fm.moveItem(at: root.appendingPathComponent("21materials"),
                        to: root.appendingPathComponent("21materials-moved"))
        try fm.moveItem(at: root.appendingPathComponent("FareAudit"),
                        to: root.appendingPathComponent("FareAudit-moved"))

        XCTAssertThrowsError(try t.addManualEntry(clientPath: ami, date: "2026-10-27", hours: 1,
                                                  workstream: "Admin", note: "", today: "2026-10-27"))
        XCTAssertEqual(t.client(ami)?.error, "Folder not found")
        XCTAssertFalse(fm.fileExists(atPath: ami))

        XCTAssertThrowsError(try t.stop(end: t0.addingTimeInterval(3600), note: ""))
        XCTAssertEqual(t.client(fa)?.error, "Folder not found")
        XCTAssertFalse(fm.fileExists(atPath: fa))
        XCTAssertEqual(t.running?.engagementPath, fa)
        XCTAssertEqual(try ControlStore(directory: controlDir).loadRunningTimer(), t.running)
    }

    func testCorruptRunningTimerBlocksStartAndIsLeftUntouched() throws {
        try makeClients()
        try register([fa, ami])
        try write("garbage", "running.json", in: controlDir.path)
        let t = tracker()

        XCTAssertNil(t.running)
        let warning = try XCTUnwrap(t.timerFileError)
        XCTAssertTrue(warning.contains(runningFile.path))
        XCTAssertThrowsError(try t.start(workstream: "Admin", clientPath: fa, now: t0))
        t.discard()
        XCTAssertNil(t.running)
        XCTAssertEqual(try String(contentsOf: runningFile), "garbage")

        // Other writes still work.
        try t.addManualEntry(clientPath: ami, date: "2026-10-27", hours: 1,
                             workstream: "Admin", note: "", today: "2026-10-27")
        XCTAssertEqual(try entriesOnDisk(ami).count, 1)
    }

    func testUpdateAndDeleteThrowWhenEntryNotInClient() throws {
        try makeClients()
        try register([fa, ami])
        let t = tracker()
        let stranger = TimeEntry(date: "2026-10-01", hours: 1, phase: 0, workstream: "Admin", note: "")

        XCTAssertThrowsError(try t.updateEntry(stranger, clientPath: fa))
        XCTAssertThrowsError(try t.deleteEntry(id: stranger.id, clientPath: fa))
        XCTAssertEqual(try entriesOnDisk(fa).count, 1)
        XCTAssertEqual(t.client(fa)?.entries.count, 1)
        XCTAssertTrue(t.client(fa)?.canWrite ?? false)   // a bad id is not a client problem
    }
}
