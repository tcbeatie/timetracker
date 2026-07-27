import XCTest
@testable import TimeCore

final class RollupsTests: XCTestCase {
    private func entry(_ date: String, _ hours: Double, phase: Int = 1,
                       ws: String = "Build (hands-on)") -> TimeEntry {
        TimeEntry(date: date, hours: hours, phase: phase, workstream: ws, note: "")
    }

    func testFiltersToMonthAndSortsByDate() {
        let entries = [entry("2026-08-20", 1), entry("2026-07-31", 5), entry("2026-08-03", 2)]
        let r = Rollups.rollup(month: "2026-08", entries: entries)
        XCTAssertEqual(r.entries.map(\.date), ["2026-08-03", "2026-08-20"])
        XCTAssertEqual(r.totalHours, 3)
    }

    func testSplitsHourlyAndFixedFeeHours() {
        let entries = [entry("2026-08-03", 2, phase: 0), entry("2026-08-04", 3, phase: 1),
                       entry("2026-08-05", 1.5, phase: 2)]
        let r = Rollups.rollup(month: "2026-08", entries: entries)
        XCTAssertEqual(r.fixedFeeHours, 2)
        XCTAssertEqual(r.hourlyHours, 4.5)
        XCTAssertEqual(r.totalHours, 6.5)
    }

    func testSubtotalsSortedByHoursDescending() {
        let entries = [entry("2026-08-03", 1, ws: "Admin"),
                       entry("2026-08-04", 5, ws: "Build (hands-on)"),
                       entry("2026-08-05", 2, ws: "Admin")]
        let r = Rollups.rollup(month: "2026-08", entries: entries)
        XCTAssertEqual(r.subtotals, [Subtotal(workstream: "Build (hands-on)", hours: 5),
                                     Subtotal(workstream: "Admin", hours: 3)])
    }

    func testDayGroups() {
        let entries = [entry("2026-08-04", 1), entry("2026-08-03", 2), entry("2026-08-04", 3)]
        let r = Rollups.rollup(month: "2026-08", entries: entries)
        XCTAssertEqual(r.days.map(\.date), ["2026-08-03", "2026-08-04"])
        XCTAssertEqual(r.days[1].entries.count, 2)
    }

    func testRoundsSummedHours() {
        let entries = [entry("2026-08-03", 0.33), entry("2026-08-03", 0.33),
                       entry("2026-08-03", 0.33)]
        let r = Rollups.rollup(month: "2026-08", entries: entries)
        XCTAssertEqual(r.totalHours, 0.99)
    }

    func testPreviousMonth() {
        XCTAssertEqual(Rollups.previousMonth(of: "2026-08"), "2026-07")
        XCTAssertEqual(Rollups.previousMonth(of: "2026-01"), "2025-12")
    }
}
