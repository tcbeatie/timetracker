import Foundation

public struct Subtotal: Equatable {
    public let workstream: String
    public let hours: Double

    public init(workstream: String, hours: Double) {
        self.workstream = workstream
        self.hours = hours
    }
}

public struct DayGroup: Equatable {
    public let date: String
    public let entries: [TimeEntry]
}

public struct MonthRollup: Equatable {
    public let month: String
    public let entries: [TimeEntry]
    public let totalHours: Double
    public let hourlyHours: Double     // phases after Defaults.fixedFeePhase
    public let fixedFeeHours: Double   // Defaults.fixedFeePhase
    public let subtotals: [Subtotal]
    public let days: [DayGroup]
}

public enum Rollups {
    public static func rollup(month: String, entries: [TimeEntry]) -> MonthRollup {
        let inMonth = entries
            .filter { $0.month == month }
            .sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                return ($0.start ?? .distantPast) < ($1.start ?? .distantPast)
            }

        let byWorkstream = Dictionary(grouping: inMonth, by: \.workstream)
        let subtotals = byWorkstream
            .map { Subtotal(workstream: $0.key, hours: round2($0.value.map(\.hours).reduce(0, +))) }
            .sorted {
                if $0.hours != $1.hours { return $0.hours > $1.hours }
                return $0.workstream < $1.workstream
            }

        let days = Dictionary(grouping: inMonth, by: \.date)
            .map { DayGroup(date: $0.key, entries: $0.value) }
            .sorted { $0.date < $1.date }

        return MonthRollup(
            month: month,
            entries: inMonth,
            totalHours: round2(inMonth.map(\.hours).reduce(0, +)),
            hourlyHours: round2(inMonth.filter { $0.phase > Defaults.fixedFeePhase }.map(\.hours).reduce(0, +)),
            fixedFeeHours: round2(inMonth.filter { $0.phase == Defaults.fixedFeePhase }.map(\.hours).reduce(0, +)),
            subtotals: subtotals,
            days: days)
    }

    public static func previousMonth(of month: String) -> String {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        var year = parts[0]
        var monthNumber = parts[1] - 1
        if monthNumber == 0 {
            year -= 1
            monthNumber = 12
        }
        return String(format: "%04d-%02d", year, monthNumber)
    }

    static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
