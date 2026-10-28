import Foundation

public struct RunningTimer: Codable, Equatable {
    public var start: Date
    public var phase: Int
    public var workstream: String
    /// Folder of the engagement being timed. Nil in legacy per-folder running.json files.
    public var engagementPath: String?

    public init(start: Date, phase: Int, workstream: String, engagementPath: String? = nil) {
        self.start = start
        self.phase = phase
        self.workstream = workstream
        self.engagementPath = engagementPath
    }
}

extension Store {
    var runningURL: URL { directory.appendingPathComponent("running.json") }

    /// Read-only: a pre-registry per-folder running.json is never moved or deleted.
    /// Nil on missing or corrupt file.
    public func legacyRunningTimer() -> RunningTimer? {
        readRunningTimer(at: runningURL)
    }
}

func readRunningTimer(at url: URL) -> RunningTimer? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return try? JSONCoding.decoder().decode(RunningTimer.self, from: data)
}

public enum TimerGuard {
    public static let maxHours: Double = 6

    public static func isOverGuard(start: Date, now: Date) -> Bool {
        now.timeIntervalSince(start) > maxHours * 3600
    }

    /// The end time to prefill in the stop prompt: `now`, unless the timer ran
    /// past the guard, in which case trim to start + 6h (user can still edit).
    public static func suggestedEnd(start: Date, now: Date) -> Date {
        let limit = start.addingTimeInterval(maxHours * 3600)
        return now > limit ? limit : now
    }
}
