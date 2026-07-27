import Foundation

public enum CSVExport {
    public static func csv(for rollup: MonthRollup) -> String {
        var lines = ["date,hours,phase,workstream,note"]
        for entry in rollup.entries {
            lines.append([
                entry.date,
                formatHours(entry.hours),
                String(entry.phase),
                escape(entry.workstream),
                escape(entry.note),
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func formatHours(_ hours: Double) -> String {
        let rounded = (hours * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(format: "%.1f", rounded) }
        var s = String(format: "%.2f", rounded)
        if s.hasSuffix("0") { s.removeLast() }
        return s
    }

    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else {
            return field
        }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
