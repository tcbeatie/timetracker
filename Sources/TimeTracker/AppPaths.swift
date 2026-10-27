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

    /// Folder first registered when there is no registry yet. The project sits at
    /// different paths on different Macs, so use the first candidate that exists
    /// (falling back to the first for a fresh setup).
    static let legacyFolder: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates = [
            home.appendingPathComponent("Projects/LaunchBridge/FareAudit"),
            home.appendingPathComponent("Projects/FareAudit"),
        ]
        let project = candidates.first {
            FileManager.default.fileExists(atPath: $0.path)
        } ?? candidates[0]
        return project.appendingPathComponent("timetracking")
    }()
}
