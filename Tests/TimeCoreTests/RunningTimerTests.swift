import XCTest
@testable import TimeCore

final class RunningTimerTests: XCTestCase {
    var dir: URL!
    var store: Store!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("timecore-tests-\(UUID().uuidString)")
        store = Store(directory: dir)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testRunningTimerRoundTripAndClear() throws {
        XCTAssertNil(store.loadRunningTimer())
        let t = RunningTimer(start: Date(timeIntervalSince1970: 1_700_000_000),
                             phase: 1, workstream: "Build (hands-on)")
        try store.saveRunningTimer(t)
        XCTAssertEqual(store.loadRunningTimer(), t)
        store.clearRunningTimer()
        XCTAssertNil(store.loadRunningTimer())
    }

    func testCorruptRunningFileReturnsNil() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: dir.appendingPathComponent("running.json"))
        XCTAssertNil(store.loadRunningTimer())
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
