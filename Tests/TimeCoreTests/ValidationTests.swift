import XCTest
@testable import TimeCore

final class ValidationTests: XCTestCase {
    func testHoursRuleUsesTheSharedLimit() {
        XCTAssertNoThrow(try Validation.validateHours(Defaults.maxEntryHours))
        XCTAssertThrowsError(try Validation.validateHours(Defaults.maxEntryHours + 0.01)) {
            XCTAssertEqual($0 as? ValidationError, .hoursTooLarge)
            XCTAssertEqual($0.localizedDescription, "Hours cannot exceed 24.")
        }
        XCTAssertThrowsError(try Validation.validateHours(0)) {
            XCTAssertEqual($0 as? ValidationError, .nonPositiveHours)
        }
    }

    func testValidEntryPasses() throws {
        try Validation.validateManualEntry(date: "2026-08-05", hours: 2.5, today: "2026-08-06")
        try Validation.validateManualEntry(date: "2026-08-06", hours: 24, today: "2026-08-06")
    }

    func testRejectsNonPositiveHours() {
        XCTAssertThrowsError(try Validation.validateManualEntry(
            date: "2026-08-05", hours: 0, today: "2026-08-06")) {
            XCTAssertEqual($0 as? ValidationError, .nonPositiveHours)
        }
    }

    func testRejectsHoursOver24() {
        XCTAssertThrowsError(try Validation.validateManualEntry(
            date: "2026-08-05", hours: 24.5, today: "2026-08-06")) {
            XCTAssertEqual($0 as? ValidationError, .hoursTooLarge)
        }
    }

    func testRejectsFutureDate() {
        XCTAssertThrowsError(try Validation.validateManualEntry(
            date: "2026-08-07", hours: 1, today: "2026-08-06")) {
            XCTAssertEqual($0 as? ValidationError, .futureDate)
        }
    }

    func testOverlapDetectionFlagsBothEntries() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        func timed(_ startHour: Double, _ endHour: Double) -> TimeEntry {
            TimeEntry.timerEntry(start: base.addingTimeInterval(startHour * 3600),
                                 end: base.addingTimeInterval(endHour * 3600),
                                 phase: 1, workstream: "Admin", note: "")
        }
        let a = timed(0, 2)          // 0h-2h
        let b = timed(1.5, 3)        // overlaps a
        let c = timed(4, 5)          // clean
        let manual = TimeEntry(date: "2026-08-05", hours: 3, phase: 1,
                               workstream: "Admin", note: "no timestamps")
        let flagged = Validation.overlappingEntryIDs([a, b, c, manual])
        XCTAssertEqual(flagged, [a.id, b.id])
    }

    func testNoOverlapForTouchingEntries() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let a = TimeEntry.timerEntry(start: base, end: base.addingTimeInterval(3600),
                                     phase: 1, workstream: "Admin", note: "")
        let b = TimeEntry.timerEntry(start: base.addingTimeInterval(3600),
                                     end: base.addingTimeInterval(7200),
                                     phase: 1, workstream: "Admin", note: "")
        XCTAssertEqual(Validation.overlappingEntryIDs([a, b]), [])
    }

    func testOverlapWithNonAdjacentEarlierEntry() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        func timed(_ startHour: Double, _ endHour: Double) -> TimeEntry {
            TimeEntry.timerEntry(start: base.addingTimeInterval(startHour * 3600),
                                 end: base.addingTimeInterval(endHour * 3600),
                                 phase: 1, workstream: "Admin", note: "")
        }
        let long = timed(0, 10)      // spans the whole morning
        let nested = timed(1, 2)     // inside `long`
        let late = timed(3, 4)       // overlaps `long` but NOT `nested` (its sorted neighbor)
        let flagged = Validation.overlappingEntryIDs([long, nested, late])
        XCTAssertEqual(flagged, [long.id, nested.id, late.id])
    }
}
