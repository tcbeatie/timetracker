import Foundation

public struct TimeEntry: Codable, Identifiable, Equatable {
    public var id: UUID
    public var date: String      // "YYYY-MM-DD", local calendar
    public var start: Date?      // set for timer entries, nil for manual
    public var end: Date?
    public var hours: Double     // decimal hours, 2 places
    public var phase: Int        // 0-3
    public var workstream: String
    public var note: String

    public init(id: UUID = UUID(), date: String, start: Date? = nil, end: Date? = nil,
                hours: Double, phase: Int, workstream: String, note: String) {
        self.id = id
        self.date = date
        self.start = start
        self.end = end
        self.hours = hours
        self.phase = phase
        self.workstream = workstream
        self.note = note
    }

    public var month: String { String(date.prefix(7)) }

    public static func timerEntry(start: Date, end: Date, phase: Int,
                                  workstream: String, note: String) -> TimeEntry {
        let hours = ((end.timeIntervalSince(start) / 3600) * 100).rounded() / 100
        return TimeEntry(date: dateString(for: start), start: start, end: end,
                         hours: hours, phase: phase, workstream: workstream, note: note)
    }

    public static func dateString(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    public static func monthString(for date: Date) -> String {
        String(dateString(for: date).prefix(7))
    }
}

public struct Config: Codable, Equatable {
    public var workstreams: [String]?
    public var currentPhase: Int
    /// Optional. When unset, reports show hours only and no amounts.
    public var hourlyRate: Double?
    /// Optional. Prefixes the report title, e.g. "Acme Time Report — August 2026".
    public var projectName: String?
    /// Optional. Rendered as the report's byline; omitted entirely when unset.
    public var preparedBy: String?

    public init(workstreams: [String]? = nil, currentPhase: Int, hourlyRate: Double? = nil,
                projectName: String? = nil, preparedBy: String? = nil) {
        self.workstreams = workstreams
        self.currentPhase = currentPhase
        self.hourlyRate = hourlyRate
        self.projectName = projectName
        self.preparedBy = preparedBy
    }

    /// Sample values. Its workstreams seed the shared list in a new registry;
    /// a client's own config.json is never created from it.
    public static let `default` = Config(
        workstreams: ["Design", "Build", "Meetings", "Admin"],
        currentPhase: 0,
        hourlyRate: 150)
}

public enum JSONCoding {
    public static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
