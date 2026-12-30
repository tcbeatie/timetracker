import Foundation

public enum ValidationError: Error, Equatable, LocalizedError {
    case nonPositiveHours
    case hoursTooLarge
    case futureDate

    public var errorDescription: String? {
        switch self {
        case .nonPositiveHours: return "Hours must be greater than zero."
        case .hoursTooLarge: return "Hours cannot exceed \(Int(Defaults.maxEntryHours))."
        case .futureDate: return "Date cannot be in the future."
        }
    }
}

public enum Validation {
    /// The hours rule shared by new manual entries and edits.
    public static func validateHours(_ hours: Double) throws {
        if hours <= 0 { throw ValidationError.nonPositiveHours }
        if hours > Defaults.maxEntryHours { throw ValidationError.hoursTooLarge }
    }

    public static func validateManualEntry(date: String, hours: Double, today: String) throws {
        try validateHours(hours)
        // Lexicographic comparison is chronological for YYYY-MM-DD strings.
        if date > today { throw ValidationError.futureDate }
    }

    /// IDs of timer entries whose [start, end) ranges overlap another's.
    /// Manual entries (no timestamps) never participate. Touching boundaries
    /// (a.end == b.start) are not overlaps.
    public static func overlappingEntryIDs(_ entries: [TimeEntry]) -> Set<UUID> {
        let timed = entries
            .compactMap { entry -> (id: UUID, start: Date, end: Date)? in
                guard let start = entry.start, let end = entry.end else { return nil }
                return (entry.id, start, end)
            }
            .sorted { $0.start < $1.start }

        var flagged = Set<UUID>()
        var latest: (id: UUID, end: Date)?
        for entry in timed {
            if let latest, entry.start < latest.end {
                flagged.insert(entry.id)
                flagged.insert(latest.id)
            }
            if latest == nil || entry.end > latest!.end {
                latest = (entry.id, entry.end)
            }
        }
        return flagged
    }
}
