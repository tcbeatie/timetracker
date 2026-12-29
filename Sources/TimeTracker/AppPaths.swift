import Foundation

enum AppPaths {
    /// Registry and the single running timer live here. `TIMETRACKER_SUPPORT_DIR`
    /// overrides it so tests and manual checks never touch real data.
    static let supportDirectory: URL = {
        if let override = ProcessInfo.processInfo.environment["TIMETRACKER_SUPPORT_DIR"],
           !override.isEmpty {
            return URL(fileURLWithPath: override)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/TimeTracker")
    }()
}
