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

    func testConfigDefaults() {
        let c = Config.default
        XCTAssertEqual(c.workstreams.count, 7)
        XCTAssertEqual(c.workstreams.first, "Architecture & design")
        XCTAssertEqual(c.currentPhase, 0)
        XCTAssertEqual(c.hourlyRate, 275)
    }
}
