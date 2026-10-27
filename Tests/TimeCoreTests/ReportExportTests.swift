import XCTest
@testable import TimeCore

final class ReportExportTests: XCTestCase {
    private func entry(_ date: String, _ hours: Double, phase: Int,
                       ws: String = "Build (hands-on)", note: String = "work") -> TimeEntry {
        TimeEntry(date: date, hours: hours, phase: phase, workstream: ws, note: note)
    }

    func testHourlyMonthShowsAmountDue() {
        let rollup = Rollups.rollup(month: "2026-08",
            entries: [entry("2026-08-03", 40, phase: 1), entry("2026-08-04", 2.5, phase: 1)])
        let html = ReportHTML.html(for: rollup, config: .default)
        XCTAssertTrue(html.contains("Time Report — August 2026"))
        XCTAssertTrue(html.contains("42.5"))            // total hours
        XCTAssertTrue(html.contains("$11,687.50"))      // 42.5 * 275
        XCTAssertTrue(html.contains("$275.00"))         // rate line
    }

    func testFixedFeeMonthShowsNoDollarAmounts() {
        let rollup = Rollups.rollup(month: "2026-08",
            entries: [entry("2026-08-03", 5, phase: 0)])
        let html = ReportHTML.html(for: rollup, config: .default)
        XCTAssertTrue(html.contains("fixed fee"))
        XCTAssertFalse(html.contains("$"))
    }

    func testMixedMonthShowsBothSections() {
        let rollup = Rollups.rollup(month: "2026-08",
            entries: [entry("2026-08-03", 5, phase: 0), entry("2026-08-04", 4, phase: 1)])
        let html = ReportHTML.html(for: rollup, config: .default)
        XCTAssertTrue(html.contains("fixed fee"))
        XCTAssertTrue(html.contains("$1,100.00"))       // 4 * 275
    }

    func testEscapesHTMLInNotes() {
        let rollup = Rollups.rollup(month: "2026-08",
            entries: [entry("2026-08-03", 1, phase: 1, note: "a <b> & c")])
        let html = ReportHTML.html(for: rollup, config: .default)
        XCTAssertTrue(html.contains("a &lt;b&gt; &amp; c"))
        XCTAssertFalse(html.contains("a <b> & c"))
    }

    func testDefaultConfigHasNoBylineAndGenericTitle() {
        let rollup = Rollups.rollup(month: "2026-08",
            entries: [entry("2026-08-03", 1, phase: 1)])
        let html = ReportHTML.html(for: rollup, config: .default)
        XCTAssertTrue(html.contains("<h1>Time Report — August 2026</h1>"))
        XCTAssertFalse(html.contains("class=\"meta\""))
    }

    func testProjectNameAndPreparedByAppearWhenConfigured() {
        var config = Config.default
        config.projectName = "Acme"
        config.preparedBy = "Jane Doe · Consulting"
        let rollup = Rollups.rollup(month: "2026-08",
            entries: [entry("2026-08-03", 1, phase: 1)])
        let html = ReportHTML.html(for: rollup, config: config)
        XCTAssertTrue(html.contains("<h1>Acme Time Report — August 2026</h1>"))
        XCTAssertTrue(html.contains("<title>Acme Time Report — August 2026</title>"))
        XCTAssertTrue(html.contains("<p class=\"meta\">Jane Doe · Consulting</p>"))
    }

    func testBlankProjectNameAndBylineAreTreatedAsUnset() {
        var config = Config.default
        config.projectName = "   "
        config.preparedBy = "\n "
        let rollup = Rollups.rollup(month: "2026-08",
            entries: [entry("2026-08-03", 1, phase: 1)])
        let html = ReportHTML.html(for: rollup, config: config)
        XCTAssertTrue(html.contains("<h1>Time Report — August 2026</h1>"))
        XCTAssertFalse(html.contains("class=\"meta\""))
    }

    func testEscapesHTMLInProjectNameAndByline() {
        var config = Config.default
        config.projectName = "A&B <script>"
        config.preparedBy = "Jane <b>Doe</b>"
        let rollup = Rollups.rollup(month: "2026-08",
            entries: [entry("2026-08-03", 1, phase: 1)])
        let html = ReportHTML.html(for: rollup, config: config)
        XCTAssertTrue(html.contains("A&amp;B &lt;script&gt; Time Report"))
        XCTAssertTrue(html.contains("Jane &lt;b&gt;Doe&lt;/b&gt;"))
        XCTAssertFalse(html.contains("<script>"))
    }

    func testMoneyAndMonthTitleHelpers() {
        XCTAssertEqual(ReportHTML.money(11687.5), "$11,687.50")
        XCTAssertEqual(ReportHTML.monthTitle("2026-08"), "August 2026")
        XCTAssertEqual(ReportHTML.monthTitle("2025-12"), "December 2025")
    }

    func testNoRateShowsHoursOnly() {
        var config = Config.default
        config.hourlyRate = nil
        let rollup = Rollups.rollup(month: "2026-08", entries: [entry("2026-08-03", 4, phase: 1)])
        let html = ReportHTML.html(for: rollup, config: config)
        XCTAssertTrue(html.contains("4.0"))
        XCTAssertTrue(html.contains("Hourly hours"))
        XCTAssertFalse(html.contains("$"))
        XCTAssertFalse(html.contains("Amount due"))
    }
}
