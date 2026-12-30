import XCTest
@testable import TimeCore

final class StoreTests: XCTestCase {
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

    func testLoadEntriesReturnsEmptyWhenFileMissing() throws {
        XCTAssertEqual(try store.loadEntries(), [])
    }

    func testSaveAndLoadEntriesRoundTrip() throws {
        let e = TimeEntry(date: "2026-08-05", hours: 2.5, phase: 0,
                          workstream: "Admin", note: "invoicing")
        try store.saveEntries([e])
        XCTAssertEqual(try store.loadEntries(), [e])
    }

    func testCorruptEntriesFileThrowsCorruptFile() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json{{{".utf8).write(to: dir.appendingPathComponent("entries.json"))
        XCTAssertThrowsError(try store.loadEntries()) { error in
            guard case StoreError.corruptFile = error else {
                return XCTFail("expected corruptFile, got \(error)")
            }
            // Short enough for a menu line: no system decoding text.
            XCTAssertEqual(error.localizedDescription,
                           "entries.json is not valid JSON. Fix or remove the file, then relaunch.")
        }
    }

    func testMissingConfigThrowsAndWritesNothing() {
        XCTAssertThrowsError(try store.loadConfig()) {
            XCTAssertEqual(($0 as? StoreError)?.isMissingConfig, true)
            XCTAssertEqual($0.localizedDescription,
                           "config.json is missing. Create it (see \"Adding a client\" in the README), then relaunch.")
        }
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: dir.appendingPathComponent("config.json").path))
    }

    func testSaveAndLoadConfigRoundTrip() throws {
        var c = Config.sample
        c.currentPhase = 1
        try store.saveConfig(c)
        XCTAssertEqual(try store.loadConfig(), c)
    }
}
