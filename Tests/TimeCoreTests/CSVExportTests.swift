import XCTest
@testable import TimeCore

final class CSVExportTests: XCTestCase {
    func testCSVOutput() {
        let entries = [
            TimeEntry(date: "2026-08-03", hours: 2.5, phase: 1,
                      workstream: "Build (hands-on)", note: "API scaffolding"),
            TimeEntry(date: "2026-08-04", hours: 1.0, phase: 1,
                      workstream: "Partner/client calls", note: "call with \"ACME\", follow-up"),
        ]
        let rollup = Rollups.rollup(month: "2026-08", entries: entries)
        let csv = CSVExport.csv(for: rollup)
        let expected = """
        date,hours,phase,workstream,note
        2026-08-03,2.5,1,Build (hands-on),API scaffolding
        2026-08-04,1.0,1,Partner/client calls,"call with ""ACME"", follow-up"

        """
        XCTAssertEqual(csv, expected)
    }

    func testEmptyMonthHasHeaderOnly() {
        let rollup = Rollups.rollup(month: "2026-08", entries: [])
        XCTAssertEqual(CSVExport.csv(for: rollup), "date,hours,phase,workstream,note\n")
    }

    func testHoursFormatting() {
        XCTAssertEqual(CSVExport.formatHours(2), "2.0")
        XCTAssertEqual(CSVExport.formatHours(2.5), "2.5")
        XCTAssertEqual(CSVExport.formatHours(0.83), "0.83")
    }
}
