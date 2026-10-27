import XCTest
@testable import TimeCore

final class RunningTimerTests: XCTestCase {
    var dir: URL!
    var store: Store!
    var control: ControlStore!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("timecore-tests-\(UUID().uuidString)")
        store = Store(directory: dir)
        control = ControlStore(directory: dir)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testRunningTimerRoundTripAndClear() throws {
        XCTAssertNil(try control.loadRunningTimer())
        let t = RunningTimer(start: Date(timeIntervalSince1970: 1_700_000_000),
                             phase: 1, workstream: "Build (hands-on)", engagementPath: "/a/b")
        try control.saveRunningTimer(t)
        XCTAssertEqual(try control.loadRunningTimer(), t)
        control.clearRunningTimer()
        XCTAssertNil(try control.loadRunningTimer())
    }

    func testCorruptGlobalRunningFileThrowsAndLegacyReturnsNil() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: dir.appendingPathComponent("running.json"))
        XCTAssertThrowsError(try control.loadRunningTimer()) { error in
            guard case StoreError.corruptFile = error else { return XCTFail("wrong error \(error)") }
        }
        XCTAssertNil(store.legacyRunningTimer())
    }

    func testLegacyRunningJSONWithoutEngagementPathDecodes() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let json = #"{"start":"2023-11-14T22:13:20Z","phase":1,"workstream":"Admin"}"#
        try Data(json.utf8).write(to: dir.appendingPathComponent("running.json"))
        let t = try XCTUnwrap(store.legacyRunningTimer())
        XCTAssertNil(t.engagementPath)
        XCTAssertEqual(t.workstream, "Admin")
    }

    func testStoreLegacyTimerIsReadOnly() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("running.json")
        try Data(#"{"start":"2023-11-14T22:13:20Z","phase":1,"workstream":"Admin"}"#.utf8).write(to: url)
        _ = store.legacyRunningTimer()
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testGuardUnderSixHoursSuggestsNow() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let now = start.addingTimeInterval(2 * 3600)
        XCTAssertFalse(TimerGuard.isOverGuard(start: start, now: now))
        XCTAssertEqual(TimerGuard.suggestedEnd(start: start, now: now), now)
    }

    func testGuardOverSixHoursSuggestsTrimmedEnd() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let now = start.addingTimeInterval(9 * 3600)
        XCTAssertTrue(TimerGuard.isOverGuard(start: start, now: now))
        XCTAssertEqual(TimerGuard.suggestedEnd(start: start, now: now),
                       start.addingTimeInterval(6 * 3600))
    }
}
