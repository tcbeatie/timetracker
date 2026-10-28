import XCTest
@testable import TimeCore

final class ModelsTests: XCTestCase {
    func testTimerEntryComputesRoundedHours() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(90 * 60) // 1h30m
        let e = TimeEntry.timerEntry(start: start, end: end, phase: 1,
                                     workstream: "Build (hands-on)", note: "api work")
        XCTAssertEqual(e.hours, 1.5)
        XCTAssertEqual(e.date, TimeEntry.dateString(for: start))
        XCTAssertEqual(e.phase, 1)
    }

    func testTimerEntryRoundsToTwoDecimals() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(50 * 60) // 50m = 0.8333h
        let e = TimeEntry.timerEntry(start: start, end: end, phase: 1,
                                     workstream: "Admin", note: "")
        XCTAssertEqual(e.hours, 0.83)
    }

    func testDateAndMonthStrings() {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 8; comps.day = 5; comps.hour = 9
        let date = Calendar.current.date(from: comps)!
        XCTAssertEqual(TimeEntry.dateString(for: date), "2026-08-05")
        XCTAssertEqual(TimeEntry.monthString(for: date), "2026-08")
        let e = TimeEntry(date: "2026-08-05", hours: 1, phase: 0,
                          workstream: "Admin", note: "")
        XCTAssertEqual(e.month, "2026-08")
    }

    func testEntryJSONRoundTrip() throws {
        let e = TimeEntry(date: "2026-08-05", start: Date(timeIntervalSince1970: 1_700_000_000),
                          end: Date(timeIntervalSince1970: 1_700_003_600), hours: 1.0,
                          phase: 1, workstream: "Data & schema", note: "schema, \"quoted\"")
        let data = try JSONCoding.encoder().encode([e])
        let back = try JSONCoding.decoder().decode([TimeEntry].self, from: data)
        XCTAssertEqual(back, [e])
    }

    /// Existing config.json files predate projectName/preparedBy. Decoding must
    /// tolerate their absence — a throw here would trip the corrupt-file guard
    /// and disable writes against real data.
    func testConfigDecodesWithoutOptionalFields() throws {
        let legacy = """
        {"currentPhase":1,"hourlyRate":150,"workstreams":["Build","Admin"]}
        """
        let config = try JSONCoding.decoder().decode(Config.self, from: Data(legacy.utf8))
        XCTAssertEqual(config.workstreams, ["Build", "Admin"])
        XCTAssertEqual(config.currentPhase, 1)
        XCTAssertEqual(config.hourlyRate, 150)
        XCTAssertNil(config.projectName)
        XCTAssertNil(config.preparedBy)
    }

    func testConfigOmitsUnsetOptionalFieldsWhenEncoding() throws {
        let data = try JSONCoding.encoder().encode(Config.default)
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(json.contains("projectName"))
        XCTAssertFalse(json.contains("preparedBy"))
    }

    func testConfigDefaults() {
        let c = Config.default
        XCTAssertEqual(c.workstreams?.count, 7)
        XCTAssertEqual(c.workstreams?.first, "Architecture & design")
        XCTAssertEqual(c.currentPhase, 0)
        XCTAssertEqual(c.hourlyRate, 275)
    }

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

    func testFareAuditEntriesFixtureDecodes() throws {
        let e = try JSONCoding.decoder().decode([TimeEntry].self, from: Data(Fixtures.fareAuditEntries.utf8))
        XCTAssertEqual(e.count, 1)
        XCTAssertEqual(e[0].note, "fixture")
    }
}
