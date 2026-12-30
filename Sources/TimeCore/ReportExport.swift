import Foundation

public enum ReportHTML {
    public static func html(for rollup: MonthRollup, config: Config) -> String {
        let project = (config.projectName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let heading = project.isEmpty ? "Time Report" : "\(esc(project)) Time Report"
        let title = "\(heading) — \(monthTitle(rollup.month))"
        var body = "<h1>\(title)</h1>"

        let preparedBy = (config.preparedBy ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !preparedBy.isEmpty {
            body += "<p class=\"meta\">\(esc(preparedBy))</p>"
        }

        body += "<h2>Daily entries</h2><table><thead><tr>"
        body += "<th>Date</th><th class=\"num\">Hours</th><th>Phase</th>"
        body += "<th>Workstream</th><th>Note</th></tr></thead><tbody>"
        for day in rollup.days {
            for entry in day.entries {
                body += "<tr><td>\(entry.date)</td>"
                body += "<td class=\"num\">\(CSVExport.formatHours(entry.hours))</td>"
                body += "<td>\(entry.phase)</td>"
                body += "<td>\(esc(entry.workstream))</td>"
                body += "<td>\(esc(entry.note))</td></tr>"
            }
        }
        body += "</tbody></table>"

        body += "<h2>Workstream subtotals</h2><table><tbody>"
        for subtotal in rollup.subtotals {
            body += "<tr><td>\(esc(subtotal.workstream))</td>"
            body += "<td class=\"num\">\(CSVExport.formatHours(subtotal.hours))</td></tr>"
        }
        body += "</tbody></table>"

        body += "<h2>Summary</h2><table><tbody>"
        if rollup.fixedFeeHours > 0 {
            body += "<tr><td>Phase \(Defaults.fixedFeePhase) (fixed fee) hours — no hourly billing</td>"
            body += "<td class=\"num\">\(CSVExport.formatHours(rollup.fixedFeeHours))</td></tr>"
        }
        if rollup.hourlyHours > 0 {
            body += "<tr><td>Hourly hours (Phases \(Defaults.fixedFeePhase + 1)–\(Defaults.phases.upperBound))</td>"
            body += "<td class=\"num\">\(CSVExport.formatHours(rollup.hourlyHours))</td></tr>"
            if let rate = config.hourlyRate {
                let amount = Rollups.round2(rollup.hourlyHours * rate)
                body += "<tr><td>Amount due at \(money(rate))/hour</td>"
                body += "<td class=\"num\">\(money(amount))</td></tr>"
            }
        }
        body += "<tr class=\"total\"><td>Total hours</td>"
        body += "<td class=\"num\">\(CSVExport.formatHours(rollup.totalHours))</td></tr>"
        body += "</tbody></table>"

        return """
        <!DOCTYPE html><html><head><meta charset="utf-8"><title>\(title)</title>
        <style>
        body { font-family: -apple-system, Helvetica, sans-serif; font-size: 12px;
               color: #1a1a1a; margin: 40px; }
        h1 { font-size: 20px; border-bottom: 2px solid #1a1a1a; padding-bottom: 8px; }
        h2 { font-size: 14px; margin-top: 28px; }
        .meta { color: #555; }
        table { border-collapse: collapse; width: 100%; }
        th, td { text-align: left; padding: 4px 10px 4px 0; border-bottom: 1px solid #ddd; }
        th { border-bottom: 1px solid #999; }
        .num { text-align: right; white-space: nowrap; }
        .total td { font-weight: bold; border-top: 2px solid #1a1a1a; }
        </style></head><body>\(body)</body></html>
        """
    }

    static func money(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: Defaults.currencyLocale)
        return formatter.string(from: NSNumber(value: amount)) ?? "$\(amount)"
    }

    public static func monthTitle(_ month: String) -> String {
        let names = ["January", "February", "March", "April", "May", "June", "July",
                     "August", "September", "October", "November", "December"]
        let parts = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, (1...12).contains(parts[1]) else { return month }
        return "\(names[parts[1] - 1]) \(parts[0])"
    }

    static func esc(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
