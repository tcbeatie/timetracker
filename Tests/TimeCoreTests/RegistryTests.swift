import XCTest
@testable import TimeCore

final class RegistryTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("timecore-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func write(_ text: String, _ name: String) throws {
        try Data(text.utf8).write(to: dir.appendingPathComponent(name))
    }

    func testInitialRegistersLegacyFolderOnlyWhenEntriesExist() throws {
        let without = Registry.initial(legacyFolder: dir)
        XCTAssertEqual(without.engagements, [])
        XCTAssertNil(without.lastUsedPath)

        try write("[]", "entries.json")
        let with = Registry.initial(legacyFolder: dir)
        XCTAssertEqual(with.uniquePaths, [Registry.normalize(dir.path)])
        XCTAssertEqual(with.lastUsedPath, Registry.normalize(dir.path))
    }

    func testInitialSeedsWorkstreamsFromLegacyConfig() throws {
        try write(Fixtures.fareAuditConfig, "config.json")
        let r = Registry.initial(legacyFolder: dir)
        XCTAssertEqual(r.workstreams.count, 7)
        XCTAssertEqual(r.workstreams.first, "Architecture & design")
    }

    func testInitialFallsBackToDefaultWorkstreamsWithoutConfig() {
        XCTAssertEqual(Registry.initial(legacyFolder: dir).workstreams, Config.default.workstreams!)
    }

    func testDuplicateAndUnnormalizedPathsCollapse() {
        let r = Registry(engagements: [.init(path: "/a/b/timetracking"), .init(path: "/a/b/timetracking/"),
                                       .init(path: "/a/x/../b/timetracking")], lastUsedPath: nil, workstreams: [])
        XCTAssertEqual(r.uniquePaths, ["/a/b/timetracking"])
    }

    func testNormalizeExpandsTilde() {
        let home = ("~" as NSString).expandingTildeInPath
        XCTAssertEqual(Registry.normalize("~/Projects/21materials/timetracking/"),
                       home + "/Projects/21materials/timetracking")
    }

    func testRegistryFileHasUnescapedSlashes() throws {
        let cs = ControlStore(directory: dir)
        try cs.saveRegistry(Registry(engagements: [.init(path: "/a/b/timetracking")],
                                     lastUsedPath: "/a/b/timetracking", workstreams: ["Partner/client calls"]))
        let text = try String(contentsOf: dir.appendingPathComponent("registry.json"))
        XCTAssertTrue(text.contains("\"/a/b/timetracking\""))
        XCTAssertFalse(text.contains("\\/"))
    }

    func testControlStoreRoundTripsRegistryAndTimer() throws {
        let cs = ControlStore(directory: dir.appendingPathComponent("control"))
        XCTAssertNil(try cs.loadRegistry())
        XCTAssertNil(try cs.loadRunningTimer())

        let r = Registry(engagements: [.init(path: "/a/b")], lastUsedPath: "/a/b", workstreams: ["Admin"])
        try cs.saveRegistry(r)
        XCTAssertEqual(try cs.loadRegistry(), r)

        let t = RunningTimer(start: Date(timeIntervalSince1970: 1_700_000_000), phase: 1,
                             workstream: "Admin", engagementPath: "/a/b")
        try cs.saveRunningTimer(t)
        XCTAssertEqual(try cs.loadRunningTimer(), t)
        cs.clearRunningTimer()
        XCTAssertNil(try cs.loadRunningTimer())
    }

    func testCorruptRegistryThrows() throws {
        try write("garbage", "registry.json")
        let cs = ControlStore(directory: dir)
        XCTAssertThrowsError(try cs.loadRegistry()) { error in
            guard case StoreError.corruptFile = error else { return XCTFail("wrong error \(error)") }
        }
    }
}
